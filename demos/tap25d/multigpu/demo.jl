# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# TAP-2.5D's conceptual Multi-GPU System, configs/sys_multigpu.cfg in original/, in the three
# placements its paper draws in Fig. 4. Part of the module TAP25D, in demos/tap25d/TAP25D.jl.

# The chiplets' centres in mm on the 45 mm interposer, read off the outlines of the paper's
# Fig. 4, whose evaluation HotSpot reproduces to the paper's every digit; the chiplets in the
# configuration's order, and `rotated` for one turned a quarter from it.
"""
The Multi-GPU System's placements in the TAP-2.5D paper, with the peak temperature in °C the
paper reports for each: `compact`, Compact-2.5D's, Fig. 4(a); `tap`, TAP-2.5D's with
non-pipelined links, Fig. 4(b); `tap_gas_station`, TAP-2.5D's with gas-station links,
Fig. 4(c).
"""
const MULTIGPU_PLACEMENTS = (
    compact=(
        link_type="nppl",
        x=[17, 10, 34, 5, 25, 35],
        y=[12, 29, 15, 12, 32, 32],
        rotated=falses(6),
        title="Compact-2.5D",
        paper=95.31,
    ),
    tap=(
        link_type="nppl",
        x=[8, 10, 35, 7, 26, 21],
        y=[7, 35, 10, 19, 39, 7],
        rotated=[false, false, false, true, true, false],
        title="TAP-2.5D",
        paper=91.25,
    ),
    tap_gas_station=(
        link_type="ppl",
        x=[9, 35, 10, 15, 21, 24],
        y=[37, 35, 10, 26, 37, 12],
        rotated=[false, false, false, true, false, false],
        title="TAP-2.5D, gas-station links",
        paper=91.52,
    ),
)

"""The chiplets' names, in the configuration's order, as the TAP-2.5D paper names them."""
const MULTIGPU_NAMES = ["CPU", "GPU0", "GPU1", "HBM0", "HBM1", "HBM2"]

"""
    multigpu(; show=true)

Run TAP-2.5D's Multi-GPU System, a CPU, two GPUs and three HBM stacks on a 45 mm silicon
interposer, in the three placements of the TAP-2.5D paper's Fig. 4, and return the runs by
placement: `compact`, `tap` and `tap_gas_station`, each holding one *Step* at its steady
state. With `show`, open the placements' thermal maps side by side and TAP-2.5D's placement
in 3D.
"""
function multigpu(; show=true)
    folder = @__DIR__
    names = keys(MULTIGPU_PLACEMENTS)
    runs = NamedTuple{names}(map(name -> steady_run(folder, name), names))
    figure = placement_figure(runs, values(MULTIGPU_PLACEMENTS), MULTIGPU_NAMES)
    show_figure(figure; show)
    show_figure(open_viewer(runs.tap, (:CHIPLETS,)); show)
    return runs
end

"""
    write_multigpu(folder=@__DIR__)

Write the Multi-GPU System's chip, floorplans, power models, workload and scenario into
`folder`, converted from TAP-2.5D's configuration in its `original/`, replacing the files
there.
"""
function write_multigpu(folder=@__DIR__)
    convert_system(
        folder;
        config=joinpath(folder, "original", "sys_multigpu.cfg"),
        names=MULTIGPU_NAMES,
        placements=MULTIGPU_PLACEMENTS,
        cells=CELLS,
        package_cells=PACKAGE_CELLS,
        side=PAPER_INTERPOSER,
        about=[
            "TAP-2.5D's conceptual Multi-GPU System: a 105 W CPU, two 295 W GPUs and",
            "three 20 W HBM stacks on a 45 mm silicon interposer, the size the TAP-2.5D",
            "paper evaluates (its configuration says 50 mm). Each chiplet runs an Activity",
            "of its name, drawing its power from the configuration, constant.",
        ],
    )
    return nothing
end
