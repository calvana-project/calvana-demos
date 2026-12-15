# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# HotSpot's EV6 running gcc. Loaded by demos.jl at the repository's root, which defines the
# helpers used here. The chip's files in this folder derive from HotSpot's example1 and are
# under HotSpot's licence, in LICENSE; this script is under the repository's.

using CalvanaEngine.Power: dynamic_channels
using CalvanaEngine.Thermal: steady_state
using CalvanaEngine.Vocabulary: ActivityName, declared_symbols

"""
    ev6(; show=true)

Run HotSpot's EV6 on gcc and return the run: start from the steady state at the trace's mean
power, as HotSpot does, then replay the trace once, 1 s. With `show`, open the chip in 3D and
the run's figures.
"""
function ev6(; show=true)
    folder = @__DIR__
    run = load_run(run_files(folder, "gcc")...)
    chip_power, catalog = run.simulator.chip_power, run.catalog

    # The steady state at each unit's mean power over the trace, the run's start.
    units = declared_symbols(catalog, ActivityName)
    mean_power = Dict(
        u => _mean_trace_power(joinpath(folder, "workloads", "data", "$(u).csv")) for
        u in units
    )
    p = [mean_power[units[a]] for a in dynamic_channels(chip_power).activity]
    start = steady_state(build_thermal(catalog.chip), chip_power, p, 1.0, 318.15)
    CalvanaEngine.reset!(run; initial_temperature=start.T)

    simulate!(run)
    show_figure(open_viewer(run, (:DIE,)); show)
    show_figure(ev6_figures(run); show)
    return run
end
push!(DEMOS, ev6)

"""
EV6's run in one figure: the die's peak temperature on its own range and its mean power
density, each unit's temperature over the trace, and the units ranked by their peak.
"""
function ev6_figures(run)
    chip = run.catalog.chip
    figure = Figure(; size=(1700, 1000))
    tilemap(
        figure[1, 1],
        run,
        chip,
        :DIE;
        moment=:peak,
        relative=true,
        groups=["/EV6"],
        axis=(; title="Die, peak temperature"),
    )
    tilemap(
        figure[1, 2],
        run,
        chip,
        :DIE;
        moment=:average,
        quantity=CalvanaPlots.POWER_DENSITY,
        groups=["/EV6"],
        axis=(; title="Die, mean power density"),
    )
    timeplot(
        figure[2, 1:2], run, leaf_paths(run, "/EV6"); axis=(; title="Units over the trace")
    )
    rankplot(figure[1:2, 3], run, leaf_paths(run, "/EV6"); axis=(; title="Units by peak"))
    return figure
end

"""The mean of a trace file's power, its `pact` in W, weighted by time."""
function _mean_trace_power(path)
    total, energy = 0.0, 0.0
    for line in Iterators.drop(eachline(path), 1)
        seconds, _, pact = parse.(Float64, split(line, ","))
        total += seconds
        energy += seconds * pact
    end
    return energy / total
end
