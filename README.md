# Calvana demos

Chips described by configuration files, run with
[CalvanaEngine](https://github.com/calvana-project/CalvanaEngine.jl) and drawn with
[CalvanaPlots](https://github.com/calvana-project/CalvanaPlots.jl). The demos are grouped by
the project they come from, one folder and one Julia module each under `demos/`: the source's
licence, the converter from its formats, and a folder per demo holding the chip's files, the
originals they were converted from, and the script that runs it and opens its figures.

## The demos

| Demo | Chip | Workload | Source |
|---|---|---|---|
| `ev6()`, in [`demos/hotspot/ev6/`](demos/hotspot/ev6/) | the Alpha 21264 (EV6) floorplan: 30 units on a 16 × 16 mm die, under an interface, a copper spreader and a copper heatsink, 0.1 K/W of convection to 318.15 K | `gcc.ptrace`, each unit's power every 10 ms, replayed once from the steady state at the trace's mean power, 1 s | HotSpot's `examples/example1` [[1]](#references) |

## Running

You need Julia 1.12 or later. CalvanaEngine and CalvanaPlots are not yet in Julia's General
registry: `Project.toml` fetches them from GitHub at the commits the demos were checked with.

**1. Start Julia in this folder**, with this folder's project:

```sh
julia --project=. -e 'using Pkg; Pkg.instantiate()'   # once
julia --project=. -i demos.jl
```

`-i` keeps the session open after loading `demos.jl`, at the `julia>` prompt; the windows live
as long as the session does.

**2. At the prompt, run a demo by name:**

```julia
warmup()   # optional, once per session: runs every demo without windows, so later calls are quick
ev6()
```

The first call of a session compiles first, which takes a couple of minutes; the next calls
take seconds. A call returns its run, so `run = ev6()` keeps it to look at afterwards.

**3. What a call opens.** Two windows: the chip in 3D, and the run's figures.

In the 3D view only the die is switched on, coloured by temperature at the last *Step*. On the
left, switch *Layers* on and off. On the right, choose the colour (temperature, power or power
density; "relative" spans the values' own range), explode the stack, change thickness and
inset, group by path level or domain. Drag to rotate, scroll to zoom, right-drag to pan, click
a *Tile* to select it. Hovering a *Tile* on a map names it.

**4. Again or anew.** A call can be run again in the same session; each opens new windows.
Close them with their close button, or all at once with `GLMakie.closeall()`. `exit()` ends the
session and closes them all.

## HotSpot's EV6

The figures window shows the die's peak temperature on its own colour range and its mean power
density, each unit's temperature over the trace, one line a unit, and the units ranked by peak,
with their mean.

**How the package was approximated.** As in HotSpot's block model, the spreader and the sink
have a piece under each unit of the die. HotSpot's four trapezoids around the die are here four
sides and four corners, rectangles, and the sink's pieces under the spreader's eight more; none
draws power. The convection resistance is an *Interface* under the ambient. HotSpot's secondary
heat path is left out, as HotSpot leaves it out by default.

**Checked against HotSpot.** Run beside HotSpot built from source on 2026-11-29, the units'
temperatures came out 0.6 to 1.4 K above HotSpot's, in the steady state and over the trace.

## Licences

The demos' scripts and this repository's own files are under the Apache License 2.0
([LICENSE](LICENSE)). Each demo's chip files keep the licence of the source they derive from,
in that source's folder, as listed here:

- `demos/hotspot/`: HotSpot's licence, [demos/hotspot/LICENSE](demos/hotspot/LICENSE), for
  every file taken or converted from HotSpot; the scripts are under the Apache License 2.0.
  `ev6/original/` holds HotSpot's `ev6.flp`, `gcc.ptrace` and `example.config` unmodified, from
  [github.com/uvahotspot/HotSpot](https://github.com/uvahotspot/HotSpot), `examples/example1`.

## References

If you use a demo in your work, cite its source as well as Calvana.

1. HotSpot, the source of `ev6` in `demos/hotspot/`:
   - K. Skadron, M. R. Stan, W. Huang, S. Velusamy, D. Tarjan and K. Sankaranarayanan,
     "Temperature-Aware Microarchitecture", in *Proceedings of the 30th International Symposium
     on Computer Architecture (ISCA)*, June 2003.
   - R. Zhang, M. R. Stan and K. Skadron, "HotSpot 6.0: Validation, Acceleration and
     Extension", University of Virginia, Tech. Report CS-2015-04, 2015.
