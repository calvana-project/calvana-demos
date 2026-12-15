# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# HotSniper's sixteen Gainestown cores, four synthetic PARSEC-shaped programs at once, each
# on a quadrant of the chip. Part of the module Gainestown, in
# demos/gainestown/Gainestown.jl; HotSniper's files are in original/.

"""
    gainestown16(; show=true, power=:density, dt=STEP)

Run HotSniper's sixteen-core chip on the synthetic PARSEC-shaped workload and return the
run: blackscholes, swaptions, canneal and streamcluster at once, four threads each on the
four cores of a quadrant, each starting again when it ends, from the ambient as HotSniper
starts, for 2 s. With `show`, open the chip in 3D and the run's figures.

`power` is the level of the power (see [`mean_core_power`](@ref)), `:density` or
`:measured`, and `dt` the *Step* in s, `STEP` (0.1 ms) or for example `1.0e-3`, HotSniper's
interval; the power changes every millisecond whatever `dt`. At `:density` and `STEP` the
run reads the files shipped in this folder; otherwise they are written first into a
temporary folder.
"""
function gainestown16(; show=true, power=:density, dt=STEP)
    folder = demo_folder(@__DIR__, write_gainestown16; power, dt)
    run = load_run(run_files(folder, "parsec_quadrants")...)
    simulate!(run)
    show_figure(open_viewer(run, (:DIE,)); show)
    show_figure(chip_figures(run, "Sixteen cores"); show)
    return run
end

"""
The programs of the sixteen-core chip, by quadrant, each with its four cores, numbered as
HotSniper's floorplan numbers them: four a row, from the bottom left.
"""
const QUADRANTS = (
    blackscholes=(0, 1, 4, 5),
    swaptions=(2, 3, 6, 7),
    canneal=(8, 9, 12, 13),
    streamcluster=(10, 11, 14, 15),
)

"""Return each core's steps on the sixteen-core chip: each quadrant's program, once."""
function quadrant_steps()
    steps = Dict{String,Vector{Tuple{String,Float64}}}()
    for (name, cores) in pairs(QUADRANTS), (place, run) in program_steps(name, 4, 1)
        steps["C_$(cores[place])"] = run
    end
    return steps
end

"""
    write_gainestown16(folder=@__DIR__; power=:density, dt=STEP)

Write the sixteen-core chip and its workload into `folder`, replacing the files there,
converted from HotSniper's files in this demo's `original/`, at the level `power` of
[`mean_core_power`](@ref), its scenario in *Steps* of `dt` s.
"""
function write_gainestown16(folder=@__DIR__; power=:density, dt=STEP)
    original = joinpath(@__DIR__, "original")
    convert_gainestown(
        folder,
        joinpath(original, "gainestown_16_core.flp"),
        joinpath(original, "gainestown_16_core.hotspot_config"),
        quadrant_steps();
        name="parsec_quadrants",
        duration=2.0,
        power,
        dt,
        about=[
            "HotSniper's sixteen-core chip: four rows of four cores of its Gainestown",
            "(Xeon X5550-like) core, each 4.31 mm × 2.08 mm of 21 units, on a 17.24 mm ×",
            "8.32 mm die under an interface, a copper spreader and a copper heatsink,",
            "cooled to an ambient of 318.15 K. Each unit is a Block running an Activity",
            "of its own, fed by a SYNTHETIC PARSEC-shaped workload.",
        ],
    )
    return nothing
end
