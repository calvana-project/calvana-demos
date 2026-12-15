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
| `gainestown4()`, in [`demos/gainestown/gainestown4/`](demos/gainestown/gainestown4/) | HotSniper's default chip: four of its Gainestown (Xeon X5550-like) cores of 21 units, 4.31 × 2.08 mm each, and a shared L3 on an 8.62 × 6.214 mm die, HotSpot's package, 318.15 K ambient | **synthetic** activity shaped like five PARSEC programs (blackscholes, swaptions, canneal, streamcluster, x264), four threads each, one after another, 2 s from the ambient | HotSniper's `hotspot/` [[2]](#references); workload our own, from published characterisations [[3]](#references) |
| `gainestown16()`, in [`demos/gainestown/gainestown16/`](demos/gainestown/gainestown16/) | HotSniper's sixteen cores, 4 × 4, on a 17.24 × 8.32 mm die | **synthetic** PARSEC-shaped activity: blackscholes, swaptions, canneal and streamcluster at once, one per quadrant, 2 s | as above [[2]](#references) [[3]](#references) |
| `gainestown64()`, in [`demos/gainestown/gainestown64/`](demos/gainestown/gainestown64/) | HotSniper's 64 cores, 8 × 8, on a 34.48 × 16.64 mm die, in HotSpot's block model where HotSniper uses its grid model | **synthetic** PARSEC-shaped activity: sixteen programs on blocks of 2 × 2 cores, all 64 cores running, the five programs in turn, 1 s | as above [[2]](#references) [[3]](#references) |
| `client7nm()`, in [`demos/hotgauge/client7nm/`](demos/hotgauge/client7nm/) | HotGauge's 7 nm client CPU, seven cores of 32 units, on a 6.2 × 4.6 mm die under a solder TIM, a copper spreader, grease and a heat sink, 10⁵ W/(m² K) to 303.15 K | ten McPAT snapshots of a single-threaded workload, 0.2 ms each, replayed once from 303.15 K, 2 ms | HotGauge's `examples/` [[4]](#references) |
| `multigpu()`, in [`demos/tap25d/multigpu/`](demos/tap25d/multigpu/) | TAP-2.5D's conceptual Multi-GPU System: a 105 W CPU, two 295 W GPUs and three 20 W HBM stacks on a 45 mm silicon interposer, over HotSpot's spreader and sink | constant powers, steady state; the three placements of the TAP-2.5D paper's Fig. 4 side by side | TAP-2.5D's `configs/sys_multigpu.cfg` [[5]](#references) |
| `micro150()`, in [`demos/tap25d/micro150/`](demos/tap25d/micro150/) | TAP-2.5D's CPU-DRAM System: four 150 W CPUs and four 20 W DRAM stacks on a 45 mm interposer | constant powers, steady state; the four placements of Fig. 5, from the original layout to TAP-2.5D's | TAP-2.5D's `configs/sys_micro150.cfg` [[5]](#references) |
| `ascend910()`, in [`demos/tap25d/ascend910/`](demos/tap25d/ascend910/) | TAP-2.5D's Ascend 910 System: a 256 W compute die, a 14 W I/O die and four 20 W HBM stacks on a 45 mm interposer | constant powers, steady state; the three placements of Fig. 6 | TAP-2.5D's `configs/sys_ascend910.cfg` [[5]](#references) |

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
gainestown16()
client7nm()
micro150()
```

The first call of a session compiles first, which takes a couple of minutes; the next calls
take seconds. A call returns its run, so `run = ev6()` keeps it to look at afterwards.

**3. What a call opens.** Two windows: the chip in 3D, and the run's figures. A TAP-2.5D
call shows its system's placements side by side, and TAP-2.5D's own placement in 3D.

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
have a piece under each unit of the die. Where HotSpot draws one trapezoid on each side of the
die and of the spreader, here the spreader around the die and the sink around the spreader are
cut in 8 rings of rectangles, each side of a ring cut in 4 along its length; none draws power.
The convection resistance is an *Interface* under the ambient. HotSpot's secondary heat path is
left out, as HotSpot leaves it out by default.

**Checked against HotSpot.** Run beside HotSpot built from source, the units' steady
temperatures came out within 0.15 K of HotSpot's, and over the trace 0.07 K apart on average,
0.5 K at most (2026-12-15).

## HotSniper's Gainestown chips

The power is **synthetic**: no simulator ran PARSEC. Each unit's activity is derived from
published characterisations of the programs (instruction mix, cache misses, instructions per
cycle, serial and parallel time), each number cited in `demos/gainestown/parsec.jl`. Its level
is a measured Nehalem's power density over PARSEC (a 45 nm Core i7 920, 60.4 W on its 263 mm²
die) on each core's drawn area; `power=:measured` gives each core a quarter of that chip's
power instead, about seven times the density. The *Step* is 0.1 ms; `dt=1.0e-3` runs at
HotSniper's 1 ms. HotSniper's core overlaps two pairs of units by 10 µm; here they are moved
apart by 10 µm, each keeping its size. The package is cut as EV6's. Run beside HotSpot built
from HotSniper's copy on 2026-12-15, with the same power, the units' steady temperatures came
out within 0.06 K on four cores and 0.21 K on sixteen at the default level.

## HotGauge's 7 nm client CPU

The figures window shows the die's peak temperature on its own colour range and its mean power
density, the busy core's units over the run, and those units ranked by peak. HotGauge's McPAT
snapshots are mapped onto the floorplan's units as HotGauge maps them, including two of its
quirks, kept as they are: the busy core's power enters both the core's own unit and its
sub-units, and the eighth core McPAT simulated has no place on the seven-core floorplan.

**How the chip was approximated.** HotGauge simulates with 3D-ICE on 50 µm cells; here every
layer of its stack has a piece under each unit of the die, one temperature each, with the
cooling as HotGauge's heat transfer coefficient.

**Checked against 3D-ICE.** Run beside 3D-ICE built with HotGauge's patches on 2026-12-15, on
the same input and a 25 µm grid, both put the hottest unit in `RBB_1` throughout; after 2 ms
the units agree to 1.9 K RMS, and the hottest, 13 µm wide, reads 15 K above 3D-ICE, which has
not converged on it itself (89 °C at 50 µm, 94 °C at 25 µm).

## TAP-2.5D's 2.5D systems

Each call opens the system's placements from the TAP-2.5D paper side by side, the chiplets
above and the organic substrate below (the layer the paper's thermal maps show), on one colour
range, each titled with the temperature at the centre of its hottest chiplet beside the paper's
number; and TAP-2.5D's own placement in 3D.

**How the stack was approximated.** TAP-2.5D's six layers (substrate, C4, interposer,
microbumps, chiplets, TIM) under HotSpot's spreader and sink, with TAP-2.5D's materials and the
package parameters of HotSpot's default configuration. A layer of several materials is several
*Layers* side by side at one height. Every layer is cut into the same 1 mm rectangles; the
spreader and sink outside the interposer on a 2.8 mm grid.

**Checked against HotSpot.** Run beside HotSpot 6.0 built from source on TAP-2.5D's inputs for
the same placements on 2026-12-15: at HotSpot's resolution every chiplet's centre within
−0.7 to +1.2 K of HotSpot's, and the peak as the paper defines it within −0.5 to +0.8 K of the
paper's in each placement.

## Licences

The demos' scripts and this repository's own files are under the Apache License 2.0
([LICENSE](LICENSE)). Each demo's chip files keep the licence of the source they derive from,
in that source's folder, as listed here:

- `demos/hotspot/`: HotSpot's licence, [demos/hotspot/LICENSE](demos/hotspot/LICENSE), for
  every file taken or converted from HotSpot; the scripts are under the Apache License 2.0.
  `ev6/original/` holds HotSpot's `ev6.flp`, `gcc.ptrace` and `example.config` unmodified, from
  [github.com/uvahotspot/HotSpot](https://github.com/uvahotspot/HotSpot), `examples/example1`.
- `demos/gainestown/`: HotSniper's MIT licence,
  [demos/gainestown/LICENSE-HotSniper](demos/gainestown/LICENSE-HotSniper), and HotSpot's
  licence, [demos/gainestown/LICENSE-HotSpot](demos/gainestown/LICENSE-HotSpot), for every file
  taken or converted from HotSniper's `hotspot/` folder, which holds HotSniper's copy of
  HotSpot; the scripts and the synthetic workload are under the Apache License 2.0. Each demo's
  `original/` holds HotSniper's floorplan and HotSpot configuration unmodified, from
  [github.com/anujpathania/HotSniper](https://github.com/anujpathania/HotSniper), `hotspot/`,
  commit `4fc50567`. HotSniper's `LICENSE` also holds the Pin and Cheetah terms, which cover
  none of these files.
- `demos/hotgauge/`: HotGauge's licence (BSD-3-Clause-Clear in form),
  [demos/hotgauge/LICENSE](demos/hotgauge/LICENSE), for every file taken or converted from
  HotGauge; the scripts are under the Apache License 2.0. `client7nm/original/` holds
  HotGauge's `skylake7nm_7core_3_3D-ICE.flp`, `skylake.stk` and the ten `block_powers_*.json` of
  `example_workload/7nm` unmodified, from
  [github.com/TuftsCompArchLab/HotGauge](https://github.com/TuftsCompArchLab/HotGauge) at
  commit `eac2269`.
- `demos/tap25d/`: TAP-2.5D's licence, the Apache License 2.0,
  [demos/tap25d/LICENSE](demos/tap25d/LICENSE), for every file taken or converted from
  TAP-2.5D. Each demo's `original/` holds TAP-2.5D's `configs/sys_<system>.cfg` unmodified,
  from [github.com/bu-icsg/TAP-2.5D](https://github.com/bu-icsg/TAP-2.5D) at commit `3a3f4e5`.
  The placements are read from the TAP-2.5D paper's figures, and the package parameters are
  those of HotSpot's default configuration.

## References

If you use a demo in your work, cite its source as well as Calvana.

1. HotSpot, the source of `ev6` in `demos/hotspot/`, of the HotSpot files in
   `demos/gainestown/`, and of TAP-2.5D's package parameters:
   - K. Skadron, M. R. Stan, W. Huang, S. Velusamy, D. Tarjan and K. Sankaranarayanan,
     "Temperature-Aware Microarchitecture", in *Proceedings of the 30th International Symposium
     on Computer Architecture (ISCA)*, June 2003.
   - R. Zhang, M. R. Stan and K. Skadron, "HotSpot 6.0: Validation, Acceleration and
     Extension", University of Virginia, Tech. Report CS-2015-04, 2015.
2. HotSniper, the source of the chips in `demos/gainestown/`:
   - A. Pathania and J. Henkel, "HotSniper: Sniper-Based Toolchain for Many-Core Thermal
     Simulations in Open Systems", *IEEE Embedded Systems Letters* 11(2), 54–57, 2019,
     doi:10.1109/LES.2018.2866594.
3. The published characterisations behind the synthetic workload of `demos/gainestown/`:
   - C. Bienia, "Benchmarking Modern Multiprocessors", PhD thesis, Princeton University, 2011.
   - C.-H. Hong and C. Yoo, "Performance Implications of Co-scheduling Modern Parallel
     Applications on NUMA Multi-core Systems", HotPar 2012.
   - W. Heirman, S. Sarkar, T. E. Carlson, I. Hur and L. Eeckhout, "Power-aware multi-core
     simulation for early design stage hardware/software co-optimization", PACT 2012.
   - M. Rapp, A. Pathania, T. Mitra and J. Henkel, "Prediction-based task migration on S-NUCA
     many-cores", DATE 2019.
   - L. Siddhu, R. Kedia, S. Pandey, M. Rapp, A. Pathania, J. Henkel and P. R. Panda, "CoMeT: An
     Integrated Interval Thermal Simulation Toolchain for 2D, 2.5D, and 3D Processor-Memory
     Systems", *ACM TACO* 19(3), article 44, 2022, doi:10.1145/3532185.
   - Y. Shen, S. Niknam, A. Pathania and A. D. Pimentel, "Thermal Management for S-NUCA
     Many-Cores via Synchronous Thread Rotations", DATE 2023.
   - G. Southern, "Effective Performance Analysis of Modern CPUs", PhD dissertation, UC Santa
     Cruz, 2016.
   - H. Esmaeilzadeh, T. Cao, X. Yang, S. M. Blackburn and K. S. McKinley, "Looking back on the
     language and hardware revolutions: measured power, performance, and scaling", ASPLOS 2011.
   - D. Brooks, V. Tiwari and M. Martonosi, "Wattch: a framework for architectural-level power
     analysis and optimizations", ISCA 2000.
4. HotGauge, the source of `client7nm` in `demos/hotgauge/`:
   - A. Hankin, D. Werner, M. Amiraski, J. Sebot, K. Vaidyanathan and M. Hempstead, "HotGauge:
     A Methodology for Characterizing Advanced Hotspots in Modern and Next Generation
     Processors", in *Proceedings of the IEEE International Symposium on Workload
     Characterization (IISWC)*, 2021, pp. 163–175.
5. TAP-2.5D, the source of `multigpu`, `micro150` and `ascend910` in `demos/tap25d/`:
   - Y. Ma, L. Delshadtehrani, C. Demirkiran, J. L. Abellán and A. Joshi, "TAP-2.5D: A
     Thermally-Aware Chiplet Placement Methodology for 2.5D Systems", in *Proceedings of
     Design, Automation and Test in Europe (DATE)*, 2021.
   - The CPU-DRAM System's original layout: A. Kannan, N. Enright Jerger and G. H. Loh,
     "Enabling interposer-based disintegration of multi-core processors", in *Proceedings of
     the 48th IEEE/ACM International Symposium on Microarchitecture (MICRO)*, 2015.
