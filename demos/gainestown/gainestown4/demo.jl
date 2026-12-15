# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# HotSniper's default chip, four Gainestown cores and a shared L3, running five synthetic
# PARSEC-shaped programs one after another. Part of the module Gainestown, in
# demos/gainestown/Gainestown.jl; HotSniper's files are in original/.

"""
    gainestown4(; show=true, power=:density, dt=STEP)

Run HotSniper's four-core chip with its shared L3 on the synthetic PARSEC-shaped workload
and return the run: blackscholes, swaptions, canneal, streamcluster and x264, four threads
each, one after another, from the ambient as HotSniper starts, for 2 s. With `show`, open
the chip in 3D and the run's figures.

`power` is the level of the power (see [`mean_core_power`](@ref)), `:density` or
`:measured`, and `dt` the *Step* in s, `STEP` (0.1 ms) or for example `1.0e-3`, HotSniper's
interval; the power changes every millisecond whatever `dt`. At `:density` and `STEP` the
run reads the files shipped in this folder; otherwise they are written first into a
temporary folder.
"""
function gainestown4(; show=true, power=:density, dt=STEP)
    folder = demo_folder(@__DIR__, write_gainestown4; power, dt)
    run = load_run(run_files(folder, "parsec_sequence")...)
    simulate!(run)
    show_figure(open_viewer(run, (:DIE,)); show)
    show_figure(chip_figures(run, "Four cores and L3"); show)
    return run
end

"""
    sequence_steps(cores) -> Dict{String,Vector{Tuple{String,Float64}}}

Return each of `cores` cores' steps running the five programs one after another, each on
every core, the first core its master.
"""
function sequence_steps(cores)
    steps = Dict("C_$(k)" => Tuple{String,Float64}[] for k in 0:(cores - 1))
    for name in keys(PROGRAMS), (place, run) in program_steps(name, cores, 1)
        append!(steps["C_$(place - 1)"], run)
    end
    return steps
end

"""
    write_gainestown4(folder=@__DIR__; power=:density, dt=STEP)

Write the four-core chip and its workload into `folder`, replacing the files there,
converted from HotSniper's files in this demo's `original/`, at the level `power` of
[`mean_core_power`](@ref), its scenario in *Steps* of `dt` s.
"""
function write_gainestown4(folder=@__DIR__; power=:density, dt=STEP)
    original = joinpath(@__DIR__, "original")
    convert_gainestown(
        folder,
        joinpath(original, "gainestown_4_core_l3_cache.flp"),
        joinpath(original, "gainestown_4_core_l3_cache.hotspot_config"),
        sequence_steps(4);
        name="parsec_sequence",
        duration=2.0,
        power,
        dt,
        about=[
            "HotSniper's default chip: four cores of its Gainestown (Xeon X5550-like)",
            "core, each 4.31 mm × 2.08 mm of 21 units, two above and two below a shared",
            "L3, on an 8.62 mm × 6.214 mm die under an interface, a copper spreader and a",
            "copper heatsink, cooled to an ambient of 318.15 K. Each unit is a Block",
            "running an Activity of its own, fed by a SYNTHETIC PARSEC-shaped workload.",
        ],
    )
    return nothing
end
