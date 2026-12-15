# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

"""
The many-core chips of HotSniper (github.com/anujpathania/HotSniper) built from its
Gainestown core, run on a synthetic workload shaped like PARSEC programs, with the files of
HotSniper's that they are converted from. The floorplans and configurations derive from
HotSniper's, under its MIT licence, in `demos/gainestown/LICENSE-HotSniper`, and from
HotSpot's, under HotSpot's licence, in `demos/gainestown/LICENSE-HotSpot`; this module's
code and the synthetic workload are under the repository's.
"""
module Gainestown

using CalvanaEngine: load_run, simulate!
using CalvanaPlots: CalvanaPlots, groupplot, rankplot, tilemap
using GLMakie: Figure
using ..HotSpotFormat: convert_chip, read_config, read_flp
using ..Showcase: leaf_paths, open_viewer, run_files, show_figure

export gainestown4, gainestown16, gainestown64

include("parsec.jl")
include("convert.jl")
include("figures.jl")
include(joinpath("gainestown4", "demo.jl"))
include(joinpath("gainestown16", "demo.jl"))
include(joinpath("gainestown64", "demo.jl"))

"""The demos of this source, each a function with a `show` keyword."""
const DEMOS = (gainestown4, gainestown16, gainestown64)

end
