# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# Calvana demos: chips described by configuration files, run with CalvanaEngine and drawn with
# CalvanaPlots.
#
#     julia --project=. -i demos.jl      then, at the prompt, a demo by name, such as   ev6()
#
# Each demo runs its chip from the files in its folder under demos/ and opens two windows: the
# chip in 3D, to rotate, explode and colour by temperature or power, and the run's figures. The
# first run of a session compiles for a few minutes; run `warmup()` before showing.

using CalvanaEngine, CalvanaPlots, GLMakie
using CalvanaEngine: power_density, tile_power
using CalvanaEngine.Catalog: leafpath, tiles
using CalvanaEngine.Simulation: tile_temperatures

"""The three files a run of the demo in `folder` starts from, with the scenario `scenario`."""
function run_files(folder, scenario)
    return joinpath.(folder, ["chip.yaml", "floorplan.yaml", "scenarios/$(scenario).yaml"])
end

"""Show `figure` in a window of its own, unless `show` is `false`; return `figure`."""
function show_figure(figure; show=true)
    show && display(GLMakie.Screen(), figure)
    return figure
end

"""
Open `run`'s chip in the 3D viewer, coloured by each Tile's temperature, power and power
density at the run's last Step, with only the Layers in `visible` switched on.
"""
function open_viewer(run, visible)
    (; chip) = run.catalog
    (; figure, controls) = chipviewer(chip, run.catalog; metrics=last_step_metrics(run))
    for (layer, toggle) in
        zip(CalvanaPlots.stack_geometry(chip, run.catalog), controls.layers)
        toggle.active[] = layer.name in visible
    end
    return figure
end

"""Each Tile's temperature, power and power density at the run's last Step, for the 3D view."""
function last_step_metrics(run)
    chip = run.catalog.chip
    P = collect(tile_power(run).total[:, end])
    return (
        temperature=collect(tile_temperatures(run)[:, end]),
        power=P,
        power_density=power_density(chip, P),
    )
end

"""
The path of each Leaf under `node`, in the order of their Tiles, for a selection of one group
per Leaf.
"""
function leaf_paths(run, node)
    catalog = run.catalog
    return unique(string(leafpath(catalog, tile)) for tile in tiles(catalog, node))
end

"""The demos, each a function of the same name with a `show` keyword; `warmup` runs them all."""
const DEMOS = Function[]

include(joinpath(@__DIR__, "demos", "hotspot-ev6", "demo.jl"))

"""Run every demo once without windows, so that showing them later starts at once."""
function warmup()
    foreach(demo -> demo(; show=false), DEMOS)
    return nothing
end
