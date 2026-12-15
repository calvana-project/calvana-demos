# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# HotSniper's many-core floorplans and configurations converted to CalvanaEngine's
# documents, with the synthetic PARSEC-shaped workload of parsec.jl written as each unit's
# switched capacitance. Part of the module Gainestown, in demos/gainestown/Gainestown.jl.

"""
    unit_segments(name) -> Tuple

Return a unit's path below the die's *Socket* from its name in HotSniper's floorplans: a
core's unit `C_<k>_<unit>` is the *Block* `<unit>` of the *Component* `C_<k>`; any other
unit, such as the shared `L3`, is a *Block* of its own.
"""
function unit_segments(name)
    m = match(r"^(C_\d+)_(.+)$", name)
    return isnothing(m) ? (name,) : (String(m[1]), String(m[2]))
end

# HotSniper's core (floorplanlib/gainestown_core.flp) overlaps two pairs of its units by
# 10 µm, FPIW with ROB and SQ with DC, and leaves a 10 µm gap beside each, between IRF and
# FPRF and between LQ and SQ. HotSpot accepts the overlaps and counts the overlapped area
# twice; the engine refuses two footprints on one layer that overlap. Moving the units
# between each overlap and its gap by 10 µm closes both, every unit keeping its size.
"""
The moves that close the overlaps of HotSniper's core, in m: each unit of every core moved
up (positive) or down by the amount given.
"""
const CORE_MOVES = Dict("ROB" => 1.0e-5, "IRF" => 1.0e-5, "SQ" => -1.0e-5)

"""
    close_overlaps(units) -> Vector{NamedTuple}

Return HotSniper's `units` (from `read_flp`) with each core's units moved by `CORE_MOVES`,
so that no two overlap; positions are rounded to the nanometre. Throws `ArgumentError` when
two units still overlap afterwards.
"""
function close_overlaps(units)
    moved = map(units) do unit
        segments = unit_segments(unit.name)
        shift = length(segments) == 2 ? get(CORE_MOVES, last(segments), 0.0) : 0.0
        return merge(unit, (bottom=round(unit.bottom + shift; digits=9),))
    end
    for (i, a) in enumerate(moved), b in moved[(i + 1):end]
        overlap_x = min(a.left + a.width, b.left + b.width) - max(a.left, b.left)
        overlap_y = min(a.bottom + a.height, b.bottom + b.height) - max(a.bottom, b.bottom)
        min(overlap_x, overlap_y) > 1e-9 &&
            throw(ArgumentError("units $(a.name) and $(b.name) overlap after the moves"))
    end
    return moved
end

# The level of the power comes from one measured chip: a Core i7 920 (Nehalem, 45 nm, four
# cores at 2.67 GHz, the X5550's core) drew 60.4 W on average over PARSEC, measured at its
# package (H. Esmaeilzadeh et al., ASPLOS 2011, Table 4, "NS"), on a die of 263 mm² (the
# same paper, Table 3). The package's power covers the whole die, cores, L3 and uncore, and
# no share of it is measured for the cores alone, so the density is the power over the
# whole die. HotSniper's core is about the size of a 22 nm core, 8.95 mm²: a quarter of the
# 45 nm chip's power on it gives the core about seven times that chip's density, which the
# level :density avoids and the level :measured keeps.
"""The Core i7 920's mean power over PARSEC, in W, measured at its package."""
const NEHALEM_POWER = 60.4
"""The Core i7 920's die area, in m²."""
const NEHALEM_DIE_AREA = 263.0e-6
"""The Core i7 920's cores."""
const NEHALEM_CORES = 4

"""
The levels of the power [`mean_core_power`](@ref) accepts, the default first: the shipped
demos' files are written at it.
"""
const POWER_LEVELS = (:density, :measured)

"""
    mean_core_power(power, core_area) -> Float64

Return the mean power, in W, of a core running a thread over the programs' parallel phases,
at the level `power`:

- `:density`: the Core i7 920's measured power density, its power over its whole die, on
  the core's drawn `core_area`, in m²;
- `:measured`: a quarter of the Core i7 920's measured power, whatever the core's area.

Throws `ArgumentError` for any other `power`.
"""
function mean_core_power(power, core_area)
    power === :density && return NEHALEM_POWER / NEHALEM_DIE_AREA * core_area
    power === :measured && return NEHALEM_POWER / NEHALEM_CORES
    return throw(ArgumentError("power is $(repr(power)), expected one of $(POWER_LEVELS)"))
end

"""The description of each level of the power, written in the scenario's header."""
const POWER_LEVEL_NOTES = (
    density=[
        "Level :density: a core running a thread draws on average the measured power",
        "density of a 45 nm Core i7 920 over PARSEC, 60.4 W on its 263 mm² die.",
    ],
    measured=[
        "Level :measured: a core running a thread draws on average a quarter of a 45 nm",
        "Core i7 920's measured power over PARSEC, 15.1 W, whatever its area.",
    ],
)

# The units' full power is in proportion to their area: one density for the core's logic
# and first-level arrays, and for the L2 and the L3 that density times the ratio of the
# L2's to the first-level caches' highest density in HotSpot's EV6 gcc trace (7.37 W on
# 156.8 mm², against 8.27 and 14.3 W on 8.06 mm² each).
"""The full power density of the L2 and the L3 over that of the rest of the core."""
const CACHE_DENSITY_RATIO = (7.37 / 156.8) / ((8.27 + 14.3) / 2 / 8.06)

"""
    full_power_density(core, frequency, mean_power) -> Float64

Return the power density, in W/m², of a unit of a core's logic at full activity, such that
a core with the units `core` (each a `(unit, area)`, area in m²) at `frequency`, in Hz,
draws `mean_power`, in W, on average over the parallel phases of `PROGRAMS`, each phase
weighted by its share and each program alike.
"""
function full_power_density(core, frequency, mean_power)
    weighted = map(collect(keys(PROGRAMS))) do name
        program = PROGRAMS[name]
        return sum(program.phases) do phase
            ipc_ = ipc(program, phase, frequency)
            return phase.share * sum(core) do (unit, area)
                return _density_share(unit) * area * activity(program, unit, ipc_)
            end
        end
    end
    return mean_power / (sum(weighted) / length(weighted))
end

"""The full power density of `unit` as a share of the core logic's."""
_density_share(unit) = unit in ("L2", "L3") ? CACHE_DENSITY_RATIO : 1.0

"""
    write_parsec_workload(folder, units, steps; name, voltage, frequency, duration, dt,
                          ambient, power=:density)

Write the synthetic workload `name` into `folder`: `workloads/<name>.yaml`, each core's
steps in `workloads/data/`, the L3's, where the chip has one, in `workloads/<name>_l3.yaml`,
a value table per unit of a core (and the L3, where there is one) in `workloads/values/`,
and the scenario `scenarios/<name>.yaml`. `units` are the chip's (from `read_flp`), `steps`
each core's `(label, seconds)` steps by its name (`C_0` …), as [`program_steps`](@ref) gives
them, restarting when they end. Each *Label*'s value is the unit's switched capacitance at
`voltage` (V) and `frequency` (Hz), so that it draws its power there, at the level `power`
of [`mean_core_power`](@ref); a core with no thread draws `IDLE_CORE_POWER` at either
level. The scenario runs `duration` s in *Steps* of `dt` s from `ambient`, in K.

Throws `ArgumentError` when the chip has an L3 and the cores' steps differ in length, since
the L3's steps follow all the cores' at once, and as [`mean_core_power`](@ref) does for an
unknown `power`.
"""
function write_parsec_workload(
    folder, units, steps; name, voltage, frequency, duration, dt, ambient, power=:density
)
    cores = sort!(collect(keys(steps)); by=core -> parse(Int, core[3:end]))
    core = [
        (last(unit_segments(u.name)), u.width * u.height) for
        u in units if startswith(u.name, "C_0_")
    ]
    core_area = sum(last, core)
    density = full_power_density(core, frequency, mean_core_power(power, core_area))
    mkpath.(joinpath.(folder, ["workloads/data", "workloads/values", "scenarios"]))
    switching = voltage^2 * frequency
    labels = sort!(unique(label for core in cores for (label, _) in steps[core]))
    for (unit, area) in core
        values = map(labels) do label
            watts = if label == "idle"
                IDLE_CORE_POWER * area / core_area
            else
                share = label_activity(label, unit, frequency)
                _density_share(unit) * density * area * share
            end
            return label => watts / switching
        end
        _write_values(joinpath(folder, "workloads", "values", "$(unit).yaml"), values)
    end
    for core in cores
        _write_steps(joinpath(folder, "workloads", "data", "$(core).csv"), steps[core])
    end
    l3 = findfirst(u -> u.name == "L3", units)
    header = """
        # SYNTHETIC activity shaped like PARSEC programs, not a run of PARSEC, written by
        # demos/gainestown/convert.jl from the characterisations cited in
        # demos/gainestown/parsec.jl. """
    write(
        joinpath(folder, "workloads", "$(name).yaml"),
        """
        $(header)Each core's steps, a Label and its length in s;
        # each unit's value table, in values/, gives each Label's switched capacitance.
        type: trace
        data:
        $(join("  $(core): data/$(core).csv\n" for core in cores))""",
    )
    if !isnothing(l3)
        l3_steps, l3_values = _l3_steps(steps, cores, units[l3], density, frequency)
        _write_steps(joinpath(folder, "workloads", "data", "L3.csv"), l3_steps)
        _write_values(
            joinpath(folder, "workloads", "values", "L3.yaml"),
            [label => watts / switching for (label, watts) in l3_values],
        )
        write(
            joinpath(folder, "workloads", "$(name)_l3.yaml"),
            """
            $(header)The shared L3's steps, which
            # follow the cores': a Label for each level of its power, valued in
            # values/L3.yaml.
            type: trace
            data: data/L3.csv
            """,
        )
    end
    _write_scenario(
        joinpath(folder, "scenarios", "$(name).yaml"),
        name,
        units;
        duration,
        dt,
        ambient,
        level=POWER_LEVEL_NOTES[power],
    )
    return nothing
end

"""
    _l3_steps(steps, cores, l3, density, frequency) -> Tuple

Return the shared L3's steps, a `(label, seconds)` each, and its *Labels*' power in W: a
step wherever any core's *Label* changes, its usage the last-level misses of every core
running a thread, per cycle. Throws `ArgumentError` when the cores' steps differ in length.
"""
function _l3_steps(steps, cores, l3, density, frequency)
    lengths = [sum(last, steps[core]) for core in cores]
    all(≈(first(lengths)), lengths) || throw(
        ArgumentError(
            "the cores' steps differ in length, $(lengths) s, so the L3's cannot"
        ),
    )
    edges(core) = cumsum(last.(steps[core]))
    times = sort!(unique(round.(reduce(vcat, edges.(cores)); digits=6)))
    function label_at(core, t)
        k = findfirst(>(t + 1e-9), edges(core))
        return first(steps[core][k])
    end
    area = l3.width * l3.height
    power = Dict("idle" => CACHE_DENSITY_RATIO * density * area * CLOCK_FLOOR)
    out = Tuple{String,Float64}[]
    previous = 0.0
    for t in times
        running = filter(!=("idle"), [label_at(core, previous) for core in cores])
        used = sum(running; init=0.0) do label
            program = PROGRAMS[first(_program_phase(label))]
            phase = program.phases[last(_program_phase(label))]
            return ipc(program, phase, frequency) * program.mpki / 1000
        end
        watts =
            CACHE_DENSITY_RATIO *
            density *
            area *
            (CLOCK_FLOOR + (1 - CLOCK_FLOOR) * min(used, 1.0))
        label = "L3_" * string(round(Int, 1e6 * watts))
        power[label] = watts
        push!(out, (label, round(t - previous; digits=6)))
        previous = t
    end
    return out, collect(power)
end

"""Write `steps`, each a `(label, seconds)`, as a trace CSV of `seconds,label` rows."""
function _write_steps(path, steps)
    write(
        path, "seconds,label\n" * join("$(_number(s)),$(label)\n" for (label, s) in steps)
    )
    return nothing
end

"""Write `values`, each a `label => ceq` in F, as a value table."""
function _write_values(path, values)
    rows = join("  $(label): {ceq: $(_number(ceq))}\n" for (label, ceq) in sort(values))
    write(path, "values:\n" * rows)
    return nothing
end

"""A number as text, to six significant digits."""
_number(x) = string(round(x; sigdigits=6))

"""
    _write_scenario(path, name, units; duration, dt, ambient, level)

Write the scenario of the synthetic workload `name`: one item per unit of a core, and one
for the L3 where `units` has one, reading `<name>_l3`; each item has that unit's value
table, every core's unit reads its core's steps, and every unit restarts them when they
end. `level` is the header's lines saying which level of the power the tables hold.
"""
function _write_scenario(path, name, units; duration, dt, ambient, level)
    groups = Dict{String,Vector{Tuple{String,String}}}()
    for unit in units
        segments = unit_segments(unit.name)
        class, sequence = length(segments) == 2 ? (segments[2], segments[1]) : ("L3", "")
        push!(get!(groups, class, Tuple{String,String}[]), (unit.name, sequence))
    end
    items = map(sort!(collect(keys(groups)))) do class
        sequence(s) = isempty(s) ? "" : "sequence: $(s), "
        activities = join(
            "      $(u): {$(sequence(s))idle: idle, at_end: restart}\n" for
            (u, s) in groups[class]
        )
        workload = class == "L3" ? "$(name)_l3" : name
        return """
              - workload: ../workloads/$(workload).yaml
                values: ../workloads/values/$(class).yaml
                activities:
            $(activities)"""
    end
    write(
        path,
        """
        # SYNTHETIC activity shaped like PARSEC programs, not a run of PARSEC. Each unit
        # follows its core's steps, valued by its own table. $(duration) s from the ambient.
        $(join("# $(line)\n" for line in level))until: limit
        run:
          dt: $(dt)
          duration: $(duration)
          initial_temperature: $(ambient)
        workloads:
        $(join(items))""",
    )
    return nothing
end

# The X5550's clock, as Sniper's gainestown.cfg models it, and the voltage HotSniper gives
# McPAT at that clock: 0.6 V + 0.8 V × f / 4 GHz (scripts/energystats.py, its table for
# 22 nm, the node HotSniper simulates by default).
"""The cores' clock, in Hz."""
const FREQUENCY = 2.66e9
"""The cores' supply, in V."""
const VOLTAGE = 0.6 + FREQUENCY / 4e9 * 0.8

"""The materials of HotSpot's roles, by name and density in kg/m³."""
const MATERIALS = (
    chip=(name="silicon", density=2330.0),
    interface=(name="tim", density=4000.0),
    spreader=(name="copper", density=8933.0),
    sink=(name="copper", density=8933.0),
)

"""The sentence naming the licences of the files converted from HotSniper's, in lines."""
const LICENCE = [
    "HotSniper's MIT licence, in demos/gainestown/LICENSE-HotSniper, and HotSpot's",
    "licence, in demos/gainestown/LICENSE-HotSpot, cover this file.",
]

"""The comment of the core units' power model."""
const UNIT_POWER = [
    "A unit's power is its switched capacitance, which the SYNTHETIC workload's value",
    "tables give for each step, at the cores' voltage and clock: P = V² F C_eq. No",
    "leakage.",
]

"""
    convert_gainestown(folder, flp, config, steps; name, duration, about, power=:density,
                       dt=STEP)

Write into `folder` HotSniper's chip of the floorplan `flp` and configuration `config`, its
overlaps closed by [`close_overlaps`](@ref), the spreader and the sink around the die cut
as the converter's `PERIPHERY` sets, and the synthetic workload `name` of each core's
`steps` at the level `power` (see [`write_parsec_workload`](@ref)), run for `duration` s
from the configuration's ambient in *Steps* of `dt` s. The power changes only on whole
milliseconds, HotSniper's interval, whatever `dt`. `about` is the lines describing the chip
at the top of `chip.yaml`.
"""
function convert_gainestown(
    folder, flp, config, steps; name, duration, about, power=:density, dt=STEP
)
    units = close_overlaps(read_flp(flp))
    options = read_config(config)
    convert_chip(
        folder,
        units,
        options;
        socket="CPU",
        materials=MATERIALS,
        about,
        licence=LICENCE,
        origin="HotSniper's files",
        segments=unit_segments,
        voltage=round(VOLTAGE; digits=6),
        frequency=FREQUENCY,
        unit_power=UNIT_POWER,
    )
    write_parsec_workload(
        folder,
        units,
        steps;
        name,
        voltage=round(VOLTAGE; digits=6),
        frequency=FREQUENCY,
        duration,
        dt,
        ambient=parse(Float64, options["ambient"]),
        power,
    )
    return nothing
end

# The power is held over each millisecond, HotSniper's interval, so a Step of 1 ms sees
# every change of it. A Step of 0.1 ms also records how the units rise within each
# millisecond, at ten times the record's memory. On the 64-core chip, too large for the
# engine's exact method, the engine steps by backward Euler, whose error at a change of
# power a tenth of the Step cuts about tenfold.
"""The *Step* of the shipped demos' scenarios, in s."""
const STEP = 1.0e-4

"""
    demo_folder(folder, write; power, dt) -> String

Return the folder holding a demo's files at the level `power` and the *Step* `dt`, in s:
the demo's own `folder` at the shipped ones, the first of `POWER_LEVELS` and `STEP`, whose
files ship with the demo; otherwise a new temporary folder, filled by
`write(temporary; power, dt)`, the demo's writer. Throws `ArgumentError` for a `power` that
is not a level, as [`mean_core_power`](@ref) does.
"""
function demo_folder(folder, write; power, dt)
    power === first(POWER_LEVELS) && dt == STEP && return folder
    temporary = mktempdir()
    write(temporary; power, dt)
    return temporary
end
