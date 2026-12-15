# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# A synthetic workload shaped like five PARSEC programs: not a run of PARSEC, of a simulator
# or of a power model. Each program is a few phases, each phase an activity for every unit
# of a core, derived from published characterisations of the programs by the rule Sniper's
# power model uses (each instruction busies, for one cycle, every unit it uses: Heirman et
# al., PACT 2012, section 3.1). Part of the module Gainestown, in
# demos/gainestown/Gainestown.jl.

# Where each number comes from:
# - fp, load, store: the shares of floating-point operations, reads and writes among all
#   instructions, PARSEC 2.1 at simlarge (C. Bienia, "Benchmarking Modern Multiprocessors",
#   PhD thesis, Princeton, 2011, Table 2.2).
# - mpki: last-level cache misses per 1000 instructions, measured on a Nehalem-EX
#   (C.-H. Hong and C. Yoo, HotPar 2012, section 4).
# - ipc: the instructions a core completes per cycle. blackscholes: its worker threads at
#   about 4.3e9 instructions per second at 4 GHz under HotSniper (M. Rapp et al., DATE 2019,
#   Fig. 2, read off); swaptions: about 6.2e9 at 4 GHz under CoMeT (L. Siddhu et al., TACO
#   2022, Fig. 1b, read off); x264: each phase's rate on "Core A", 4 GHz assumed (Rapp et
#   al., Fig. 4c). canneal and streamcluster have none published: their IPC is a base CPI of
#   one cycle plus each miss's DRAM latency, below.
# - parallel: the share of a single thread's time spent in the parallel region, simsmall,
#   measured on a Haswell Xeon (G. Southern, PhD dissertation, UC Santa Cruz, 2016,
#   Table 3.3); ">98 %" there is taken as 0.98.
# - x264's phases: their lengths, from Rapp et al., Fig. 4a (read off: 0-30, 30-133,
#   133-205, 205-230 and 230-290 ms of a single thread at simsmall).

"""
The five programs, each a `NamedTuple`: its instruction mix (`fp`, `load`, `store`, shares
of all instructions), its last-level misses per 1000 instructions (`mpki`), the share of a
single thread's time in its parallel region (`parallel`), and its `phases` there, each a
`(share, ipc)`: the share of the parallel time and the instructions per cycle, `nothing`
where the IPC follows from `mpki`.
"""
const PROGRAMS = (
    blackscholes=(
        fp=2.32 / 4.90,
        load=1.51 / 4.90,
        store=0.79 / 4.90,
        mpki=0.1545,
        parallel=0.87,
        phases=[(share=1.0, ipc=4.3 / 4.0)],
    ),
    swaptions=(
        fp=5.66 / 16.81,
        load=5.62 / 16.81,
        store=1.54 / 16.81,
        mpki=0.0032,
        parallel=0.98,
        phases=[(share=1.0, ipc=6.2 / 4.0)],
    ),
    canneal=(
        fp=0.45 / 7.00,
        load=1.76 / 7.00,
        store=0.88 / 7.00,
        mpki=22.6062,
        parallel=0.23,
        phases=[(share=1.0, ipc=nothing)],
    ),
    streamcluster=(
        fp=16.49 / 22.15,
        load=4.26 / 22.15,
        store=0.06 / 22.15,
        mpki=16.2745,
        parallel=0.98,
        phases=[(share=1.0, ipc=nothing)],
    ),
    x264=(
        fp=7.37 / 14.42,
        load=3.88 / 14.42,
        store=1.16 / 14.42,
        mpki=1.7703,
        parallel=0.98,
        phases=[
            (share=30 / 290, ipc=3.22 / 4),
            (share=103 / 290, ipc=2.13 / 4),
            (share=72 / 290, ipc=2.54 / 4),
            (share=25 / 290, ipc=3.08 / 4),
            (share=60 / 290, ipc=2.36 / 4),
        ],
    ),
)

# The core, as Sniper models the Xeon X5550 (Heirman et al., PACT 2012, Table 1): 2.66 GHz,
# 4-wide dispatch, DRAM at 65 ns. The ports are Nehalem's: three integer, two
# floating-point (add and multiply), one load and one store.
"""The core's dispatch width: the instructions it can take in per cycle."""
const WIDTH = 4
"""The integer ALU ports of a core."""
const INTEGER_PORTS = 3
"""The floating-point ports of a core."""
const FP_PORTS = 2
"""The latency of a miss to DRAM, in s."""
const DRAM_LATENCY = 65e-9
"""The cycles per instruction of a core when no access misses the last-level cache."""
const BASE_CPI = 1.0

# A unit that runs a thread but is not used still switches its clock: Wattch's conditional
# clocking (D. Brooks et al., ISCA 2000, style "cc3") charges such a unit 10 % of its full
# power. A core with no thread draws HotSniper's inactive_power, 0.27 W (config/base.cfg).
"""
The share of its full power a unit draws while its core runs a thread and the unit is
unused.
"""
const CLOCK_FLOOR = 0.1
"""The power of a core with no thread, in W, spread over its units by area."""
const IDLE_CORE_POWER = 0.27

"""
The length of a single thread's run of each program, in s: PARSEC's simsmall input is sized
for about a second on a real machine (Bienia's thesis, Table 5.1).
"""
const SINGLE_THREAD_TIME = 1.0

# The serial time is split between the start and the end as blackscholes' under HotSniper:
# about 10 ms of input before the parallel region and 3 ms of output after it (Y. Shen et
# al., HotPotato, DATE 2023, Fig. 2a, read off).
"""The share of a program's serial time before its parallel region."""
const SERIAL_BEFORE = 10 / 13

"""
    ipc(program, phase, frequency) -> Float64

Return the instructions per cycle of a core running `phase` of `program` at `frequency`, in
Hz: the phase's own where published, otherwise `1 / (BASE_CPI + mpki / 1000 · latency)`,
the latency `DRAM_LATENCY` in cycles, each miss stalling the core.
"""
function ipc(program, phase, frequency)
    isnothing(phase.ipc) || return phase.ipc
    return 1 / (BASE_CPI + program.mpki / 1000 * DRAM_LATENCY * frequency)
end

"""
    usage(program, unit, ipc) -> Float64

Return how busy `unit` of a core is, in `0..1`, running `program` at `ipc` instructions per
cycle: the instructions that use it per cycle over the instructions it can serve per cycle,
capped at 1. The front end, rename, the reorder buffer, the result bus, the instruction
window and `Other` serve every instruction, `WIDTH` a cycle; the integer and floating-point
units, register files and windows the instructions of their kind; the load and store queues,
the data cache and the MMU the memory instructions; the L2 and the L3 the last-level misses.
"""
function usage(program, unit, ipc)
    (; fp, load, store, mpki) = program
    integer = max(0.0, 1 - fp - load - store)
    served = if unit in ("IC", "ID", "IB", "BP", "BTB", "REN", "ROB", "RBB", "IW", "Other")
        ipc / WIDTH
    elseif unit == "IRF"
        ipc * (1 - fp) / WIDTH
    elseif unit in ("FPRF", "FPIW")
        ipc * fp / WIDTH
    elseif unit == "FPU"
        ipc * fp / FP_PORTS
    elseif unit in ("IALU", "CALU")
        ipc * integer / INTEGER_PORTS
    elseif unit == "LQ"
        ipc * load
    elseif unit == "SQ"
        ipc * store
    elseif unit in ("DC", "MMU")
        ipc * (load + store) / 2
    elseif unit in ("L2", "L3")
        ipc * mpki / 1000
    else
        throw(ArgumentError("unit $(unit) is not a unit of a Gainestown core"))
    end
    return min(served, 1.0)
end

"""
    activity(program, unit, ipc) -> Float64

Return the share of `unit`'s full power it draws while its core runs `program` at `ipc`:
`CLOCK_FLOOR`, plus the rest in proportion to its [`usage`](@ref).
"""
activity(program, unit, ipc) = CLOCK_FLOOR + (1 - CLOCK_FLOOR) * usage(program, unit, ipc)

"""
    phase_labels(name) -> Vector{String}

Return the *Labels* of the parallel phases of the program `name`: the name itself for a
program of one phase, `x264_1` … for one of several.
"""
function phase_labels(name)
    n = length(PROGRAMS[name].phases)
    return n == 1 ? [string(name)] : ["$(name)_$(k)" for k in 1:n]
end

"""
    program_steps(name, threads, master) -> Dict{Int,Vector{Tuple{String,Float64}}}

Return one run of the program `name` on `threads` cores, as each core's steps, a
`(label, seconds)` each, by the core's place `1:threads` among them: the serial start and
end on core `master` alone, labelled `<name>_serial`, the others `idle` meanwhile; then the
parallel phases on every core, each lasting its share of the parallel time over `threads`.
Lengths are rounded to the millisecond, at least one each.
"""
function program_steps(name, threads, master)
    program = PROGRAMS[name]
    serial = (1 - program.parallel) * SINGLE_THREAD_TIME
    before = _ms(serial * SERIAL_BEFORE)
    after = _ms(serial - before)
    parallel = [
        (label, _ms(phase.share * program.parallel * SINGLE_THREAD_TIME / threads)) for
        (label, phase) in zip(phase_labels(name), program.phases)
    ]
    return Dict(
        core => [
            (core == master ? "$(name)_serial" : "idle", before)
            parallel
            (core == master ? "$(name)_serial" : "idle", after)
        ] for core in 1:threads
    )
end

"""A length in s rounded to whole milliseconds, one at least."""
_ms(seconds) = max(1, round(Int, 1000 * seconds)) / 1000

"""
    label_activity(label, unit, frequency) -> Float64

Return the share of its full power `unit` draws over a step labelled `label`, at
`frequency` in Hz: `<program>_serial` and `<program>` or `<program>_<k>` are the program's
serial and parallel phases, both at the phase's IPC. Throws `ArgumentError` for `idle`,
whose power is not a share, and for an unknown label.
"""
function label_activity(label, unit, frequency)
    name, phase = _program_phase(label)
    program = PROGRAMS[name]
    return activity(program, unit, ipc(program, program.phases[phase], frequency))
end

"""
    _program_phase(label) -> Tuple{Symbol,Int}

Return the program a *Label* names and the number of its phase, the first for a serial
*Label*. Throws `ArgumentError` for a *Label* that names no program.
"""
function _program_phase(label)
    m = match(r"^([a-z0-9]+?)(?:_(serial|\d+))?$", label)
    (isnothing(m) || !haskey(PROGRAMS, Symbol(m[1]))) &&
        throw(ArgumentError("label $(label) names no program of $(keys(PROGRAMS))"))
    phase = isnothing(m[2]) || m[2] == "serial" ? 1 : parse(Int, m[2])
    return Symbol(m[1]), phase
end
