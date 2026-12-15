# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# HotGauge's 7 nm client CPU, seven cores, running its example workload from McPAT, from
# HotGauge's examples, whose files are in original/. Part of the module HotGauge, in
# demos/hotgauge/HotGauge.jl.

"""
    client7nm(; show=true)

Run HotGauge's 7 nm client CPU on its example workload and return the run: from the heat
sink's ambient, 303.15 K, replay the ten McPAT snapshots once, 0.2 ms each, 2 ms in all, the
workload's one thread on core 1. With `show`, open the chip in 3D and the run's figures.
"""
function client7nm(; show=true)
    run = load_run(run_files(@__DIR__, "example_workload")...)
    simulate!(run)
    show_figure(open_viewer(run, (:PROCESSOR_DIE_6,)); show)
    show_figure(client7nm_figures(run); show)
    return run
end

"""
The run in one figure: the die's peak temperature on its own range and its mean power
density, the busy core's units over the run, and those units ranked by their peak.
"""
function client7nm_figures(run)
    chip = run.catalog.chip
    busy = filter(path -> endswith(path, "_1"), leaf_paths(run, "/PROCESSOR_DIE"))
    figure = Figure(; size=(1700, 1000))
    tilemap(
        figure[1, 1],
        run,
        chip,
        :PROCESSOR_DIE_6;
        moment=:peak,
        relative=true,
        groups=["/PROCESSOR_DIE"],
        axis=(; title="Die, peak temperature"),
    )
    tilemap(
        figure[1, 2],
        run,
        chip,
        :PROCESSOR_DIE_6;
        moment=:average,
        quantity=CalvanaPlots.POWER_DENSITY,
        groups=["/PROCESSOR_DIE"],
        axis=(; title="Die, mean power density"),
    )
    timeplot(figure[2, 1:2], run, busy; axis=(; title="Core 1's units over the run"))
    rankplot(figure[1:2, 3], run, busy; axis=(; title="Core 1's units by peak"))
    return figure
end

"""
    write_client7nm(folder=@__DIR__)

Write the chip, floorplan, power models, workload and scenario of HotGauge's 7 nm client CPU
into `folder`, converted from HotGauge's files in its `original/`, replacing the files there.
"""
function write_client7nm(folder=@__DIR__)
    original = joinpath(folder, "original")
    convert_hotgauge(
        folder;
        floorplan=joinpath(original, "skylake7nm_7core_3_3D-ICE.flp"),
        stack=joinpath(original, "skylake.stk"),
        snapshots=joinpath(original, "example_workload"),
        # HotGauge's example: snapshots 0.2 ms apart, ten 3D-ICE steps each, McPAT's core 0
        # on the floorplan's core 1 and back, McPAT run with eight cores at 7 nm.
        slot=2.0e-4,
        steps=10,
        core_sources=Dict(1 => 0, 0 => 1),
        mcpat_cores=8,
        node=7,
        initial_temperature=303.15,
        density=1000.0,
        about=[
            "HotGauge's 7 nm client CPU, seven cores, on a 6.2 mm × 4.6 mm die under a",
            "solder TIM, a copper spreader, thermal grease and a heat sink, cooled by a heat",
            "transfer coefficient to an ambient of 303.15 K, as its stack template",
            "skylake.stk gives them. Each powered unit is a Block running an Activity of its",
            "own, which replays the unit's power in HotGauge's McPAT snapshots.",
        ],
    )
    return nothing
end
