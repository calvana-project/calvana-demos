# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# HotGauge's files converted to CalvanaEngine's: a 3D-ICE floorplan (.flp), a 3D-ICE stack
# template (.stk) and McPAT block-power snapshots (block_powers_<tick>.json) become a chip, a
# floorplan, power models, a workload and a scenario, written as YAML and CSV. 3D-ICE
# discretises every layer into a grid of cells; the package here is a block model instead:
# every layer of the stack has a piece under each unit of the die, and the die's own layers
# are those 3D-ICE's die is made of, so the vertical path is the same and the lateral one is
# cut by unit, not by cell.

"""
    read_ice_floorplan(path) -> Vector{NamedTuple}

Read a 3D-ICE floorplan: each element's `name`, `x`, `y`, `width` and `height`, in µm, in the
file's order. An element's `power values` line, which a floorplan template carries, is not
read.

Throws `ArgumentError` when the file holds an element written as a list of rectangles, or
no element at all.
"""
function read_ice_floorplan(path)
    text = _strip_comments(read(path, String))
    occursin("rectangle", text) && throw(
        ArgumentError(
            "$(path) has an element made of rectangles; only elements written with one " *
            "`position` and one `dimension` are read",
        ),
    )
    units = [
        (;
            name=String(m[1]),
            x=_number(m[2]),
            y=_number(m[3]),
            width=_number(m[4]),
            height=_number(m[5]),
        ) for m in eachmatch(ICE_ELEMENT, text)
    ]
    isempty(units) && throw(ArgumentError("$(path) holds no floorplan element"))
    return units
end

"""
    read_ice_stack(path) -> NamedTuple

Read the parts of a 3D-ICE stack description that describe the package, in SI units:

- `materials`: each material's `conductivity`, in W/(m·K), and volumetric heat `capacity`,
  in J/(m³·K), by name;
- `heat_sink`: the top heat sink's heat transfer coefficient `htc`, in W/(m²·K), and its
  `ambient` temperature, in K;
- `cell`: the grid's cell `length` and `width`, in µm;
- `layers`: the stack from the top down, each layer's `name`, `material`, `thickness` in mm,
  and `source`, whether it is the layer of a die that draws the floorplan's power. A die's
  layers are named after the die in the stack and their place in it from the top, `_1` to
  `_n`.

The dimensions of the chip, the solver and the outputs are not read: a HotGauge template
leaves them to be filled in for each run.

Throws `ArgumentError` when the heat sink is not a top heat sink given by a heat transfer
coefficient, when the stack names a material, a layer or a die the file does not define, or
when a die has no source layer or more than one.
"""
function read_ice_stack(path)
    text = _strip_comments(read(path, String))
    occursin(r"pluggable\s+heat\s+sink", text) && throw(
        ArgumentError(
            "$(path) has a pluggable heat sink; only a top heat sink given by a heat " *
            "transfer coefficient is converted",
        ),
    )
    materials = Dict(
        String(m[1]) => (; conductivity=1e6 * _number(m[2]), capacity=1e18 * _number(m[3]))
        for m in eachmatch(ICE_MATERIAL, text)
    )
    sink = match(ICE_HEAT_SINK, text)
    isnothing(sink) && throw(
        ArgumentError("$(path) has no top heat sink with a heat transfer coefficient")
    )
    cell = match(r"cell\s+length\s+(\S+)\s*,\s*width\s+(\S+)\s*;", text)
    isnothing(cell) && throw(ArgumentError("$(path) gives no cell size"))
    stack_at = findfirst(r"\bstack\s*:", text)
    isnothing(stack_at) && throw(ArgumentError("$(path) has no stack"))
    definitions, stack = text[1:(first(stack_at) - 1)], text[(last(stack_at) + 1):end]
    plain = Dict(
        String(m[1]) => (; thickness=_number(m[2]) / 1000, material=String(m[3])) for
        m in eachmatch(
            r"layer\s+(\w+)\s*:\s*height\s+(\S+)\s*;\s*material\s+(\w+)\s*;", definitions
        )
    )
    dies = Dict(
        String(m[1]) => [
            (;
                source=l[1] == "source",
                thickness=_number(l[2]) / 1000,
                material=String(l[3]),
            ) for l in eachmatch(r"(layer|source)\s+(\S+)\s+(\w+)\s*;", m[2])
        ] for m in
        eachmatch(r"die\s+(\w+)\s*:((?:\s*(?:layer|source)\s+\S+\s+\w+\s*;)+)", definitions)
    )
    layers = @NamedTuple{name::String, material::String, thickness::Float64, source::Bool}[]
    for m in eachmatch(r"\b(layer|die)\s+(\w+)\s+(\w+)\b[^;]*;", stack)
        kind, name, definition = m[1], String(m[2]), String(m[3])
        if kind == "layer"
            haskey(plain, definition) || throw(
                ArgumentError(
                    "$(path): the stack's layer $(name) is of an undefined layer " *
                    "$(definition)",
                ),
            )
            (; material, thickness) = plain[definition]
            push!(layers, (; name, material, thickness, source=false))
        else
            haskey(dies, definition) || throw(
                ArgumentError(
                    "$(path): the stack's die $(name) is of an undefined die $(definition)",
                ),
            )
            die = dies[definition]
            count(l -> l.source, die) == 1 || throw(
                ArgumentError(
                    "$(path): die $(definition) must have exactly one source layer"
                ),
            )
            for (k, l) in enumerate(die)
                push!(layers, (; name="$(name)_$(k)", l.material, l.thickness, l.source))
            end
        end
    end
    for layer in layers
        haskey(materials, layer.material) || throw(
            ArgumentError(
                "$(path): layer $(layer.name) is of an undefined material $(layer.material)",
            ),
        )
    end
    return (;
        materials,
        heat_sink=(; htc=1e12 * _number(sink[1]), ambient=_number(sink[2])),
        cell=(; length=_number(cell[1]), width=_number(cell[2])),
        layers,
    )
end

"""A 3D-ICE floorplan element: its name, its position and its dimension, in µm."""
const ICE_ELEMENT = r"""
    (\S+) \s*:\s* position \s+ (\S+) \s*,\s* (\S+) \s*;\s*
    dimension \s+ (\S+) \s*,\s* (\S+) \s*;
"""x

"""A 3D-ICE material: its name, its conductivity and its volumetric heat capacity."""
const ICE_MATERIAL = r"""
    material \s+ (\w+) \s*:\s* thermal \s+ conductivity \s+ (\S+) \s*;\s*
    volumetric \s+ heat \s+ capacity \s+ (\S+) \s*;
"""x

"""A 3D-ICE top heat sink: its heat transfer coefficient and its temperature."""
const ICE_HEAT_SINK = r"""
    top \s+ heat \s+ sink \s*:\s* heat \s+ transfer \s+ coefficient \s+ (\S+) \s*;\s*
    temperature \s+ (\S+) \s*;
"""x

"""A 3D-ICE file's text without its `//` and `/* */` comments."""
_strip_comments(text) = replace(text, r"/\*.*?\*/"s => " ", r"//[^\n]*" => "")

"""A number as 3D-ICE and McPAT write it."""
_number(text) = parse(Float64, text)

"""
    read_block_powers(path) -> Dict{String,Float64}

Read one McPAT snapshot as HotGauge writes it, `block_powers_<tick>.json`: the power in W of
each McPAT block by its hierarchical name, such as `Core0/Execution Unit/Integer ALUs`.
"""
function read_block_powers(path)
    return Dict{String,Float64}(String(k) => Float64(v) for (k, v) in JSON.parsefile(path))
end

"""
    snapshot_files(folder) -> Vector{String}

Return the paths of the McPAT snapshots in `folder`, `block_powers_<tick>.json`, in the order
of their ticks. Throws `ArgumentError` when there is none.
"""
function snapshot_files(folder)
    ticks = Pair{Int,String}[]
    for name in readdir(folder)
        m = match(r"^block_powers_(\d+)\.json$", name)
        isnothing(m) || push!(ticks, parse(Int, m[1]) => joinpath(folder, name))
    end
    isempty(ticks) && throw(ArgumentError("$(folder) holds no block_powers_<tick>.json"))
    return last.(sort!(ticks; by=first))
end

# How HotGauge gives each floorplan unit its power, as its Python package does it at commit
# eac2269 (HotGauge/HotGauge/configuration/mcpat.py and power_model.py, power/mcpat.py and
# hotgauge_models.py). The deepest level of a McPAT name inside a core names the unit, with
# the core's number after it; HotGauge's snapshots hold the residual power of a parent level
# (its own power less its children's), but a core's own entry, `CoreN`, holds the core's
# whole power, which HotGauge gives to `core_other_N` as it stands.
"""McPAT's name for the deepest level of a block inside a core, and HotGauge's unit for it."""
const MCPAT_UNITS = Dict(
    "Core" => "core_other",
    "Instruction Fetch Unit" => "IF",
    "Execution Unit" => "EX",
    "Load Store Unit" => "LS",
    "L2" => "L2",
    "L3" => "L3",
    "Renaming Unit" => "Rename",
    "Memory Management Unit" => "MMU",
    "Int Front End RAT" => "iRAT",
    "FP Front End RAT" => "fpRAT",
    "Free List" => "FreeList",
    "Data Cache" => "DCache",
    "LoadQ" => "LoadQ",
    "StoreQ" => "StoreQ",
    "Itlb" => "iTLB",
    "Dtlb" => "dTLB",
    "Complex ALUs" => "cALU",
    "Floating Point Units" => "FPUs",
    "Instruction Scheduler" => "iSched",
    "Integer ALUs" => "iALU",
    "Register Files" => "regs",
    "Results Broadcast Bus" => "RBB",
    "Branch Predictor" => "brPred",
    "Branch Target Buffer" => "BTB",
    "Instruction Buffer" => "iBuf",
    "Instruction Cache" => "iCache",
    "Instruction Decoder" => "iDec",
    "Floating Point RF" => "fpRF",
    "Integer RF" => "iRF",
    "Global Predictor" => "gPred",
    "L2_Local Predictor" => "L2Pred",
    "L1_Local Predictor" => "L1Pred",
    "Chooser" => "Chooser",
    "RAS" => "RAS",
    "Instruction Window" => "iWin",
    "FP Instruction Window" => "fpiWin",
    "ROB" => "ROB",
    "AVX512 Accelerator" => "AVXs",
    "AVX_FPU" => "AVX_FPU",
)

"""
HotGauge's units that draw no power: the AVX-512 units, for which its McPAT runs give none,
and the four sides of a floorplan with a border.
"""
const NO_POWER_UNITS = Set(["N", "E", "W", "S", "N_0", "E_0", "W_0", "S_0"])

"""
The share of the snapshot's `IMC` power, the memory's, that HotGauge gives to the memory
controller, split over the units named, by area; the rest goes to the I/O.
"""
const IMC_SHARE = (; units=Set(["IMC"]), share=0.2)

"""The share of the snapshot's `IMC` power that HotGauge gives to the I/O, by area."""
const IO_SHARE = (; units=Set(["IO_S"]), share=0.8)

"""
The power in W HotGauge gives the system agent and the north I/O at 14 nm, each scaled by
`0.9` per node from there: 10 nm is one node on, 7 nm two.
"""
const UNCORE_POWER = (;
    watts=Dict("IO_N" => 0.5, "SoC" => 0.5),
    factor=0.9,
    nodes=Dict(14 => 0, 10 => 1, 7 => 2),
)

"""
    unit_powers(block_powers, units; core_sources, mcpat_cores, node) -> Dict{String,Float64}

Return the power in W of each unit in `units` (from [`read_ice_floorplan`](@ref)) for one
snapshot `block_powers` (from [`read_block_powers`](@ref)), as HotGauge gives it:

- a block inside a core goes to the unit named after its deepest level and its core's
  number, `Core0/Execution Unit/Integer ALUs` to `iALU_0`; `CoreN` itself, the core's whole
  power, to `core_other_N`. Blocks whose unit is not in `units` are dropped;
- `core_sources` moves cores: `Dict(1 => 0)` runs McPAT's core 0 on the floorplan's core 1,
  and a McPAT core no key takes runs on its own number;
- the L3's power, `Processor/Total L3s`, is split evenly over `mcpat_cores` units `L3_k`;
- the memory's power, `IMC`, goes a fifth to the memory controller and four fifths to the
  south I/O, each split by area;
- the system agent and the north I/O draw a fixed power for the technology `node`, in nm;
- the units in [`NO_POWER_UNITS`](@ref) and the AVX-512 units, `AVXs_k`, draw none.

Throws `ArgumentError` when a unit of `units` gets no power by these rules, other than the
AVX-512 units.
"""
function unit_powers(block_powers, units; core_sources, mcpat_cores, node)
    named = Dict{String,Float64}()
    for (block, watts) in block_powers
        m = match(r"^Core(\d+)(.*)$", block)
        isnothing(m) && continue
        core = parse(Int, m[1])
        deepest = last(split("Core" * m[2], '/'))
        unit = MCPAT_UNITS[deepest]
        targets = [k for (k, source) in core_sources if source == core]
        haskey(core_sources, core) || push!(targets, core)
        for k in targets
            named["$(unit)_$(k)"] = watts
        end
    end
    l3 = block_powers["Processor/Total L3s"] / mcpat_cores
    for k in 0:(mcpat_cores - 1)
        named["L3_$(k)"] = l3
    end
    memory = block_powers["IMC"]
    area(names) = sum(u.width * u.height for u in units if u.name in names)
    imc_area, io_area = area(IMC_SHARE.units), area(IO_SHARE.units)
    scale = UNCORE_POWER.factor^UNCORE_POWER.nodes[node]
    powers = Dict{String,Float64}()
    for u in units
        powers[u.name] = if u.name in IMC_SHARE.units
            IMC_SHARE.share * memory * u.width * u.height / imc_area
        elseif u.name in IO_SHARE.units
            IO_SHARE.share * memory * u.width * u.height / io_area
        elseif u.name in NO_POWER_UNITS || startswith(u.name, "AVXs_")
            0.0
        elseif haskey(UNCORE_POWER.watts, u.name)
            UNCORE_POWER.watts[u.name] * scale
        elseif haskey(named, u.name)
            named[u.name]
        else
            throw(ArgumentError("unit $(u.name) gets no power from the snapshot"))
        end
    end
    return powers
end

"""
    chip_side(length) -> Float64

Return the side in µm of the chip 3D-ICE simulates for a floorplan `length` µm long: HotGauge
adds 1 nm and rounds up to a whole 100 µm, two cells of 50 µm.
"""
chip_side(length) = 100 * ceil((length + 1e-3) / 100)

"""
    convert_hotgauge(folder; floorplan, stack, snapshots, slot, steps, core_sources,
                     mcpat_cores, node, initial_temperature, density, about)

Write into `folder` a chip converted from HotGauge's files: `chip.yaml`, `floorplan.yaml`,
`power_models/`, `workloads/` and `scenarios/`, replacing what is there.

# Arguments
- `floorplan`: a 3D-ICE floorplan; each element is a unit of the die, a *Block* of the
  *Socket* named after the die in `stack`.
- `stack`: a 3D-ICE stack description with a heat transfer coefficient on top.
- `snapshots`: a folder of McPAT snapshots, replayed in the order of their ticks, each for
  `slot` s, as HotGauge's 3D-ICE runs replay them. The workload and the scenario that
  replays it are named after the folder.
- `steps`: the *Steps* a slot is cut into, as HotGauge cuts each into 3D-ICE time steps.
- `core_sources`, `mcpat_cores`, `node`: as [`unit_powers`](@ref) takes them.
- `initial_temperature`: the temperature of every *Tile* at the start, in K.
- `density`: the density in kg/m³ written for every material. 3D-ICE gives a volumetric
  heat capacity, which the specific heat written makes up; only the product enters the
  model.
- `about`: lines describing the chip, written at the top of `chip.yaml`.

The chip is HotGauge's 3D-ICE chip: `chip_side` of the floorplan's extent, the margin on the
east and the north a piece of every *Layer* drawing no power. Every *Layer* of `stack` is a
*Layer* of the chip with a piece under each unit and each margin; the units on the die's
source *Layer* run an *Activity* each, named after the unit, except those drawing no power in
any snapshot by [`unit_powers`](@ref)'s rules for the AVX-512 units and
[`NO_POWER_UNITS`](@ref). The heat transfer coefficient is an *Interface* under an ambient
*Layer* held at the heat sink's temperature.
"""
function convert_hotgauge(
    folder;
    floorplan,
    stack,
    snapshots,
    slot,
    steps,
    core_sources,
    mcpat_cores,
    node,
    initial_temperature,
    density,
    about,
)
    units = read_ice_floorplan(floorplan)
    package = read_ice_stack(stack)
    files = snapshot_files(snapshots)
    power = [
        unit_powers(read_block_powers(f), units; core_sources, mcpat_cores, node) for
        f in files
    ]
    passive(u) = startswith(u.name, "AVXs_") || u.name in NO_POWER_UNITS
    drawing = [u.name for u in units if !passive(u)]
    pieces = _pieces(units)
    mkpath.(joinpath.(folder, ["power_models", "scenarios", "workloads/data"]))
    die = only(l for l in package.layers if l.source)
    socket = first(rsplit(die.name, '_'; limit=2))
    write_chip(
        joinpath(folder, "chip.yaml"), package, pieces, drawing, socket; density, about
    )
    write_floorplan(joinpath(folder, "floorplan.yaml"), package, pieces, socket)
    write_power_models(joinpath(folder, "power_models"))
    workload = basename(normpath(snapshots))
    write_trace_workload(joinpath(folder, "workloads"), workload, power, drawing, slot)
    write_scenario(
        joinpath(folder, "scenarios", "$(workload).yaml"),
        workload,
        drawing;
        dt=slot / steps,
        duration=slot * length(files),
        initial_temperature,
    )
    return nothing
end

"""
    _pieces(units) -> Vector{Tuple{String,NTuple{4,Float64}}}

Return each unit's name and footprint `(west, south, east, north)` in mm, then the margins
that make the die HotGauge's 3D-ICE chip: `MARGIN_E`, `MARGIN_N` and `MARGIN_NE`.
"""
function _pieces(units)
    width = maximum(u.x + u.width for u in units)
    height = maximum(u.y + u.height for u in units)
    W, H = chip_side(width), chip_side(height)
    mm(x) = _rounded(x / 1000)
    pieces = [(u.name, mm.((u.x, u.y, u.x + u.width, u.y + u.height))) for u in units]
    push!(pieces, ("MARGIN_E", mm.((width, 0.0, W, height))))
    push!(pieces, ("MARGIN_N", mm.((0.0, height, width, H))))
    push!(pieces, ("MARGIN_NE", mm.((width, height, W, H))))
    return pieces
end

# A coordinate in mm is rounded to the picometre, so that the same edge computed two ways
# prints the same; HotGauge's floorplans give positions to the nanometre.
"""A length in mm, rounded to the picometre."""
_rounded(x) = round(x; digits=9)

"""A number as YAML or CSV text: an integral value without its `.0`."""
_text(x::Real) = isinteger(x) ? string(Int(x)) : string(x)

"""A physical constant as text, to six significant digits."""
_constant(x::Real) = _text(round(x; sigdigits=6))

"""A footprint or an extent as a YAML flow list."""
_list(box) = "[" * join(_text.(box), ", ") * "]"

"""Each of `lines` as a YAML comment line."""
_comment(lines) = join("# $(line)\n" for line in lines)

"""
The ambient *Layer*'s thickness in mm; held at a fixed temperature, its value is immaterial.
"""
const AMBIENT_THICKNESS = 1.0

"""
The thickness in mm of the *Interface* that carries the heat transfer coefficient; its
material's conductivity is chosen so that the *Interface* conducts as the coefficient does.
"""
const CONVECTION_THICKNESS = 1.0

"""The licence line every converted file carries."""
const LICENCE_LINE = "HotGauge's licence, in demos/hotgauge/LICENSE, covers this file."

"""
    write_chip(path, package, pieces, drawing, socket; density, about)

Write the chip document: the vocabulary, the materials of `package`, its stack from the
bottom up with the ambient on top, the domains, the power models, and a tree with one
*Socket* per *Layer*, each holding one *Block* per piece. The die's *Socket*, `socket`,
holds the units; those in `drawing` run the *Activity* of the same name.
"""
function write_chip(path, package, pieces, drawing, socket; density, about)
    layers = reverse(package.layers)   # from the bottom up
    stack = String[]
    for (k, layer) in enumerate(layers)
        rest = k == 1 ? "datum: true" : "on: $(layers[k - 1].name)"
        push!(
            stack,
            "  - {layer: $(layer.name), material: $(layer.material), " *
            "thickness: $(_constant(layer.thickness)), $(rest)}\n",
        )
    end
    push!(
        stack,
        """
          - layer: AMBIENT
            material: air
            thickness: $(_text(AMBIENT_THICKNESS))
            on: $(last(layers).name)
            interface:
              - {face: bottom, material: convection, thickness: $(_text(CONVECTION_THICKNESS))}
        """,
    )
    source = only(l for l in layers if l.source)
    header = [
        about
        "The die's units are on $(source.name), the source layer of HotGauge's 3D-ICE die."
        "Converted from HotGauge's files by demos/hotgauge/convert.jl. Lengths in mm."
        LICENCE_LINE
    ]
    drawn = Set(drawing)
    tree = join(
        _tree_entry(
            layer.source ? socket : layer.name, pieces, layer.source ? drawn : Set{String}()
        ) for layer in layers
    )
    text = """
        $(_comment(header))vocabulary:
          voltage_domains: [VDD]
          clock_domains: [CLK]
          power_models: [unit, passive]
          activities: [$(join(drawing, ", "))]
        materials:
        $(_materials(package, density))stack:
        $(join(stack))voltage_domains:
          VDD: {nominal: 1, matching: "**"}
        clock_domains:
          CLK: {nominal: 1e+09, matching: "**"}
        power_models:
          unit: {file: power_models/unit.yaml}
          passive: {file: power_models/passive.yaml}
        tree:
        $(tree)"""
    write(path, text)
    return nothing
end

"""
    _materials(package, density) -> String

Return the chip document's materials: each of `package`'s, at `density`, its specific heat
its volumetric heat capacity over `density`; then the convection, whose conductivity gives an
*Interface* of `CONVECTION_THICKNESS` the heat sink's heat transfer coefficient, and the air
of the ambient.
"""
function _materials(package, density)
    lines = [
        "  $(name): {conductivity: $(_constant(m.conductivity)), " *
        "density: $(_text(density)), specific_heat: $(_constant(m.capacity / density))}\n"
        for (name, m) in sort!(collect(package.materials); by=first)
    ]
    convection = _constant(package.heat_sink.htc * CONVECTION_THICKNESS / 1000)
    return join(lines) * """
          # the heat sink's heat transfer coefficient, as an Interface's conductivity
          convection: {conductivity: $(convection), density: 1, specific_heat: 1}
          air: {conductivity: 1000, density: .inf, specific_heat: .inf}
        """
end

"""
    _tree_entry(socket, pieces, drawn) -> String

Return the chip tree's entry for one *Layer*: the *Socket* `socket`, with one *Block* per
piece; a *Block* named in `drawn` runs the `unit` model and the *Activity* of its name, any
other the `passive` model.
"""
function _tree_entry(socket, pieces, drawn)
    blocks = join(
        if name in drawn
            "      - {block: $(name), power_model: unit, activity: $(name)}\n"
        else
            "      - {block: $(name), power_model: passive}\n"
        end for (name, _) in pieces
    )
    return """
          - socket: $(socket)
            contains:
        $(blocks)"""
end

# HotGauge's floorplans leave slits between units: 8 to 12 µm between real neighbours, and
# chinks of a few nm along which units far apart see each other across the units between
# them, from about 20 µm to millimetres. Left uncapped, the engine joins both kinds; the
# cap keeps the real neighbours and drops the rest (2,354 of 10,362 lateral edges on
# client7nm, moving no unit by more than 0.19 K).
"""
The largest gap in mm across which two pieces count as adjacent: above HotGauge's widest
slit between neighbours, below the shortest distance seen through one.
"""
const ADJACENCY_DISTANCE = 0.015

"""
    write_floorplan(path, package, pieces, socket)

Write the floorplan document: the adjacency distance, each *Layer*'s extent, HotGauge's
3D-ICE chip, and the footprint of each of its pieces; the ambient's extent alone.
"""
function write_floorplan(path, package, pieces, socket)
    extent = (0.0, 0.0, maximum(p[2][3] for p in pieces), maximum(p[2][4] for p in pieces))
    header = """
        # Where the units sit, in mm: every layer of HotGauge's 3D-ICE stack has a piece
        # under each unit of the die and each margin, the die's own under its socket on
        # its source layer. Converted from HotGauge's files by demos/hotgauge/convert.jl.
        # $(LICENCE_LINE)
        vocabulary:
          adjacency_distance: $(_text(ADJACENCY_DISTANCE))
        floorplan:
          - {layer: AMBIENT, extent: $(_list(extent))}
        """
    entries = map(package.layers) do layer
        owner = layer.source ? socket : layer.name
        sites = join(
            "      - {path: /$(owner)/$(name), footprint: $(_list(box))}\n" for
            (name, box) in pieces
        )
        return """
              - layer: $(layer.name)
                extent: $(_list(extent))
                contains:
            $(sites)"""
    end
    write(path, header * join(entries))
    return nothing
end

"""
    write_power_models(folder)

Write the two power models: the die's units, whose power each snapshot gives whole, and the
pieces drawing none.
"""
function write_power_models(folder)
    write(
        joinpath(folder, "unit.yaml"),
        """
        # A unit's power is given whole by HotGauge's snapshots, McPAT's dynamic and
        # leakage power summed, as the CMOS model's P_act, the power drawn whatever the
        # voltage and the frequency; no switching capacitance and no leakage of its own.
        dynamic: {type: cmos_dynamic}
        static: {type: no_static}
        """,
    )
    write(
        joinpath(folder, "passive.yaml"),
        """
        # The package's pieces, the AVX-512 units and the margins, drawing no power.
        dynamic: {type: no_dynamic}
        static: {type: no_static}
        """,
    )
    return nothing
end

"""
    write_trace_workload(folder, workload, power, drawing, slot)

Write the workload `workload`: one *Sequence* per unit in `drawing`, each a CSV in `data/` of
the unit's power in every snapshot of `power`, in order, `slot` s each, as the CMOS model's
`pact`.
"""
function write_trace_workload(folder, workload, power, drawing, slot)
    data = join("  $(name): data/$(name).csv\n" for name in drawing)
    write(
        joinpath(folder, "$(workload).yaml"),
        """
        # HotGauge's McPAT snapshots: each unit's power in W, one row a snapshot of
        # $(_text(slot)) s, as the CMOS model's pact. One Sequence per unit.
        # Converted from HotGauge's files by demos/hotgauge/convert.jl.
        # $(LICENCE_LINE)
        type: trace
        data:
        $(data)""",
    )
    for name in drawing
        rows = join("$(_text(slot)),0,$(_constant(snapshot[name]))\n" for snapshot in power)
        write(joinpath(folder, "data", "$(name).csv"), "seconds,ceq,pact\n" * rows)
    end
    return nothing
end

"""
    write_scenario(path, workload, drawing; dt, duration, initial_temperature)

Write a scenario that replays `workload` once on every unit in `drawing`, each holding its
last power at its end, from `initial_temperature`, in K, for `duration` s in *Steps* of `dt`
s, stepped by backward Euler as 3D-ICE steps.
"""
function write_scenario(path, workload, drawing; dt, duration, initial_temperature)
    activities = join(
        "      $(name): {sequence: $(name), idle: {ceq: 0}, at_end: hold}\n" for
        name in drawing
    )
    write(
        path,
        """
        # Every unit replays its column of HotGauge's snapshots once, $(_text(duration)) s.
        until: limit
        run:
          dt: $(_text(dt))
          duration: $(_text(duration))
          initial_temperature: $(_text(initial_temperature))
          discretization: backward_euler
        workloads:
          - workload: ../workloads/$(workload).yaml
            activities:
        $(activities)""",
    )
    return nothing
end
