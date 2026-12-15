# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

"""
HotSpot's file formats, read and converted to CalvanaEngine's documents, for every source
of demos whose files are in them: a floorplan (`.flp`), a power trace (`.ptrace`), a
configuration (`.config`) and a layer configuration (`.lcf`) become a chip, a floorplan,
power models, a workload and a scenario, written as YAML and CSV; a power trace is also
written back, to run HotSpot itself on a demo's power. Each source imports what it needs by
name.
"""
module HotSpotFormat

# The package follows HotSpot's block model: the spreader and the sink each have a piece
# under every unit of the die, and around the die and around the spreader rings of four
# sides and four corners, rectangles where HotSpot draws one trapezoid a side.

"""
    read_flp(path) -> Vector{NamedTuple}

Read a HotSpot floorplan: each unit's `name`, `left`, `bottom`, `width` and `height`, in
metres, in the file's order. Only the first five columns are read; a unit's own specific
heat and resistivity, HotSpot's optional sixth and seventh columns, are not converted.
"""
function read_flp(path)
    units = @NamedTuple{
        name::String, left::Float64, bottom::Float64, width::Float64, height::Float64
    }[]
    for line in eachline(path)
        fields = split(line)
        (isempty(fields) || startswith(first(fields), "#")) && continue
        width, height, left, bottom = parse.(Float64, fields[2:5])
        push!(units, (; name=String(fields[1]), left, bottom, width, height))
    end
    return units
end

"""
    read_ptrace(path) -> NamedTuple

Read a HotSpot power trace: the units' `names`, from its first line, and `power`, in W, a
matrix with one row per unit and one column per line of the trace.
"""
function read_ptrace(path)
    lines = filter(!isempty ∘ strip, readlines(path))
    names = String.(split(first(lines)))
    power = reduce(hcat, [parse.(Float64, split(line)) for line in lines[2:end]])
    return (; names, power)
end

"""
    write_ptrace(path, names, power)

Write a HotSpot power trace: the unit `names` on the first line, then one line per column of
`power`, a matrix in W with one row per unit, tab-separated, each value to six significant
digits. [`read_ptrace`](@ref) reads it back.
"""
function write_ptrace(path, names, power)
    open(path, "w") do io
        println(io, join(names, '\t'))
        for column in eachcol(power)
            println(io, join(_constant.(column), '\t'))
        end
    end
    return nothing
end

"""
    read_config(path) -> Dict{String,String}

Read a HotSpot configuration: each option's value as written, by the option's name without
its leading `-`.
"""
function read_config(path)
    options = Dict{String,String}()
    for line in eachline(path)
        fields = split(line)
        (length(fields) >= 2 && startswith(first(fields), "-")) || continue
        options[first(fields)[2:end]] = fields[2]
    end
    return options
end

"""
    read_lcf(path) -> Vector{NamedTuple}

Read a HotSpot layer configuration, the stack of its grid model, in the file's order: layer
0 first, the farthest from the heatsink, the last against HotSpot's spreader. For each
layer, its `number`, whether it conducts `lateral`ly and dissipates `power`, its volumetric
`specific_heat` in J/(m³·K), its `resistivity` in m·K/W, its `thickness` in m and its
`floorplan`, the path as written in the file. Lines starting with `#` and blank lines are
skipped; each layer is seven lines in that order.

Throws `ArgumentError` when the lines left are not a whole number of layers.
"""
function read_lcf(path)
    lines = [
        strip(line) for
        line in eachline(path) if !isempty(strip(line)) && !startswith(strip(line), "#")
    ]
    rem(length(lines), 7) == 0 || throw(
        ArgumentError(
            "$(path) holds $(length(lines)) value lines, not seven for each layer"
        ),
    )
    return [
        (
            number=parse(Int, lines[k]),
            lateral=lines[k + 1] == "Y",
            power=lines[k + 2] == "Y",
            specific_heat=parse(Float64, lines[k + 3]),
            resistivity=parse(Float64, lines[k + 4]),
            thickness=parse(Float64, lines[k + 5]),
            floorplan=String(lines[k + 6]),
        ) for k in 1:7:length(lines)
    ]
end

"""
    convert_example(folder; flp, ptrace, config, socket, materials, workload, duration, dt,
                    about, licence, origin="HotSpot's files", periphery=PERIPHERY)

Write into `folder` a chip converted from HotSpot's files `flp`, `ptrace` and `config`:
`chip.yaml`, `floorplan.yaml`, `power_models/`, `workloads/` and `scenarios/`, replacing
what is there. The chip is [`convert_chip`](@ref)'s, with each unit's power the trace's.

# Arguments
- `socket`, `materials`, `about`, `licence`, `origin`, `periphery`: as for
  [`convert_chip`](@ref).
- `workload`: the name of the workload and of the scenario that replays it.
- `duration`, `dt`: the scenario's length and *Step*, in s.

Throws `ArgumentError` when a unit of `flp` has no column in `ptrace`, and as
[`convert_chip`](@ref) does.
"""
function convert_example(
    folder;
    flp,
    ptrace,
    config,
    socket,
    materials,
    workload,
    duration,
    dt,
    about,
    licence,
    origin="HotSpot's files",
    periphery=PERIPHERY,
)
    convert_chip(folder; flp, config, socket, materials, about, licence, origin, periphery)
    trace = read_ptrace(ptrace)
    options = read_config(config)
    names = [unit.name for unit in read_flp(flp)]
    mkpath.(joinpath.(folder, ["scenarios", "workloads/data"]))
    interval = parse(Float64, options["sampling_intvl"])
    write_trace_workload(joinpath(folder, "workloads"), workload, trace, names, interval)
    ambient = parse(Float64, options["ambient"])
    write_scenario(
        joinpath(folder, "scenarios", "$(workload).yaml"),
        workload,
        names,
        ambient;
        duration,
        dt,
    )
    return nothing
end

"""
    convert_chip(folder, units, options; socket, materials, about, licence,
                 origin="HotSpot's files", segments=name -> (name,), voltage=1,
                 frequency=1e9, unit_power=UNIT_POWER, periphery=PERIPHERY)
    convert_chip(folder; flp, config, kwargs...)

Write into `folder` a chip converted from a HotSpot floorplan's `units` (from
[`read_flp`](@ref)) and configuration `options` (from [`read_config`](@ref)), in HotSpot's
block model: `chip.yaml`, `floorplan.yaml` and `power_models/`, replacing what is there.
Each unit is a *Leaf* of the die running the *Activity* of the unit's name, under the CMOS
model with no leakage. The second form reads the files `flp` and `config` first.

# Arguments
- `socket`: the name of the die's *Socket*, which holds the units.
- `materials`: for each of HotSpot's roles `chip`, `interface`, `spreader` and `sink`, a
  `(name, density)`, the density in kg/m³. The conductivity and the volumetric heat
  capacity come from `options`, so the specific heat is the capacity over `density`. Roles
  with the same `name` share one material.
- `about`: lines describing the chip, written at the top of `chip.yaml`.
- `licence`: the sentence naming the licence that covers the converted files, as one line
  or a vector of lines, written in the header of `chip.yaml` and `floorplan.yaml`.
- `origin`: whose files these are, in the headers' "Converted from …".
- `segments`: a unit's path below the *Socket*, as a tuple of names, from its name. Left
  out, each unit is a *Block* directly under the *Socket*; a unit of two segments, such as
  `("C_0", "FPU")`, is a *Block* in a *Component* named by the first, one *Component* for
  all the units that share it.
- `voltage`, `frequency`: the nominal values of the chip's one voltage domain, in V, and
  one clock domain, in Hz.
- `unit_power`: the comment lines at the top of the units' power model, saying how their
  workload gives their power.
- `periphery`: how the spreader around the die, and the sink around the spreader, are cut,
  a `(rings, cuts)`: `rings` rings of four sides and four corners, each side cut in `cuts`
  pieces along its length (see [`package_layers`](@ref)). Left out, it is `PERIPHERY`.

Throws `ArgumentError` when two roles share a material name with different properties in
`options`. Note that the units are taken as they are: two that overlap make a floorplan
the engine refuses at load.
"""
function convert_chip(
    folder,
    units,
    options;
    socket,
    materials,
    about,
    licence,
    origin="HotSpot's files",
    segments=name -> (name,),
    voltage=1,
    frequency=1e9,
    unit_power=UNIT_POWER,
    periphery=PERIPHERY,
)
    layers = package_layers(units, options; socket, periphery)
    provenance = "Converted from $(origin) by demos/formats/HotSpotFormat.jl."
    mkpath(joinpath(folder, "power_models"))
    write_chip(
        joinpath(folder, "chip.yaml"),
        layers,
        [unit.name for unit in units],
        options;
        materials,
        about=[about; "$(provenance) Lengths in mm."; licence],
        segments,
        voltage,
        frequency,
    )
    write_floorplan(
        joinpath(folder, "floorplan.yaml"),
        layers,
        [provenance; licence];
        segments,
        periphery,
    )
    write_power_models(joinpath(folder, "power_models"), socket, unit_power)
    return nothing
end

function convert_chip(folder; flp, config, kwargs...)
    return convert_chip(folder, read_flp(flp), read_config(config); kwargs...)
end

"""
The comment of the units' power model where a trace gives each unit's power whole.
"""
const UNIT_POWER = [
    "A unit's power is given whole by the trace, as the CMOS model's P_act, the",
    "power drawn whatever the voltage and the frequency; no switching capacitance",
    "and no leakage.",
]

# The spreader and the sink around the die are cut in eight rings, each side of a ring cut
# in four along the die's edge, because that is where the engine meets HotSpot's block
# model. HotSpot spreads the heat there through one trapezoid a side, with an analytic
# spreading resistance. One ring of rectangles, centroid to centroid, holds the heat in: on
# EV6 it ran the units 0.6 to 1.4 K above HotSpot's steady state, and on HotSniper's
# four-core chip 1.6 to 2.1 K above, where eight rings came within 0.4 K below to 0.4 K
# above. Thinner rings let the heat out, but a side of a ring
# is one temperature along the whole edge of the die, so a thin side carries heat along the
# edge from hot units to cool ones: with eight uncut rings EV6's hottest units fell 0.8 K
# below HotSpot, and more rings made it worse. Cutting the sides along the edge stops that.
# Eight rings cut in four put EV6 within 0.15 K of HotSpot and keep it under 2,000 states,
# so the engine steps it by its exact method.
"""
How the spreader around the die, and the sink around the spreader, are cut by default:
`rings` rings, each side of a ring cut in `cuts` pieces along its length.
"""
const PERIPHERY = (rings=8, cuts=4)

"""
    package_layers(units, options; socket, periphery=PERIPHERY) -> Vector{NamedTuple}

Return the *Layers* of HotSpot's block model, from the top: the ambient, the sink, the
spreader and the die. Each has its `name`, its `socket`, its `extent` and its `pieces`, each
piece a `(name, footprint)`; extents and footprints are `(west, south, east, north)` in mm,
the die at the centre of the spreader and the sink. The die's pieces are named as the units.
Around the die and around the spreader, `periphery.rings` rings of four sides and four
corners, from the inside out, their edges evenly spaced, each side cut in
`periphery.cuts` equal pieces along its length.
"""
function package_layers(units, options; socket, periphery=PERIPHERY)
    sink_side = 1000 * parse(Float64, options["s_sink"])
    spreader_side = 1000 * parse(Float64, options["s_spreader"])
    die_width = 1000 * maximum(unit.left + unit.width for unit in units)
    die_height = 1000 * maximum(unit.bottom + unit.height for unit in units)
    x0, y0 = (sink_side - die_width) / 2, (sink_side - die_height) / 2
    footprint(unit) = _rounded.((
        1000 * unit.left + x0,
        1000 * unit.bottom + y0,
        1000 * (unit.left + unit.width) + x0,
        1000 * (unit.bottom + unit.height) + y0,
    ))
    spreader_start = (sink_side - spreader_side) / 2
    sink = _rounded.((0.0, 0.0, sink_side, sink_side))
    spreader = _rounded.((
        spreader_start,
        spreader_start,
        spreader_start + spreader_side,
        spreader_start + spreader_side,
    ))
    die = _rounded.((x0, y0, x0 + die_width, y0 + die_height))
    under_die = [(unit.name, footprint(unit)) for unit in units]
    around_die = _rings(die, spreader, periphery)
    return [
        (name="AMBIENT", socket="", extent=sink, pieces=Tuple{String,NTuple{4,Float64}}[]),
        (
            name="SINK",
            socket="SINK",
            extent=sink,
            pieces=[
                _prefixed("SI_", under_die)
                _prefixed("SR_", around_die)
                _prefixed("SI_", _rings(spreader, sink, periphery))
            ],
        ),
        (
            name="SPREADER",
            socket="SPREADER",
            extent=spreader,
            pieces=[_prefixed("SP_", under_die); _prefixed("SP_", around_die)],
        ),
        (name="DIE", socket=socket, extent=die, pieces=under_die),
    ]
end

"""
    _ring(inner, outer, cuts, number="") -> Vector{Tuple{String,NTuple{4,Float64}}}

Return the rectangles that fill `outer` around `inner`: the four sides `N`, `S`, `E`, `W`,
each cut in `cuts` equal pieces along its length, then the corners `NE`, `NW`, `SE`, `SW`.
Each is named by its side or corner and `number`; where `cuts` is more than one, a side's
pieces then take their own number from 1 after `_`, from west to east or from south to
north.
"""
function _ring(inner, outer, cuts, number="")
    (w, s, e, n), (W, S, E, N) = inner, outer
    x(k) = _rounded(w + (e - w) * k / cuts)
    y(k) = _rounded(s + (n - s) * k / cuts)
    name(side, k) = cuts == 1 ? "$(side)$(number)" : "$(side)$(number)_$(k)"
    return [
        [(name("N", k), (x(k - 1), n, x(k), N)) for k in 1:cuts]
        [(name("S", k), (x(k - 1), S, x(k), s)) for k in 1:cuts]
        [(name("E", k), (e, y(k - 1), E, y(k))) for k in 1:cuts]
        [(name("W", k), (W, y(k - 1), w, y(k))) for k in 1:cuts]
        ("NE$(number)", (e, n, E, N))
        ("NW$(number)", (W, n, w, N))
        ("SE$(number)", (e, S, E, s))
        ("SW$(number)", (W, S, w, s))
    ]
end

"""
    _rings(inner, outer, (; rings, cuts)) -> Vector{Tuple{String,NTuple{4,Float64}}}

Return the pieces that fill `outer` around `inner` in `rings` rings, from the inside out,
their edges evenly spaced between `inner`'s and `outer`'s, each ring's sides cut in `cuts`;
each named as by [`_ring`](@ref), with its ring's number from 1 where `rings` is more than
one.
"""
function _rings(inner, outer, (; rings, cuts))
    rings == 1 && return _ring(inner, outer, cuts)
    box(k) = _rounded.(inner .+ (outer .- inner) .* (k / rings))
    return [piece for k in 1:rings for piece in _ring(box(k - 1), box(k), cuts, string(k))]
end

"""The `pieces` with `prefix` before each name."""
_prefixed(prefix, pieces) = [(prefix * name, footprint) for (name, footprint) in pieces]

# A coordinate in mm is rounded to the nanometre, so that the same edge computed two ways
# prints the same and a sum like 5.933 + 1.033 prints as 6.966, not 6.965999999999999.
"""A length in mm, rounded to the nanometre."""
_rounded(x) = round(x; digits=6)

"""A number as YAML or CSV text: an integral value without its `.0`."""
_text(x::Real) = isinteger(x) ? string(Int(x)) : string(x)

"""A physical constant as text, to six significant digits."""
_constant(x::Real) = _text(round(x; sigdigits=6))

"""
    _frequency(x) -> String

Return a frequency in Hz as YAML text in exponent form, to six significant digits, the
exponent of two digits at least: `1e+09`, `2.66e+09`.
"""
function _frequency(x::Real)
    exponent = floor(Int, log10(x))
    mantissa = _text(round(x / 10.0^exponent; sigdigits=6))
    return "$(mantissa)e+$(lpad(exponent, 2, '0'))"
end

"""A footprint or an extent as a YAML flow list."""
_list(box) = "[" * join(_text.(box), ", ") * "]"

"""
    write_chip(path, layers, names, options; materials, about, segments, voltage, frequency)

Write the chip document: the vocabulary, the materials from `options`, HotSpot's stack, the
domains at their nominal `voltage` and `frequency`, the power models, and a tree with one
*Leaf* per piece of each *Layer*, the die's running the *Activity* named as its unit, at
the path `segments` gives it. `about` is the header's lines.
"""
function write_chip(
    path, layers, names, options; materials, about, segments, voltage, frequency
)
    unit_model = lowercase(layers[end].socket) * "_unit"
    material = map(role -> role.name, materials)
    thickness = map(
        option -> _constant(1000 * parse(Float64, options[option])),
        (chip="t_chip", interface="t_interface", spreader="t_spreader", sink="t_sink"),
    )
    convection = _text(CONVECTION_THICKNESS)
    tree = join(
        _tree_entry(layer, unit_model, segments) for layer in reverse(layers[2:end])
    )
    text = """
        $(_comment(about))vocabulary:
          voltage_domains: [VDD]
          clock_domains: [CLK]
          power_models: [$(unit_model), passive]
          activities: [$(join(names, ", "))]
        materials:
        $(_materials(options, materials))stack:
          - {layer: DIE, material: $(material.chip), thickness: $(thickness.chip), datum: true}
          - layer: SPREADER
            material: $(material.spreader)
            thickness: $(thickness.spreader)
            on: DIE
            interface: [{face: bottom, material: $(material.interface), thickness: $(thickness.interface)}]
          - {layer: SINK, material: $(material.sink), thickness: $(thickness.sink), on: SPREADER}
          - layer: AMBIENT
            material: air
            thickness: $(_text(AMBIENT_THICKNESS))
            on: SINK
            interface: [{face: bottom, material: convection, thickness: $(convection)}]
        voltage_domains:
          VDD: {nominal: $(_text(voltage)), matching: "**"}
        clock_domains:
          CLK: {nominal: $(_frequency(frequency)), matching: "**"}
        power_models:
          $(unit_model): {file: power_models/$(unit_model).yaml}
          passive: {file: power_models/passive.yaml}
        tree:
        $(tree)"""
    write(path, text)
    return nothing
end

"""
    _tree_entry(layer, unit_model, segments) -> String

Return the chip tree's entry for `layer`: its *Socket*, with one *Block* per piece. The
die's *Blocks* run `unit_model` and the *Activity* named as their unit, each at the path
`segments` gives it, units of two segments grouped in *Components* in the order they first
appear; the others draw no power.
"""
function _tree_entry(layer, unit_model, segments)
    die = layer.name == "DIE"
    block(name, indent) = "$(indent)- {block: $(name)$(die ? ", activity: $(name)" : "")}\n"
    paths = [die ? segments(name) : (name,) for (name, _) in layer.pieces]
    groups = unique(first(path) for path in paths)
    entries = map(groups) do group
        members = [
            (path, name) for
            (path, (name, _)) in zip(paths, layer.pieces) if first(path) == group
        ]
        length(members) == 1 &&
            length(first(first(members))) == 1 &&
            return block(last(first(members)), "      ")
        blocks = join(
            "          - {block: $(last(path)), activity: $(name)}\n" for
            (path, name) in members
        )
        return "      - component: $(group)\n        contains:\n$(blocks)"
    end
    return """
          - socket: $(layer.socket)
            power_model: $(die ? unit_model : "passive")
            contains:
        $(join(entries))"""
end

"""Each of `lines` as a YAML comment line."""
_comment(lines) = join("# $(line)\n" for line in lines)

"""
The ambient *Layer*'s thickness in mm; held at a fixed temperature, its value is immaterial.
"""
const AMBIENT_THICKNESS = 1.0

"""
The thickness in mm of the *Interface* that carries HotSpot's convection resistance; its
material's conductivity is chosen so that the *Interface* has that resistance.
"""
const CONVECTION_THICKNESS = 1.0

"""
    _materials(options, materials) -> String

Return the chip document's materials: one per distinct name in `materials`, from the
conductivity `k_<role>` and the volumetric heat capacity `p_<role>` in `options`; then the
convection, whose conductivity gives an *Interface* of `CONVECTION_THICKNESS` over the sink
the resistance `r_convec`, and the air of the ambient.

Throws `ArgumentError` when two roles share a name with different properties.
"""
function _materials(options, materials)
    written = Dict{String,Tuple{String,String}}()
    lines = String[]
    for role in (:chip, :interface, :spreader, :sink)
        (; name, density) = materials[role]
        k, p = options["k_$(role)"], options["p_$(role)"]
        if haskey(written, name)
            written[name] == (k, p) || throw(
                ArgumentError(
                    "material $(name) is given to roles with different properties in the " *
                    "configuration: $(written[name]) and $(role)'s (k, p) = $((k, p))",
                ),
            )
            continue
        end
        written[name] = (k, p)
        conductivity = _constant(parse(Float64, k))
        specific_heat = _constant(parse(Float64, p) / density)
        push!(
            lines,
            "  $(name): {conductivity: $(conductivity), density: $(_text(density)), " *
            "specific_heat: $(specific_heat)}   # k_$(role), p_$(role)\n",
        )
    end
    resistance = parse(Float64, options["r_convec"])
    area = parse(Float64, options["s_sink"])^2
    convection = _constant(CONVECTION_THICKNESS / 1000 / (resistance * area))
    return join(lines) * """
          convection: {conductivity: $(convection), density: 1, specific_heat: 1}   # r_convec over s_sink²
          air: {conductivity: 1000, density: .inf, specific_heat: .inf}
        """
end

"""
    write_floorplan(path, layers, provenance; segments, periphery)

Write the floorplan document: the adjacency distance, each *Layer*'s extent and the
footprint of each of its pieces, the die's at the path `segments` gives their unit.
`periphery` is how `layers` cut the spreader around the die and the sink around the
spreader, the `(rings, cuts)` of [`package_layers`](@ref), as the header describes them.
`provenance` is the header's last lines, saying where the file comes from and its licence.
"""
function write_floorplan(path, layers, provenance; segments, periphery)
    (; rings, cuts) = periphery
    around = if rings == 1
        [
            "has four sides and four corners, and the sink eight pieces under those",
            "(SR_) and eight more around the spreader.",
        ]
    else
        [
            "has $(rings) rings of four sides and four corners, numbered from the inside",
            "out, and the sink a piece under each (SR_) and $(rings) such rings around the",
            "spreader.",
        ]
    end
    cuts == 1 || push!(
        around,
        "Each side of a ring is cut in $(cuts) pieces along its length, numbered",
        "after _ from west to east or from south to north.",
    )
    header = """
        # Where the units sit, in mm: the die at the centre of the spreader and the
        # sink. As in HotSpot's block model, the spreader and the sink each have a
        # piece under every unit of the die (SP_, SI_); around the die, the spreader
        $(_comment(around))$(_comment(provenance))vocabulary:
          adjacency_distance: $(_text(ADJACENCY_DISTANCE))
        floorplan:
        """
    write(path, header * join(_floorplan_entry(layer, segments) for layer in layers))
    return nothing
end

# HotSpot counts two coordinates within its DELTA, 1 µm, as equal, and its floorplans leave
# gaps of that size between units it treats as touching (ev6.flp's Bpred_1 and Bpred_2).
# Left uncapped, the engine joins those units, and also every pair of units that see each
# other through such a gap, across the unit between them, by an edge 1 µm wide.
"""
The largest gap in mm across which two pieces count as adjacent: twice HotSpot's tolerance.
"""
const ADJACENCY_DISTANCE = 0.002

"""
    _floorplan_entry(layer, segments) -> String

Return the floorplan's entry for `layer`: its extent, and each piece's path and footprint,
the die's pieces at the path `segments` gives their unit.
"""
function _floorplan_entry(layer, segments)
    isempty(layer.pieces) &&
        return "  - {layer: $(layer.name), extent: $(_list(layer.extent))}\n"
    path(name) = layer.name == "DIE" ? join(segments(name), "/") : name
    pieces = join(
        "      - {path: /$(layer.socket)/$(path(name)), footprint: $(_list(footprint))}\n"
        for (name, footprint) in layer.pieces
    )
    return """
          - layer: $(layer.name)
            extent: $(_list(layer.extent))
            contains:
        $(pieces)"""
end

"""
    write_power_models(folder, socket, unit_power)

Write the two power models: the die's units, under the CMOS model with no leakage, its
comment the lines `unit_power`, and the package's pieces, which draw none.
"""
function write_power_models(folder, socket, unit_power)
    write(
        joinpath(folder, lowercase(socket) * "_unit.yaml"),
        """
        $(_comment(unit_power))dynamic: {type: cmos_dynamic}
        static: {type: no_static}
        """,
    )
    write(
        joinpath(folder, "passive.yaml"),
        """
        # The spreader's and the sink's pieces, drawing no power.
        dynamic: {type: no_dynamic}
        static: {type: no_static}
        """,
    )
    return nothing
end

"""
    write_trace_workload(folder, workload, trace, names, interval)

Write the workload `workload` replaying `trace` (from [`read_ptrace`](@ref)): one *Sequence*
per unit in `names`, each a CSV in `data/` of the unit's power every `interval` s, as the
CMOS model's `pact`. Throws `ArgumentError` when a unit has no column in `trace`.
"""
function write_trace_workload(folder, workload, trace, names, interval)
    data = join("  $(name): data/$(name).csv\n" for name in names)
    write(
        joinpath(folder, "$(workload).yaml"),
        """
        # HotSpot's power trace: each unit's power in W, a row every
        # $(_text(interval)) s, as the CMOS model's pact. One Sequence per unit.
        type: trace
        data:
        $(data)""",
    )
    for name in names
        row = findfirst(==(name), trace.names)
        isnothing(row) && throw(ArgumentError("unit $(name) has no column in the trace"))
        rows = join(
            "$(_text(interval)),0,$(_constant(power))\n" for
            power in view(trace.power, row, :)
        )
        write(joinpath(folder, "data", "$(name).csv"), "seconds,ceq,pact\n" * rows)
    end
    return nothing
end

"""
    write_scenario(path, workload, names, ambient; duration, dt)

Write a scenario that replays `workload` on every unit in `names` from `ambient`, in K, for
`duration` s in *Steps* of `dt` s, each unit's *Sequence* restarting when it ends.
"""
function write_scenario(path, workload, names, ambient; duration, dt)
    activities = join(
        "      $(name): {sequence: $(name), idle: {ceq: 0}, at_end: restart}\n" for
        name in names
    )
    write(
        path,
        """
        # Every unit replays its column of the trace, $(_text(duration)) s long.
        until: limit
        run:
          dt: $(dt)
          duration: $(duration)
          initial_temperature: $(ambient)
        workloads:
          - workload: ../workloads/$(workload).yaml
            activities:
        $(activities)""",
    )
    return nothing
end

end
