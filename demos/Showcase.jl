# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

"""
What every demo uses to load its chip and show its run: the run's files, the 3D view and the
figure windows. Each source's module imports what it needs from here by name.
"""
module Showcase

using CalvanaEngine: power_density, tile_power
using CalvanaEngine.Catalog: leafpath, tiles
using CalvanaEngine.Simulation: tile_temperatures
using CalvanaPlots: CalvanaPlots, chipviewer
using GLMakie: GLMakie

"""
    run_files(folder, scenario) -> Vector{String}

Return the paths of the three files a run of the demo in `folder` starts from: its chip, its
floorplan, and the scenario named `scenario` in its `scenarios/`.
"""
function run_files(folder, scenario)
    return joinpath.(folder, ["chip.yaml", "floorplan.yaml", "scenarios/$(scenario).yaml"])
end

"""
    show_figure(figure; show=true) -> figure

Show `figure` in a window of its own, unless `show` is `false`, and return it.
"""
function show_figure(figure; show=true)
    show && display(GLMakie.Screen(), figure)
    return figure
end

"""
    open_viewer(run, visible) -> Figure

Return the 3D view of `run`'s chip, coloured by each *Tile*'s temperature, power and power
density at the run's last *Step*, with only the *Layers* named in `visible` switched on.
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

"""
    last_step_metrics(run) -> NamedTuple

Return each *Tile*'s temperature, power and power density at `run`'s last *Step*, as the 3D
view takes them.
"""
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
    leaf_paths(run, node) -> Vector{String}

Return the path of each *Leaf* under `node`, once each, in the order of their *Tiles*: a
selection that draws one group per *Leaf*.
"""
function leaf_paths(run, node)
    catalog = run.catalog
    return unique(string(leafpath(catalog, tile)) for tile in tiles(catalog, node))
end

end
