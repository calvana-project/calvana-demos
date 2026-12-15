# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# TAP-2.5D's system configuration (configs/sys_*.cfg) and a placement of its chiplets, its
# `x` and `y`, converted to CalvanaEngine's files: a chip, one floorplan per placement, power
# models, a workload and a scenario, written as YAML and CSV.
#
# The model is the one TAP-2.5D hands to HotSpot (passive_interposer.py, gen_flp, at commit
# 3a3f4e5): from the bottom, an organic substrate, a C4 bump layer, a silicon interposer with
# TSVs, a microbump layer, the chiplets, a TIM, then HotSpot's heat spreader and heat sink.
# HotSpot gives one layer one floorplan of several materials; here a layer is one material,
# so the microbump layer and the chiplet layer are each split into layers side by side at one
# height: bumps or silicon where the chiplets are, underfill between them, and a frame of
# microbumps round the interposer's edge. Every layer is cut into rectangles, finer where
# `cells` is larger, the same rectangles in every layer from the substrate to the spreader.

"""
    read_tap_config(path) -> NamedTuple

Read a TAP-2.5D system configuration: the chiplets' `widths` and `heights`, in mm, their
`powers`, in W, the `connections` matrix of bandwidths between them, the interposer's side
`intp_size`, in mm, its `link_type` (`"nppl"` or `"ppl"`) and the placer's `granularity`, in
mm. The `[general]` options of the placer other than its granularity are not read.
"""
function read_tap_config(path)
    options = Dict{String,String}()
    key = ""
    for line in eachline(path)
        stripped = strip(line)
        (isempty(stripped) || startswith(stripped, '#') || startswith(stripped, '[')) &&
            continue
        if isspace(first(line)) && !isempty(key)
            # A line indented under an option continues its value, as Python's
            # configparser reads it; the connection matrix is written this way.
            options[key] *= stripped
        else
            name, value = split(stripped, '='; limit=2)
            key = strip(name)
            options[key] = strip(value)
        end
    end
    numbers(text) = parse.(Float64, split(replace(text, r"\s" => ""), ','))
    return (;
        widths=numbers(options["widths"]),
        heights=numbers(options["heights"]),
        powers=numbers(options["powers"]),
        connections=reduce(
            vcat, permutedims(numbers(row)) for row in split(options["connections"], ';')
        ),
        intp_size=parse(Float64, options["intp_size"]),
        link_type=get(options, "link_type", "nppl"),
        granularity=parse(Float64, get(options, "placer_granularity", "1")),
    )
end

"""
    ring_widths(system, link_type) -> Vector{Float64}

Return the width, in mm, of the ring of microbumps TAP-2.5D puts round each chiplet of
`system`, from what [`read_tap_config`](@ref) returns: the narrowest multiple of the bump
pitch, 0.045 mm, whose ring holds a bump for every wire into and out of the chiplet, twice as
many on `"ppl"` links as on `"nppl"` ones.
"""
function ring_widths(system, link_type)
    (; widths, heights, connections) = system
    pitch = 0.045
    return map(eachindex(widths)) do i
        wires = sum(connections[i, :]) + sum(connections[:, i])
        link_type == "ppl" && (wires *= 2)
        bumps(w) = ((widths[i] + heights[i]) * 2 * w + 4 * w^2) / pitch^2
        h = 1
        while bumps(pitch * h) < wires
            h += 1
        end
        return pitch * h
    end
end

# TAP-2.5D's materials, in passive_interposer.py's gen_flp and layers.lcf: copper, underfill,
# silicon, the organic substrate and the TIM, each a volumetric heat capacity in J/(m³ K) and
# a resistivity in m K/W; and the bumps' and vias' pitch and diameter, in m, from which their
# layers' mixtures follow.
"""TAP-2.5D's pure materials: volumetric heat capacity, in J/(m³ K), and resistivity, in m K/W."""
const TAP_MATERIALS = (
    copper=(capacity=3494400.0, resistivity=0.0025),
    underfill=(capacity=2.32e6, resistivity=0.625),
    silicon=(capacity=1.75e6, resistivity=0.01),
    substrate=(capacity=1.06e6, resistivity=3.33),
    tim=(capacity=4.0e6, resistivity=0.25),
)

"""Each bump field TAP-2.5D models: the copper's diameter and pitch, in m, and its filler."""
const TAP_BUMPS = (
    c4=(diameter=0.000250, pitch=0.000600, filler=:underfill),
    tsv=(diameter=0.000010, pitch=0.000050, filler=:silicon),
    microbump=(diameter=0.000025, pitch=0.000045, filler=:underfill),
)

"""TAP-2.5D's layer thicknesses below the heat spreader, in mm."""
const TAP_THICKNESS = (
    substrate=0.2, c4=0.07, interposer=0.11, microbump=0.01, chip=0.15, tim=0.02
)

# These package parameters come from HotSpot's default configuration, HotSpot 6.0's
# hotspot.config, which TAP-2.5D runs as its util/hotspot.config: the spreader's and the
# sink's thicknesses, their copper's conductivity and volumetric heat capacity, the
# convection resistance and the ambient. TAP-2.5D changes only the sizes: the spreader twice
# the interposer's side and the sink twice the spreader's, the convection resistance scaled
# to keep the heat transfer coefficient of the default 0.1 K/W on a 60 mm sink.
"""HotSpot's heat spreader, heat sink, convection and ambient, as TAP-2.5D runs them."""
const HOTSPOT_PACKAGE = (
    spreader_thickness=1.0,
    sink_thickness=6.9,
    copper_conductivity=400.0,
    copper_capacity=3.55e6,
    heat_transfer=1 / (0.1 * 0.06^2),
    ambient=318.15,
)

"""
    mixture(bump) -> NamedTuple

Return the conductivity, in W/(m K), and the volumetric heat capacity, in J/(m³ K), TAP-2.5D
gives a field of copper `bump`s in their filler: each the mean over the area, the copper
taking a square of the bump's diameter in each square of its pitch.
"""
function mixture(bump)
    copper, filler = TAP_MATERIALS.copper, TAP_MATERIALS[bump.filler]
    ratio = (bump.pitch / bump.diameter)^2 - 1  # filler area over copper area
    conductivity = (1 / copper.resistivity + ratio / filler.resistivity) / (1 + ratio)
    capacity = (copper.capacity + ratio * filler.capacity) / (1 + ratio)
    return (; conductivity, capacity)
end

"""
    tap_materials() -> NamedTuple

Return each material of the converted chip, by name: its conductivity, in W/(m K), its
density, in kg/m³, and its volumetric heat capacity, in J/(m³ K).
"""
function tap_materials()
    pure(m) = (; conductivity=1 / m.resistivity, capacity=m.capacity)
    # TAP-2.5D gives a volumetric heat capacity only; the densities are ours, so that the
    # documents' specific heat times density is TAP-2.5D's capacity.
    return (
        substrate=(; pure(TAP_MATERIALS.substrate)..., density=1850.0),
        c4=(; mixture(TAP_BUMPS.c4)..., density=_mixed_density(TAP_BUMPS.c4)),
        interposer=(; mixture(TAP_BUMPS.tsv)..., density=_mixed_density(TAP_BUMPS.tsv)),
        microbump=(;
            mixture(TAP_BUMPS.microbump)..., density=_mixed_density(TAP_BUMPS.microbump)
        ),
        underfill=(; pure(TAP_MATERIALS.underfill)..., density=UNDERFILL_DENSITY),
        silicon=(; pure(TAP_MATERIALS.silicon)..., density=2330.0),
        tim=(; pure(TAP_MATERIALS.tim)..., density=4000.0),
        copper=(;
            conductivity=HOTSPOT_PACKAGE.copper_conductivity,
            capacity=HOTSPOT_PACKAGE.copper_capacity,
            density=COPPER_DENSITY,
        ),
    )
end

"""The density we give copper, in kg/m³."""
const COPPER_DENSITY = 8933.0

"""The density we give underfill, in kg/m³."""
const UNDERFILL_DENSITY = 2000.0

"""The density of a field of `bump`s, the area-weighted mean of copper's and its filler's."""
function _mixed_density(bump)
    filler = bump.filler == :silicon ? 2330.0 : UNDERFILL_DENSITY
    ratio = (bump.pitch / bump.diameter)^2 - 1
    return (COPPER_DENSITY + ratio * filler) / (1 + ratio)
end

"""
    Rect

A rectangle `(west, south, east, north)`, in mm.
"""
const Rect = NTuple{4,Float64}

"""
    placed_chiplets(system, placement) -> Vector{NamedTuple}

Return each chiplet of `system` where `placement` puts it: its `die`, a `Rect`, and the four
`rims` of its microbump ring, south, west, east and north, laid as TAP-2.5D lays them, each
overlapping the next at one corner. `placement` holds TAP-2.5D's `x` and `y`, the chiplets'
centres in mm, `rotated`, whether each is turned a quarter, and the `link_type`.
"""
function placed_chiplets(system, placement)
    rings = ring_widths(system, placement.link_type)
    return map(eachindex(system.widths)) do i
        w, h = system.widths[i], system.heights[i]
        placement.rotated[i] && ((w, h) = (h, w))
        r = rings[i]
        x0, y0 = placement.x[i] - w / 2 - r, placement.y[i] - h / 2 - r
        die = _rounded.((x0 + r, y0 + r, x0 + r + w, y0 + r + h))
        rims = [
            _rounded.((x0, y0, x0 + w + r, y0 + r)),
            _rounded.((x0, y0 + r, x0 + r, y0 + h + 2r)),
            _rounded.((x0 + w + r, y0, x0 + w + 2r, y0 + h + r)),
            _rounded.((x0 + r, y0 + h + r, x0 + w + 2r, y0 + h + 2r)),
        ]
        return (; die, rims, outline=_rounded.((x0, y0, x0 + w + 2r, y0 + h + 2r)))
    end
end

"""
    interposer_frame(side, granularity) -> Vector{Rect}

Return the frame of microbumps TAP-2.5D lays round the interposer's edge, half the placer's
`granularity` wide, as four rectangles: south, north, west, east.
"""
function interposer_frame(side, granularity)
    g = granularity / 2
    return Rect[
        (g, 0.0, side - g, g),
        (g, side - g, side - g, side),
        (0.0, 0.0, g, side),
        (side - g, 0.0, side, side),
    ]
end

"""
    white_space(outlines, inside::Rect) -> Vector{Rect}

Return rectangles covering `inside` less every rectangle of `outlines`, cut on every edge of
them, and joined along each column where they meet.
"""
function white_space(outlines, inside::Rect)
    (W, S, E, N) = inside
    xs = sort!(unique!([W; E; [o[1] for o in outlines]; [o[3] for o in outlines]]))
    ys = sort!(unique!([S; N; [o[2] for o in outlines]; [o[4] for o in outlines]]))
    filter!(x -> W <= x <= E, xs)
    filter!(y -> S <= y <= N, ys)
    free = Rect[]
    for (a, b) in zip(xs, xs[2:end]), (c, d) in zip(ys, ys[2:end])
        cx, cy = (a + b) / 2, (c + d) / 2
        any(o -> o[1] < cx < o[3] && o[2] < cy < o[4], outlines) && continue
        if !isempty(free) && free[end][1] == a && free[end][3] == b && free[end][4] == c
            free[end] = (a, free[end][2], b, d)
        else
            push!(free, (a, c, b, d))
        end
    end
    return free
end

# A grid line closer than this to a rectangle's edge does not cut it, so that no piece is a
# sliver thinner than the documents' rounding.
"""The thinnest piece, in mm, a grid line may cut from a rectangle."""
const SLIVER = 1.0e-3

"""
    cut(rect::Rect, lines_x, lines_y) -> Vector{Rect}

Return the pieces the grid lines `lines_x` and `lines_y` cut `rect` into, west to east, then
south to north; a line within `SLIVER` of an edge is not cut.
"""
function cut(rect::Rect, lines_x, lines_y)
    (W, S, E, N) = rect
    xs = [W; filter(x -> W + SLIVER < x < E - SLIVER, lines_x); E]
    ys = [S; filter(y -> S + SLIVER < y < N - SLIVER, lines_y); N]
    return Rect[
        _rounded.((a, c, b, d)) for (c, d) in zip(ys, ys[2:end]) for
        (a, b) in zip(xs, xs[2:end])
    ]
end

"""
    die_pieces(die::Rect, columns, rows) -> Vector{Rect}

Return `die` cut into `columns` × `rows` equal pieces, west to east, then south to north.
"""
function die_pieces(die::Rect, columns, rows)
    (W, S, E, N) = die
    xs = range(W, E; length=columns + 1)
    ys = range(S, N; length=rows + 1)
    return Rect[
        _rounded.((xs[i], ys[j], xs[i + 1], ys[j + 1])) for j in 1:rows for i in 1:columns
    ]
end

"""
    die_grid(system, side, cells) -> Vector{Tuple{Int,Int}}

Return how many pieces, across its width and its height as `system` writes them, each
chiplet is cut into: the number nearest to a cell of `side / cells` mm, at least one.
"""
function die_grid(system, side, cells)
    h = side / cells
    return [
        (max(1, round(Int, w / h)), max(1, round(Int, l / h))) for
        (w, l) in zip(system.widths, system.heights)
    ]
end

"""
    tap_layers(system, placement; side, cells) -> NamedTuple

Return the pieces of every *Layer* below the spreader for `placement` of `system` on an
interposer of `side` mm, each a `Rect`: `plane`, the pieces of the whole interposer, which
the substrate, the C4 layer and the interposer are cut into, and the spreader and the sink
under the interposer; `microbump`, those under the chiplets, their rings and the frame;
`microbump_fill` and `chip_fill`, the underfill between them; `chip_edge`, the frame; and
`dies`, for each chiplet its powered pieces, `active`, and the pieces of its ring, `rims`. A
chiplet is cut into equal pieces of about one cell of a grid of `cells` × `cells`, its ring
along the same lines, `2 (columns + rows)` pieces, and everything else on that grid.

Every *Layer* is cut into the same pieces wherever it covers the plane, so that each piece
lies exactly over the piece below it. Throws `ArgumentError` where a chiplet with its ring
reaches into the frame round the interposer's edge, half the placer's granularity wide.
"""
function tap_layers(system, placement; side, cells)
    lines = collect(range(0.0, side; length=cells + 1))
    chiplets = placed_chiplets(system, placement)
    frame = interposer_frame(side, system.granularity)
    g = system.granularity / 2
    for (i, c) in enumerate(chiplets)
        (W, S, E, N) = c.outline
        (W >= g && S >= g && E <= side - g && N <= side - g) || throw(
            ArgumentError(
                "chiplet $(i) with its microbump ring, $(c.outline), reaches into the " *
                "interposer's frame of microbumps, $(g) mm wide",
            ),
        )
    end
    free = white_space([c.outline for c in chiplets], (g, g, side - g, side - g))
    pieces(rects) = reduce(vcat, [cut(r, lines, lines) for r in rects]; init=Rect[])
    grid = die_grid(system, side, cells)
    dies = map(zip(chiplets, grid, placement.rotated)) do (chiplet, (m, n), rotated)
        columns, rows = rotated ? (n, m) : (m, n)
        (W, S, E, N) = chiplet.die
        xs = collect(range(W, E; length=columns + 1))[2:(end - 1)]
        ys = collect(range(S, N; length=rows + 1))[2:(end - 1)]
        south, west, east, north = chiplet.rims
        none = Float64[]
        rims = [
            cut(south, xs, none);
            cut(west, none, ys);
            cut(east, none, ys);
            cut(north, xs, none)
        ]
        return (; active=die_pieces(chiplet.die, columns, rows), rims)
    end
    # A piece of a thin Layer that lay under two pieces of the Layer above would be one
    # temperature joined to both, a short between them far stronger than the Layer above
    # conducts sideways: 10 µm of microbumps under 150 µm of silicon join two pieces about
    # fifty times more strongly than the silicon does. So every Layer is cut alike. For the
    # same reason no piece is long: a ring left in four strips is one temperature along a
    # whole side of the chiplet, in the sink too, where it ties the copper along that side.
    under_dies = reduce(vcat, [[d.active; d.rims] for d in dies])
    edge, fill = pieces(frame), pieces(free)
    return (;
        plane=[under_dies; edge; fill],
        microbump=[under_dies; edge],
        microbump_fill=fill,
        chip_edge=edge,
        chip_fill=fill,
        dies,
    )
end

"""
    package_pieces(plane, side, package_cells) -> NamedTuple

Return the pieces of HotSpot's spreader and sink under TAP-2.5D's sizes, for an interposer
of `side` mm at the origin, and each one's `extent`: the spreader, twice the interposer's
side and centred on it, and the sink, twice the spreader's. Under the interposer both are cut
into the pieces `plane`; outside it, on a grid of `package_cells` cells across the
interposer's side, continued to the sink's edge.
"""
function package_pieces(plane, side, package_cells)
    under = plane
    interposer = (0.0, 0.0, side, side)
    spreader = _rounded.((-side / 2, -side / 2, 3side / 2, 3side / 2))
    sink = _rounded.((-3side / 2, -3side / 2, 5side / 2, 5side / 2))
    coarse = collect(range(sink[1], sink[3]; length=4 * package_cells + 1))
    outside(inner, outer) =
        reduce(vcat, [cut(r, coarse, coarse) for r in _ring(inner, outer)])
    round_spreader = outside(interposer, spreader)
    return (;
        spreader=(extent=spreader, pieces=[under; round_spreader]),
        sink=(extent=sink, pieces=[under; round_spreader; outside(spreader, sink)]),
    )
end

"""
    _ring(inner::Rect, outer::Rect) -> Vector{Rect}

Return the eight rectangles that fill `outer` round `inner`: four sides, then four corners.
"""
function _ring(inner::Rect, outer::Rect)
    (w, s, e, n), (W, S, E, N) = inner, outer
    return Rect[
        (w, n, e, N),
        (w, S, e, s),
        (e, s, E, n),
        (W, s, w, n),
        (e, n, E, N),
        (W, n, w, N),
        (e, S, E, s),
        (W, S, w, s),
    ]
end

# A coordinate in mm is rounded to the nanometre, so that the same edge computed two ways
# prints the same.
"""A length in mm, rounded to the nanometre."""
_rounded(x) = round(x; digits=6)

"""A number as YAML or CSV text: an integral value without its `.0`."""
_text(x::Real) = isinteger(x) ? string(Int(x)) : string(x)

"""A physical constant as text, to six significant digits."""
_constant(x::Real) = _text(round(x; sigdigits=6))

"""A `Rect` as a YAML flow list."""
_list(rect) = "[" * join(_text.(rect), ", ") * "]"

"""Each of `lines` as a YAML comment line."""
_comment(lines) = join("# $(line)\n" for line in lines)

"""The licence line every converted file carries."""
const LICENCE_LINE = "TAP-2.5D's licence, Apache-2.0, in demos/tap25d/LICENSE, covers this file."

"""
    convert_system(folder; config, names, placements, cells, package_cells, about, side)

Write into `folder` the chip converted from TAP-2.5D's system configuration `config`:
`chip.yaml`, one floorplan per placement in `floorplans/`, `power_models/`, `workloads/` and
`scenarios/steady.yaml`, replacing what is there.

# Arguments
- `names`: each chiplet's name, in the configuration's order.
- `placements`: a `NamedTuple` of placements by name, each as [`placed_chiplets`](@ref) takes
  it; each becomes `floorplans/<name>.yaml`.
- `cells`: the number of cells across the interposer of the grid every *Layer* is cut on; a
  chiplet is cut into equal pieces of about one cell each.
- `package_cells`: the number of cells across the interposer's side of the coarser grid the
  spreader and the sink are cut on outside the interposer.
- `side`: the interposer's side in mm; left out, the configuration's `intp_size`.
- `about`: lines describing the system, written at the top of `chip.yaml`.
"""
function convert_system(
    folder;
    config,
    names,
    placements,
    cells,
    package_cells,
    about,
    side=read_tap_config(config).intp_size,
)
    system = read_tap_config(config)
    grid = die_grid(system, side, cells)
    mkpath.(
        joinpath.(folder, ["floorplans", "power_models", "scenarios", "workloads/data"])
    )
    write_chip(joinpath(folder, "chip.yaml"), names, grid, side; about)
    for (placement_name, placement) in pairs(placements)
        write_floorplan(
            joinpath(folder, "floorplans", "$(placement_name).yaml"),
            tap_layers(system, placement; side, cells),
            side,
            package_cells,
            names;
            placement_name,
        )
    end
    write_power_models(joinpath(folder, "power_models"))
    write_workload(joinpath(folder, "workloads"), names, system.powers, grid)
    write_scenario(joinpath(folder, "scenarios", "steady.yaml"), names)
    return nothing
end

"""The *Layers* of the converted chip, from the bottom, and what each rests on."""
const LAYERS = (
    (name="SUBSTRATE", material="substrate", thickness=:substrate, rests="datum: true"),
    (name="C4", material="c4", thickness=:c4, rests="on: SUBSTRATE"),
    (name="INTERPOSER", material="interposer", thickness=:interposer, rests="on: C4"),
    (name="MICROBUMPS", material="microbump", thickness=:microbump, rests="on: INTERPOSER"),
    (
        name="MICROBUMP_FILL",
        material="underfill",
        thickness=:microbump,
        rests="on: INTERPOSER",
    ),
    (name="CHIPLETS", material="silicon", thickness=:chip, rests="on: MICROBUMPS"),
    (name="CHIP_EDGE", material="microbump", thickness=:chip, rests="on: MICROBUMPS"),
    (name="CHIP_FILL", material="underfill", thickness=:chip, rests="on: MICROBUMP_FILL"),
)

"""
The thickness in mm of the *Interface* that carries the convection under the ambient; its
material's conductivity is chosen so that it has HotSpot's heat transfer coefficient.
"""
const CONVECTION_THICKNESS = 1.0

"""
    write_chip(path, names, grid, side; about)

Write the chip document: the materials, TAP-2.5D's stack under HotSpot's spreader and sink,
and one *Chiplet* node per name, its powered pieces under `ACTIVE` running the *Activity* of
the chiplet's name, as many as `grid` gives it, and the pieces of its ring, drawing no
power.
"""
function write_chip(path, names, grid, side; about)
    materials = tap_materials()
    material_lines = join(
        "  $(name): {conductivity: $(_constant(m.conductivity)), density: " *
        "$(_constant(m.density)), specific_heat: $(_constant(m.capacity / m.density))}\n"
        for (name, m) in pairs(materials)
    )
    convection = _constant(CONVECTION_THICKNESS / 1000 * HOTSPOT_PACKAGE.heat_transfer)
    layers = join(
        "  - {layer: $(l.name), material: $(l.material), thickness: " *
        "$(_text(TAP_THICKNESS[l.thickness])), $(l.rests)}\n" for l in LAYERS
    )
    tree = join(
        _chiplet_entry(name, columns * rows, 2 * (columns + rows)) for
        (name, (columns, rows)) in zip(names, grid)
    )
    header = [
        about
        "Converted from TAP-2.5D's configuration by demos/tap25d/convert.jl, with the"
        "materials and thicknesses TAP-2.5D gives HotSpot, and the specific heats split"
        "from TAP-2.5D's volumetric capacities by densities of our choosing. The package"
        "parameters, the spreader's and the sink's thicknesses and copper, the"
        "convection and the ambient, come from HotSpot's default configuration, at the"
        "sizes TAP-2.5D sets ($(_text(2side)) and $(_text(4side)) mm). Lengths in mm."
        LICENCE_LINE
    ]
    write(
        path,
        """
        $(_comment(header))vocabulary:
          kinds: [chiplet, component, block]
          voltage_domains: [VDD]
          clock_domains: [CLK]
          power_models: [chiplet, passive]
          activities: [$(join(names, ", "))]
        materials:
        $(material_lines)  convection: {conductivity: $(convection), density: 1, specific_heat: 1}   # HotSpot's heat transfer coefficient
          air: {conductivity: 1000, density: .inf, specific_heat: .inf}
        stack:
        $(layers)  - layer: SPREADER
            material: copper
            thickness: $(_text(HOTSPOT_PACKAGE.spreader_thickness))
            on: CHIPLETS
            interface: [{face: bottom, material: tim, thickness: $(_text(TAP_THICKNESS.tim))}]
          - {layer: SINK, material: copper, thickness: $(_text(HOTSPOT_PACKAGE.sink_thickness)), on: SPREADER}
          - layer: AMBIENT
            material: air
            thickness: 1
            on: SINK
            interface: [{face: bottom, material: convection, thickness: $(_text(CONVECTION_THICKNESS))}]
        voltage_domains:
          VDD: {nominal: 1, matching: "**"}
        clock_domains:
          CLK: {nominal: 1e+09, matching: "**"}
        power_models:
          chiplet: {file: power_models/chiplet.yaml}
          passive: {file: power_models/passive.yaml}
        tree:
        $(tree)""",
    )
    return nothing
end

"""
    _chiplet_entry(name, pieces, rims) -> String

Return the chip tree's entry for the chiplet `name`: `ACTIVE`, running the *Activity* `name`,
with `pieces` *Blocks* `P1`, `P2`, …, and the `rims` *Blocks* `RIM1`, `RIM2`, … of its
microbump ring, drawing no power.
"""
function _chiplet_entry(name, pieces, rims)
    blocks = join("          - {block: P$(k)}\n" for k in 1:pieces)
    rims = join("      - {block: RIM$(k)}\n" for k in 1:rims)
    return """
          - chiplet: $(name)
            power_model: passive
            contains:
              - component: ACTIVE
                power_model: chiplet
                activity: $(name)
                contains:
        $(blocks)$(rims)"""
end

# The pieces are rectangles that touch exactly, so two pieces a gap apart never exchange
# heat across it: a chiplet's silicon must not reach the next chiplet's across the underfill,
# which lies on a Layer of its own.
"""The largest gap in mm across which two pieces of one *Layer* count as adjacent."""
const ADJACENCY_DISTANCE = 0.0005

"""
    write_floorplan(path, layers, side, package_cells, names; placement_name)

Write the floorplan of one placement, from the pieces [`tap_layers`](@ref) returns: the
chiplets' pieces as *Footprints* on `CHIPLETS`, whose outline is the interposer; every other *Layer*'s pieces as *Sites* with
an extent, written once in a *Template* per kind (`dies`, under the chiplets and their rings;
`edge`, the frame; `fill`, the underfill between) and placed on each *Layer* they cut, whose
outline is the union of what it holds; the spreader and the sink from
[`package_pieces`](@ref), under the interposer the three *Templates* again.
"""
function write_floorplan(path, layers, side, package_cells, names; placement_name)
    package = package_pieces(Rect[], side, package_cells)
    footprints = String[]
    for (name, die) in zip(names, layers.dies)
        for (k, piece) in enumerate(die.active)
            push!(
                footprints,
                "      - {path: /$(name)/ACTIVE/P$(k), footprint: $(_list(piece))}\n",
            )
        end
        for (k, piece) in enumerate(die.rims)
            push!(
                footprints, "      - {path: /$(name)/RIM$(k), footprint: $(_list(piece))}\n"
            )
        end
    end
    under_dies = reduce(vcat, [[d.active; d.rims] for d in layers.dies])
    header = [
        "Placement `$(placement_name)`: the chiplets' centres as TAP-2.5D's x and y, in mm, on"
        "a $(_text(side)) mm interposer whose south-west corner is at the origin. Every Layer"
        "from the substrate to the spreader is cut into the same rectangles where it covers"
        "the plane, written once in the templates; the chiplets' Layer holds their pieces"
        "and rims, the others pieces of no Node. Converted by demos/tap25d/convert.jl."
        LICENCE_LINE
    ]
    plane = ["dies", "edge", "fill"]
    text = """
        $(_comment(header))vocabulary:
          adjacency_distance: $(_text(ADJACENCY_DISTANCE))
        templates:
        $(_template("dies", under_dies))$(_template("edge", layers.chip_edge))$(_template("fill", layers.chip_fill))floorplan:
          - {layer: AMBIENT, extent: $(_list(package.sink.extent))}
        $(_layer_entry("SINK", plane, package.sink.pieces))$(_layer_entry("SPREADER", plane, package.spreader.pieces))  - layer: CHIPLETS
            extent: $(_list((0.0, 0.0, side, side)))
            contains:
        $(join(footprints))$(_layer_entry("CHIP_EDGE", ["edge"]))$(_layer_entry("CHIP_FILL", ["fill"]))$(_layer_entry("MICROBUMPS", ["dies", "edge"]))$(_layer_entry("MICROBUMP_FILL", ["fill"]))$(_layer_entry("INTERPOSER", plane))$(_layer_entry("C4", plane))$(_layer_entry("SUBSTRATE", plane))"""
    write(path, text)
    return nothing
end

"""
    _template(name, pieces) -> String

Return the floorplan's *Template* `name`: one *Site* per piece of `pieces`, each with its
extent, so that each piece is one *Tile* wherever the *Template* is placed.
"""
function _template(name, pieces)
    sites = join("      - extent: $(_list(piece))\n" for piece in pieces)
    return """
          $(name):
            contains:
        $(sites)"""
end

"""
    _layer_entry(layer, templates, pieces=Rect[]) -> String

Return the floorplan's entry for a *Layer* of no *Footprint*: a *Placement* of each of
`templates`, and one *Site* per piece of `pieces`; its outline, left out, is the union of
them.
"""
function _layer_entry(layer, templates, pieces=Rect[])
    placed = join("      - {from: $(template)}\n" for template in templates)
    sites = join("      - extent: $(_list(piece))\n" for piece in pieces)
    return """
          - layer: $(layer)
            contains:
        $(placed)$(sites)"""
end

"""
    write_power_models(folder)

Write the two power models: a chiplet's pieces, whose power the workload gives whole, and
the rims, which draw none.
"""
function write_power_models(folder)
    write(
        joinpath(folder, "chiplet.yaml"),
        """
        # A chiplet piece's power is given whole by the workload, as the CMOS model's
        # P_act, the power drawn whatever the voltage and the frequency; no switching
        # capacitance and no leakage.
        dynamic: {type: cmos_dynamic}
        static: {type: no_static}
        """,
    )
    write(
        joinpath(folder, "passive.yaml"),
        """
        # The rims of the chiplets' microbump rings, drawing no power.
        dynamic: {type: no_dynamic}
        static: {type: no_static}
        """,
    )
    return nothing
end

"""
    write_workload(folder, names, powers, grid)

Write the workload `constant.yaml`: one *Sequence* per chiplet, its power in W from `powers`
shared equally among the pieces `grid` cuts it into, each piece running the chiplet's
*Activity*, held for one second and restarted.
"""
function write_workload(folder, names, powers, grid)
    data = join("  $(name): data/$(name).csv\n" for name in names)
    write(
        joinpath(folder, "constant.yaml"),
        """
        # Each chiplet's power from TAP-2.5D's configuration, constant, as the CMOS
        # model's pact of each of its pieces: the chiplet's power over its pieces.
        # $(LICENCE_LINE)
        type: trace
        data:
        $(data)""",
    )
    for (name, power, (columns, rows)) in zip(names, powers, grid)
        write(
            joinpath(folder, "data", "$(name).csv"),
            "seconds,ceq,pact\n1,0,$(_constant(power / (columns * rows)))\n",
        )
    end
    return nothing
end

"""
    write_scenario(path, names)

Write the scenario `steady.yaml`: every chiplet's *Activity* reading its *Sequence* of the
constant workload, restarting when it ends, from HotSpot's ambient.
"""
function write_scenario(path, names)
    activities = join(
        "      $(name): {sequence: $(name), idle: {ceq: 0}, at_end: restart}\n" for
        name in names
    )
    write(
        path,
        """
        # Every chiplet draws its constant power, from the ambient of HotSpot's default
        # configuration.
        until: limit
        run:
          dt: 0.01
          duration: 1.0
          initial_temperature: $(_text(HOTSPOT_PACKAGE.ambient))
        workloads:
          - workload: ../workloads/constant.yaml
            activities:
        $(activities)""",
    )
    return nothing
end
