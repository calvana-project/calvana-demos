# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

"""
The demos converted from HotSpot's examples (github.com/uvahotspot/HotSpot) by the converter
of HotSpot's formats, `demos/formats/HotSpotFormat.jl`. Each demo's chip files derive from
HotSpot's and are under HotSpot's licence, in `demos/hotspot/LICENSE`; this module's code is
under the repository's.
"""
module HotSpot

using CalvanaEngine: CalvanaEngine, build_thermal, load_run, simulate!
using CalvanaEngine.Power: dynamic_channels
using CalvanaEngine.Thermal: steady_state
using CalvanaEngine.Vocabulary: ActivityName, declared_symbols
using CalvanaPlots: CalvanaPlots, rankplot, tilemap, timeplot
using GLMakie: Figure
using ..HotSpotFormat: convert_example
using ..Showcase: leaf_paths, open_viewer, run_files, show_figure

export ev6

include(joinpath("ev6", "demo.jl"))

"""The demos of this source, each a function with a `show` keyword."""
const DEMOS = (ev6,)

end
