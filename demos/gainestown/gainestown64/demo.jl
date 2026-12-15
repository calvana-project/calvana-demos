# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# HotSniper's 64-core chip, eight rows of eight Gainestown cores, every core running:
# sixteen synthetic PARSEC-shaped programs at once, each on a block of two by two cores,
# the five programs in turn. Part of the module Gainestown, in
# demos/gainestown/Gainestown.jl; HotSniper's files are in original/.

"""
    gainestown64(; show=true, power=:density, dt=STEP)

Run HotSniper's 64-core chip on the synthetic PARSEC-shaped workload and return the run:
sixteen programs at once, four threads each on a block of two by two cores, so that every
core runs one, the blocks taking blackscholes, swaptions, canneal, streamcluster and x264
in turn (see [`block_steps`](@ref)), each program starting again when it ends, from the
ambient as HotSniper starts, for 1 s. With `show`, open the chip in 3D and the run's
figures.

`power` is the level of the power (see [`mean_core_power`](@ref)), `:density` or
`:measured`, and `dt` the *Step* in s, `STEP` (0.1 ms) or for example `1.0e-3`, HotSniper's
interval; the power changes every millisecond whatever `dt`. At `:density` and `STEP` the
run reads the files shipped in this folder; otherwise they are written first into a
temporary folder.
"""
function gainestown64(; show=true, power=:density, dt=STEP)
    folder = demo_folder(@__DIR__, write_gainestown64; power, dt)
    run = load_run(run_files(folder, "parsec_blocks")...)
    simulate!(run)
    show_figure(open_viewer(run, (:DIE,)); show)
    show_figure(chip_figures(run, "64 cores"); show)
    return run
end

"""
    block_steps() -> Dict{String,Vector{Tuple{String,Float64}}}

Return each core's steps on the 64-core chip: sixteen blocks of two by two cores, four a
row from the bottom left, each running one program of `PROGRAMS` once, the programs in
their order and again from the first, so that blackscholes runs on four blocks and the
others on three. Cores are numbered as HotSniper's floorplan numbers them, eight a row from
the bottom left.
"""
function block_steps()
    steps = Dict{String,Vector{Tuple{String,Float64}}}()
    programs = keys(PROGRAMS)
    for block in 0:15
        row, column = divrem(block, 4)
        first_core = 2column + 16row
        cores = (first_core, first_core + 1, first_core + 8, first_core + 9)
        name = programs[mod1(block + 1, length(programs))]
        for (place, run) in program_steps(name, 4, 1)
            steps["C_$(cores[place])"] = run
        end
    end
    return steps
end

"""
    write_gainestown64(folder=@__DIR__; power=:density, dt=STEP)

Write the 64-core chip and its workload into `folder`, replacing the files there,
converted from HotSniper's files in this demo's `original/`, at the level `power` of
[`mean_core_power`](@ref), its scenario in *Steps* of `dt` s.
"""
function write_gainestown64(folder=@__DIR__; power=:density, dt=STEP)
    original = joinpath(@__DIR__, "original")
    convert_gainestown(
        folder,
        joinpath(original, "kingscross-nuca-64-core.flp"),
        joinpath(original, "kingscross-nuca-64-hotspot.config"),
        block_steps();
        name="parsec_blocks",
        duration=1.0,
        power,
        dt,
        about=[
            "HotSniper's 64-core chip: eight rows of eight cores of its Gainestown (Xeon",
            "X5550-like) core, each 4.31 mm × 2.08 mm of 21 units, on a 34.48 mm × 16.64",
            "mm die under an interface, a copper spreader and a copper heatsink, cooled",
            "to an ambient of 318.15 K. HotSniper runs it in HotSpot's grid model; here,",
            "as every chip of this source, in HotSpot's block model. Each unit is a Block",
            "running an Activity of its own, fed by a SYNTHETIC PARSEC-shaped workload.",
        ],
    )
    return nothing
end
