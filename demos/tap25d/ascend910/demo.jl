# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# TAP-2.5D's Ascend 910 System, configs/sys_ascend910.cfg in original/, in the three
# placements its paper draws in Fig. 6. Part of the module TAP25D, in demos/tap25d/TAP25D.jl.

# The chiplets' centres in mm on the 45 mm interposer, read off the outlines of the paper's
# Fig. 6, whose evaluation HotSpot reproduces to the paper's every digit; the chiplets in the
# configuration's order, and `rotated` for one turned a quarter from it. The original layout's
# centres are not on the placer's 1 mm grid, and are read to 0.005 mm.
"""
The Ascend 910 System's placements in the TAP-2.5D paper, with the peak temperature in °C
the paper reports for each: `original`, the commercial product's layout, Fig. 6(a);
`compact`, Compact-2.5D's, Fig. 6(b); `tap`, TAP-2.5D's, Fig. 6(c).
"""
const ASCEND910_PLACEMENTS = (
    original=(
        link_type="nppl",
        x=[17.15, 38.35, 7.335, 21.305, 21.305, 7.335],
        y=[22.6, 22.6, 33.875, 33.875, 11.125, 11.125],
        rotated=[true, false, true, true, true, true],
        title="Original layout",
        paper=75.48,
    ),
    compact=(
        link_type="nppl",
        x=[17, 34, 8, 8, 19, 22],
        y=[24, 10, 12, 38, 9, 38],
        rotated=[true, true, true, true, false, true],
        title="Compact-2.5D",
        paper=75.13,
    ),
    tap=(
        link_type="nppl",
        x=[17, 39, 24, 23, 10, 11],
        y=[25, 25, 13, 37, 37, 13],
        rotated=[true, false, true, true, true, true],
        title="TAP-2.5D",
        paper=75.47,
    ),
)

"""The chiplets' names, in the configuration's order, as the TAP-2.5D paper names them."""
const ASCEND910_NAMES = ["VIRTUVIAN", "NIMBUS", "HBM0", "HBM1", "HBM2", "HBM3"]

"""
    ascend910(; show=true)

Run TAP-2.5D's Ascend 910 System, a 256 W compute die, a 14 W I/O die and four HBM stacks on
a 45 mm silicon interposer, in the three placements of the TAP-2.5D paper's Fig. 6, and
return the runs by placement: `original`, `compact` and `tap`, each holding one *Step* at its
steady state. With `show`, open the placements' thermal maps side by side and TAP-2.5D's
placement in 3D.
"""
function ascend910(; show=true)
    folder = @__DIR__
    names = keys(ASCEND910_PLACEMENTS)
    runs = NamedTuple{names}(map(name -> steady_run(folder, name), names))
    figure = placement_figure(runs, values(ASCEND910_PLACEMENTS), ASCEND910_NAMES)
    show_figure(figure; show)
    show_figure(open_viewer(runs.tap, (:CHIPLETS,)); show)
    return runs
end

"""
    write_ascend910(folder=@__DIR__)

Write the Ascend 910 System's chip, floorplans, power models, workload and scenario into
`folder`, converted from TAP-2.5D's configuration in its `original/`, replacing the files
there.
"""
function write_ascend910(folder=@__DIR__)
    convert_system(
        folder;
        config=joinpath(folder, "original", "sys_ascend910.cfg"),
        names=ASCEND910_NAMES,
        placements=ASCEND910_PLACEMENTS,
        cells=CELLS,
        package_cells=PACKAGE_CELLS,
        side=PAPER_INTERPOSER,
        about=[
            "TAP-2.5D's Ascend 910 System: a 256 W compute die (Virtuvian, in the paper's",
            "spelling), a 14 W I/O die (Nimbus) and four 20 W HBM stacks on a 45 mm",
            "silicon interposer, the size the TAP-2.5D paper evaluates (its configuration",
            "says 50 mm). Each chiplet runs an Activity of its name, drawing its power",
            "from the configuration, constant.",
        ],
    )
    return nothing
end
