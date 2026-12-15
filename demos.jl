# Copyright (c) 2026 gv.bambini@gmail.com
# SPDX-License-Identifier: Apache-2.0

# Calvana demos: chips described by configuration files, run with CalvanaEngine and drawn
# with CalvanaPlots.
#
#     julia --project=. -i demos.jl      then, at the prompt, a demo by name: ev6()
#
# Each source of demos is a module under demos/, with the demos taken from it and the
# converter from its formats. Each demo runs its chip from the files in its folder and
# opens two windows: the chip in 3D, to rotate, explode and colour by temperature or
# power, and the run's figures. The first run of a session compiles for a few minutes;
# run `warmup()` before showing.

using CalvanaEngine, CalvanaPlots, GLMakie

include(joinpath(@__DIR__, "demos", "Showcase.jl"))
include(joinpath(@__DIR__, "demos", "formats", "HotSpotFormat.jl"))
include(joinpath(@__DIR__, "demos", "hotspot", "HotSpot.jl"))
include(joinpath(@__DIR__, "demos", "gainestown", "Gainestown.jl"))
include(joinpath(@__DIR__, "demos", "hotgauge", "HotGauge.jl"))
include(joinpath(@__DIR__, "demos", "tap25d", "TAP25D.jl"))

using .HotSpot, .Gainestown, .HotGauge, .TAP25D

"""The sources of demos, each a module whose `DEMOS` are its demos."""
const SOURCES = (HotSpot, Gainestown, HotGauge, TAP25D)

"""Run every demo once without windows, so that showing them later starts at once."""
function warmup()
    for source in SOURCES, demo in source.DEMOS
        demo(; show=false)
    end
    return nothing
end
