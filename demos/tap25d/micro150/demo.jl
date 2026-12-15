# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# TAP-2.5D's CPU-DRAM System, configs/sys_micro150.cfg in original/, in the four placements
# its paper draws in Fig. 5. Part of the module TAP25D, in demos/tap25d/TAP25D.jl.

# The chiplets' centres in mm on the 45 mm interposer, read off the outlines of the paper's
# Fig. 5, whose evaluation HotSpot reproduces to the paper's every digit; the chiplets in the
# configuration's order, and `rotated` for one turned a quarter from it. The original layout's
# centres are not on the placer's 1 mm grid, and are read to 0.005 mm.
"""
The CPU-DRAM System's placements in the TAP-2.5D paper, with the peak temperature in °C the
paper reports for each: `original`, the layout of the system's own design, Fig. 5(a);
`compact`, Compact-2.5D's, Fig. 5(b); `tap`, TAP-2.5D's with non-pipelined links, Fig. 5(c);
`tap_gas_station`, TAP-2.5D's with gas-station links, Fig. 5(d).
"""
const MICRO150_PLACEMENTS = (
    original=(
        link_type="nppl",
        x=[17.925, 27.075, 27.075, 17.925, 8.575, 36.425, 36.425, 8.575],
        y=[17.55, 17.55, 27.45, 27.45, 17.55, 17.55, 27.45, 27.45],
        rotated=falses(8),
        title="Original layout",
        paper=115.94,
    ),
    compact=(
        link_type="nppl",
        x=[11, 11, 23, 21, 21, 11, 33, 31],
        y=[34, 22, 10, 22, 34, 10, 10, 22],
        rotated=falses(8),
        title="Compact-2.5D",
        paper=113.54,
    ),
    tap=(
        link_type="nppl",
        x=[7, 7, 35, 39, 24, 8, 20, 27],
        y=[6, 39, 40, 12, 19, 22, 37, 8],
        rotated=[true, true, true, false, false, false, false, false],
        title="TAP-2.5D",
        paper=94.89,
    ),
    tap_gas_station=(
        link_type="ppl",
        x=[38, 5, 38, 7, 26, 15, 38, 24],
        y=[5, 7, 39, 38, 9, 10, 28, 37],
        rotated=[true, false, true, false, false, false, false, false],
        title="TAP-2.5D, gas-station links",
        paper=93.89,
    ),
)

"""The chiplets' names, in the configuration's order, as the TAP-2.5D paper names them."""
const MICRO150_NAMES = ["CPU0", "CPU1", "CPU2", "CPU3", "DRAM0", "DRAM1", "DRAM2", "DRAM3"]

"""
    micro150(; show=true)

Run TAP-2.5D's CPU-DRAM System, four 150 W CPUs and four DRAM stacks on a 45 mm silicon
interposer, in the four placements of the TAP-2.5D paper's Fig. 5, and return the runs by
placement: `original`, `compact`, `tap` and `tap_gas_station`, each holding one *Step* at
its steady state. With `show`, open the placements' thermal maps side by side and
TAP-2.5D's placement in 3D.
"""
function micro150(; show=true)
    folder = @__DIR__
    names = keys(MICRO150_PLACEMENTS)
    runs = NamedTuple{names}(map(name -> steady_run(folder, name), names))
    figure = placement_figure(runs, values(MICRO150_PLACEMENTS), MICRO150_NAMES)
    show_figure(figure; show)
    show_figure(open_viewer(runs.tap, (:CHIPLETS,)); show)
    return runs
end

"""
    write_micro150(folder=@__DIR__)

Write the CPU-DRAM System's chip, floorplans, power models, workload and scenario into
`folder`, converted from TAP-2.5D's configuration in its `original/`, replacing the files
there.
"""
function write_micro150(folder=@__DIR__)
    convert_system(
        folder;
        config=joinpath(folder, "original", "sys_micro150.cfg"),
        names=MICRO150_NAMES,
        placements=MICRO150_PLACEMENTS,
        cells=CELLS,
        package_cells=PACKAGE_CELLS,
        side=PAPER_INTERPOSER,
        about=[
            "TAP-2.5D's CPU-DRAM System (sys_micro150): four 150 W CPUs and four 20 W DRAM",
            "stacks on a 45 mm silicon interposer, the size the TAP-2.5D paper evaluates",
            "(its configuration says 50 mm). Each chiplet runs an Activity of its name,",
            "drawing its power from the configuration, constant.",
        ],
    )
    return nothing
end
