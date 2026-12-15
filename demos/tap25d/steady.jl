# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# What the three systems' demos share: a run brought to its steady state for each placement,
# and the figure that sets the placements side by side, as the paper's thermal maps do.

"""
    steady_run(folder, placement) -> ChipRun

Load the system in `folder` with its floorplan `floorplans/<placement>.yaml` and scenario
`steady.yaml`, and return the run holding one *Step* at its steady state: each chiplet at
its constant power, from its workload, with the ambient at the scenario's starting
temperature.
"""
function steady_run(folder, placement)
    files = joinpath.(folder, ["chip.yaml", "floorplans/$(placement).yaml"])
    run = load_run(files..., joinpath(folder, "scenarios", "steady.yaml"))
    chip_power, catalog = run.simulator.chip_power, run.catalog
    activities = declared_symbols(catalog, ActivityName)
    piece = Dict(
        a => _piece_power(joinpath(folder, "workloads", "data", "$(a).csv")) for
        a in activities
    )
    # One dynamic Channel per chiplet, drawn by each of its pieces.
    p = [piece[activities[a]] for a in dynamic_channels(chip_power).activity]
    ambient = run.initial_temperature[end]  # the Boundary Tile, numbered last
    start = steady_state(build_thermal(catalog.chip), chip_power, p, 1.0, ambient)
    CalvanaEngine.reset!(run; initial_temperature=start.T)
    simulate!(run; steps=1)
    return run
end

"""The power in W of one piece of a chiplet, its constant workload's `pact`."""
function _piece_power(path)
    _, row = Iterators.take(eachline(path), 2)
    return parse(Float64, split(row, ',')[3])
end

"""
    placement_figure(runs, placements, names) -> Figure

Return the steady states of `runs`, one column per placement of `placements` in their order:
the chiplets above, the substrate below, as the paper's thermal maps draw it, every map on
one colour range in °C, on axes spanning the interposer. Each column is titled with its placement's `title`, the temperature
at the centre of its hottest chiplet beside the peak the paper reports for it, `paper`, and
the temperature of the hottest point of any chiplet. `names` are the chiplets' names, in the
order of the placements' `x` and `y`.
"""
function placement_figure(runs, placements, names)
    temperatures = [collect(tile_temperatures(run)[:, end]) .- 273.15 for run in runs]
    lowest = minimum(minimum, temperatures)
    highest = maximum(maximum, temperatures)
    figure = Figure(; size=(560 * length(runs), 1000))
    for (column, (run, T, placement)) in enumerate(zip(runs, temperatures, placements))
        chip = run.catalog.chip
        hottest = maximum(
            T[t] for t in eachindex(T) if layername(run.catalog, t) == :CHIPLETS
        )
        centre = maximum(
            _centre_temperature(run, T, name, x, y) for
            (name, x, y) in zip(names, placement.x, placement.y)
        )
        title =
            "$(placement.title): $(round(centre; digits=1)) °C " *
            "(paper $(placement.paper) °C)\nhottest point $(round(hottest; digits=1)) °C"
        for (row, layer) in enumerate((:CHIPLETS, :SUBSTRATE))
            tilemap(
                figure[row, column],
                chip,
                run.catalog,
                layer;
                color=T .+ 273.15,
                quantity=CalvanaPlots.TEMPERATURE,
                colorrange=(lowest, highest),
                # The axes span the interposer, whatever the chiplets cover, so that the
                # placements compare at a glance.
                axis=(;
                    title=row == 1 ? title : "Substrate, under it",
                    limits=(0, PAPER_INTERPOSER, 0, PAPER_INTERPOSER),
                ),
            )
        end
    end
    return figure
end

# The paper's peak is HotSpot's temperature at each chiplet's centre, the hottest of them;
# the same is read here, so that the two numbers in a title mean the same thing.
"""
    _centre_temperature(run, T, name, x, y) -> Float64

Return the temperature in `T` at the point `(x, y)`, in mm, of the chiplet `name`: the mean
of its powered pieces touching the point, more than one where it lies on their edges.
"""
function _centre_temperature(run, T, name, x, y)
    chip, catalog = run.catalog.chip, run.catalog
    prefix = "/$(name)/ACTIVE/"
    touching = Float64[]
    for t in eachindex(T)
        startswith(string(leafpath(catalog, t)), prefix) || continue
        box = boundingbox(region(chip, t))
        (box.west <= x <= box.east && box.south <= y <= box.north) && push!(touching, T[t])
    end
    return sum(touching) / length(touching)
end
