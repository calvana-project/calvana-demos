# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# HotSpot's files converted to CalvanaEngine's: a floorplan (.flp), a power trace (.ptrace)
# and a configuration (.config) become a chip, a floorplan, power models, a workload and a
# scenario, written as YAML and CSV. The package follows HotSpot's block model: the spreader
# and the sink each have a piece under every unit of the die, and around the die and around
# the spreader four sides and four corners, rectangles where HotSpot draws trapezoids.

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
    convert_example(folder; flp, ptrace, config, socket, materials, workload, duration, dt,
                    about)

Write into `folder` a chip converted from HotSpot's files `flp`, `ptrace` and `config`:
`chip.yaml`, `floorplan.yaml`, `power_models/`, `workloads/` and `scenarios/`, replacing
what is there.

# Arguments
- `socket`: the name of the die's *Socket*, which holds one *Block* per unit of `flp`.
- `materials`: for each of HotSpot's roles `chip`, `interface`, `spreader` and `sink`, a
  `(name, density)`, the density in kg/m³. The conductivity and the volumetric heat
  capacity come from `config`, so the specific heat is the capacity over `density`. Roles
  with the same `name` share one material.
- `workload`: the name of the workload and of the scenario that replays it.
- `duration`, `dt`: the scenario's length and *Step*, in s.
- `about`: lines describing the chip, written at the top of `chip.yaml`.

Throws `ArgumentError` when two roles share a material name with different properties in
`config`, or when a unit of `flp` has no column in `ptrace`.
"""
function convert_example(
    folder; flp, ptrace, config, socket, materials, workload, duration, dt, about
)
    units = read_flp(flp)
    trace = read_ptrace(ptrace)
    options = read_config(config)
    layers = package_layers(units, options; socket)
    names = [unit.name for unit in units]
    mkpath.(joinpath.(folder, ["power_models", "scenarios", "workloads/data"]))
    write_chip(joinpath(folder, "chip.yaml"), layers, names, options; materials, about)
    write_floorplan(joinpath(folder, "floorplan.yaml"), layers)
    write_power_models(joinpath(folder, "power_models"), socket)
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
    package_layers(units, options; socket) -> Vector{NamedTuple}

Return the *Layers* of HotSpot's block model, from the top: the ambient, the sink, the
spreader and the die. Each has its `name`, its `socket`, its `extent` and its `pieces`, each
piece a `(name, footprint)`; extents and footprints are `(west, south, east, north)` in mm,
the die at the centre of the spreader and the sink.
"""
function package_layers(units, options; socket)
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
    around_die = _ring(die, spreader)
    return [
        (name="AMBIENT", socket="", extent=sink, pieces=Tuple{String,NTuple{4,Float64}}[]),
        (
            name="SINK",
            socket="SINK",
            extent=sink,
            pieces=[
                _prefixed("SI_", under_die)
                _prefixed("SR_", around_die)
                _prefixed("SI_", _ring(spreader, sink))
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
    _ring(inner, outer) -> Vector{Tuple{String,NTuple{4,Float64}}}

Return the eight rectangles that fill `outer` around `inner`, named by their side: `N`, `S`,
`E`, `W`, then the corners `NE`, `NW`, `SE`, `SW`.
"""
function _ring(inner, outer)
    (w, s, e, n), (W, S, E, N) = inner, outer
    return [
        ("N", (w, n, e, N)),
        ("S", (w, S, e, s)),
        ("E", (e, s, E, n)),
        ("W", (W, s, w, n)),
        ("NE", (e, n, E, N)),
        ("NW", (W, n, w, N)),
        ("SE", (e, S, E, s)),
        ("SW", (W, S, w, s)),
    ]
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

"""A footprint or an extent as a YAML flow list."""
_list(box) = "[" * join(_text.(box), ", ") * "]"

"""
    write_chip(path, layers, names, options; materials, about)

Write the chip document: the vocabulary, the materials from `options`, HotSpot's stack, the
domains, the power models, and a tree with one *Block* per piece of each *Layer*, the die's
running the *Activity* of the same name.
"""
function write_chip(path, layers, names, options; materials, about)
    unit_model = lowercase(layers[end].socket) * "_unit"
    material = map(role -> role.name, materials)
    thickness = map(
        option -> _constant(1000 * parse(Float64, options[option])),
        (chip="t_chip", interface="t_interface", spreader="t_spreader", sink="t_sink"),
    )
    convection = _text(CONVECTION_THICKNESS)
    header = [
        about
        "Converted from HotSpot's files by demos/hotspot/convert.jl. Lengths in mm."
        "HotSpot's licence, in demos/hotspot/LICENSE, covers this file."
    ]
    tree = join(_tree_entry(layer, unit_model) for layer in reverse(layers[2:end]))
    text = """
        $(_comment(header))vocabulary:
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
          VDD: {nominal: 1, matching: "**"}
        clock_domains:
          CLK: {nominal: 1e+09, matching: "**"}
        power_models:
          $(unit_model): {file: power_models/$(unit_model).yaml}
          passive: {file: power_models/passive.yaml}
        tree:
        $(tree)"""
    write(path, text)
    return nothing
end

"""
    _tree_entry(layer, unit_model) -> String

Return the chip tree's entry for `layer`: its *Socket*, with one *Block* per piece. The
die's *Blocks* run `unit_model` and an *Activity* each, named as the *Block*; the others draw
no power.
"""
function _tree_entry(layer, unit_model)
    die = layer.name == "DIE"
    blocks = join(
        "      - {block: $(name)$(die ? ", activity: $(name)" : "")}\n" for
        (name, _) in layer.pieces
    )
    return """
          - socket: $(layer.socket)
            power_model: $(die ? unit_model : "passive")
            contains:
        $(blocks)"""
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
    write_floorplan(path, layers)

Write the floorplan document: the adjacency distance, each *Layer*'s extent and the footprint
of each of its pieces.
"""
function write_floorplan(path, layers)
    header = """
        # Where the units sit, in mm: the die at the centre of the spreader and the
        # sink. As in HotSpot's block model, the spreader and the sink each have a
        # piece under every unit of the die (SP_, SI_); around the die, the spreader
        # has four sides and four corners, and the sink eight pieces under those
        # (SR_) and eight more around the spreader. Converted from HotSpot's files by
        # demos/hotspot/convert.jl; HotSpot's licence, in demos/hotspot/LICENSE,
        # covers this file.
        vocabulary:
          adjacency_distance: $(_text(ADJACENCY_DISTANCE))
        floorplan:
        """
    write(path, header * join(_floorplan_entry(layer) for layer in layers))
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
    _floorplan_entry(layer) -> String

Return the floorplan's entry for `layer`: its extent, and each piece's path and footprint.
"""
function _floorplan_entry(layer)
    isempty(layer.pieces) &&
        return "  - {layer: $(layer.name), extent: $(_list(layer.extent))}\n"
    pieces = join(
        "      - {path: /$(layer.socket)/$(name), footprint: $(_list(footprint))}\n" for
        (name, footprint) in layer.pieces
    )
    return """
          - layer: $(layer.name)
            extent: $(_list(layer.extent))
            contains:
        $(pieces)"""
end

"""
    write_power_models(folder, socket)

Write the two power models: the die's units, whose power the trace gives whole, and the
package's pieces, which draw none.
"""
function write_power_models(folder, socket)
    write(
        joinpath(folder, lowercase(socket) * "_unit.yaml"),
        """
        # A unit's power is given whole by the trace, as the CMOS model's P_act, the
        # power drawn whatever the voltage and the frequency; no switching capacitance
        # and no leakage.
        dynamic: {type: cmos_dynamic}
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
