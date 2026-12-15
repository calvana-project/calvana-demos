# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# The figures every Gainestown demo opens. Part of the module Gainestown, in
# demos/gainestown/Gainestown.jl.

"""
    chip_figures(run, title) -> Figure

Return `run`'s figures, each title marking the workload as synthetic: the die's peak
temperature and mean power density, each core's (and the L3's) hottest *Tile* over time with
the band of its units, each core's power over time, and the units ranked by their peak.
`title` names the chip and its workload in the first map's title.
"""
function chip_figures(run, title)
    chip = run.catalog.chip
    groups = _core_paths(run)
    figure = Figure(; size=(1800, 1050))
    tilemap(
        figure[1, 1],
        run,
        chip,
        :DIE;
        moment=:peak,
        relative=true,
        groups,
        axis=(; title="$(title): die, peak temperature (synthetic workload)"),
    )
    tilemap(
        figure[1, 2],
        run,
        chip,
        :DIE;
        moment=:average,
        quantity=CalvanaPlots.POWER_DENSITY,
        groups,
        axis=(; title="Die, mean power density (synthetic workload)"),
    )
    groupplot(
        figure[2, 1],
        run,
        groups;
        axis=(; title="Hottest unit of each core, synthetic PARSEC-shaped workload"),
    )
    groupplot(
        figure[2, 2],
        run,
        groups;
        quantity=CalvanaPlots.POWER,
        axis=(; title="Power of each core, synthetic PARSEC-shaped workload"),
    )
    rankplot(
        figure[1:2, 3],
        run,
        leaf_paths(run, "/CPU");
        axis=(; title="Units by peak (synthetic workload)"),
    )
    return figure
end

"""The path of each core, `/CPU/C_0` …, and of the L3 where the chip has one."""
function _core_paths(run)
    paths = unique(join(split(path, "/")[1:3], "/") for path in leaf_paths(run, "/CPU"))
    return sort!(paths; by=path -> something(tryparse(Int, last(split(path, "_"))), -1))
end
