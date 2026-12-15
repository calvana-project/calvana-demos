# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

"""
The demos converted from HotGauge's examples (github.com/TuftsCompArchLab/HotGauge), and the
converter they share, from its 3D-ICE floorplans and stacks and its McPAT snapshots. Each
demo's chip files derive from HotGauge's and are under HotGauge's licence, in
`demos/hotgauge/LICENSE`; this module's code is under the repository's.
"""
module HotGauge

using CalvanaEngine: load_run, simulate!
using CalvanaPlots: CalvanaPlots, rankplot, tilemap, timeplot
using GLMakie: Figure
using JSON: JSON
using ..Showcase: leaf_paths, open_viewer, run_files, show_figure

export client7nm

include("convert.jl")
include(joinpath("client7nm", "demo.jl"))

"""The demos of this source, each a function with a `show` keyword."""
const DEMOS = (client7nm,)

end
