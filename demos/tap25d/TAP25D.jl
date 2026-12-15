# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

"""
The demos converted from TAP-2.5D's 2.5D systems (github.com/bu-icsg/TAP-2.5D), each
chiplet placement as its paper draws it, and the converter they share. Each demo's chip
files derive from TAP-2.5D's configurations and are under TAP-2.5D's licence, Apache-2.0, in
`demos/tap25d/LICENSE`; this module's code is under the repository's.
"""
module TAP25D

using CalvanaEngine: CalvanaEngine, build_thermal, load_run, simulate!
using CalvanaEngine.Catalog: layername, leafpath
using CalvanaEngine.Compile: region
using CalvanaEngine.Geometry: boundingbox
using CalvanaEngine.Power: dynamic_channels
using CalvanaEngine.Simulation: steady_state, tile_temperatures
using CalvanaEngine.Vocabulary: ActivityName, declared_symbols
using CalvanaPlots: CalvanaPlots, tilemap
using GLMakie: Figure
using ..Showcase: open_viewer, show_figure

export multigpu, micro150, ascend910

include("convert.jl")
include("steady.jl")

"""
The number of cells across the interposer of the grid the demos' *Layers* are cut on: 1 mm
cells on the 45 mm interposer, the step TAP-2.5D's placer moves a chiplet by.
"""
const CELLS = 45

"""
The number of cells across the interposer's side of the coarser grid the demos' spreader and
sink are cut on outside the interposer.
"""
const PACKAGE_CELLS = 16

"""The interposer's side, in mm, in every placement the TAP-2.5D paper evaluates."""
const PAPER_INTERPOSER = 45.0

include(joinpath("multigpu", "demo.jl"))
include(joinpath("micro150", "demo.jl"))
include(joinpath("ascend910", "demo.jl"))

"""The demos of this source, each a function with a `show` keyword."""
const DEMOS = (multigpu, micro150, ascend910)

end
