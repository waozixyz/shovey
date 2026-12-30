# Shovey benchmarks

Run from the Shovey repository root. The story benchmark uses the current native
solver and replays every reported win through the Lua rules.

```sh
make solver
./scripts/ziran.sh run tools/bench/bench.lua -- 1 10 4000000 greedy
```

The arguments are the first level, last level, maximum states per level and
optional search (`greedy`, `chain`, `bfs`, `macro-bfs`). `SHOVEY_BENCH_LEVELS`
selects a Classic JSON campaign. `SHOVEY_BENCH_SOLVER` selects the executable.

```sh
./scripts/ziran.sh run tools/bench/bench.lua -- frames 3 8
./scripts/ziran.sh run tools/bench/bench.lua -- engine 8000 10
./scripts/ziran.sh run tools/bench/bench.lua -- equal
./scripts/ziran.sh run tools/bench/bench.lua -- vm translation
```

`frames` times the Lua solver in steps of 20,000 iterations. `engine` combines
copying game state, applying an action and encoding it. `copy`, `move` and
`encode` time those operations individually. `equal` measures comparison of
state halves. The `vm` probes cover a constant result, a `large` allocation, a
`buffer` slice and loading a German `translation` from Shovey's catalog.

## Linux replay diagnostic, 26 December 2026

[Samples and verification](linux-20261226.json) cover seven alternating pairs
per workload on a shared host with SDK edits in progress. Ziran ZX01 AOT took
1,647.162 ms from launch to exit against 2,377.408 ms for LÖVE 11.5 with LuaJIT.
The observed 1.443× falls short of 2×. An idle-host score remains open.

| Median per launch | Ziran | LÖVE |
| --- | ---: | ---: |
| First draw, ms | 270.910 | 255.934 |
| Solve, ms | 566.142 | 978.959 |
| 95th percentile draw interval, ms | 15.396 | 24.125 |
| Intervals over 1/60 s | 9 | 27 |
| Intervals over 1/30 s | 5 | 7 |
| Move writes, ms | 93.329 | 636.304 |
| Peak RSS, MiB | 248.188 | 265.207 |

Every fresh profile won Classic 1 in 51 moves at cell 226 with identical move
frames and checkpoint. The harness queued Return after nine frames to allow
incremental loading. Each launch drew 185 frames including 75 result frames.
The [17 December reference](https://git.waozi.xyz/ziran/ziran/src/commit/0b7bab5851aab250b3a63f8c9ac93a00e0aeee60/tests/benchmarks/suites/shovey-current-20261217.md)
drew 176 frames. Intervals measure draw completion under unpaced software GL.
Subtracting each launch’s move writes gives medians of 1,547.796 and 1,616.242 ms.

Both campaign series matched all 176 reference rows and 25,792 actions.
The uninstrumented medians were 998.831 and 317.469 ms. Separate instrumented
runs measured the following phase medians in milliseconds.

| Phase | Ziran Dec 17 | Ziran Dec 26 | LÖVE Dec 17 | LÖVE Dec 26 |
| --- | ---: | ---: | ---: | ---: |
| Setup | 44.313 | 111.789 | 9.773 | 10.831 |
| Actions | 118.180 | 473.731 | 29.315 | 31.075 |
| Encoding | 49.548 | 134.119 | 8.114 | 8.623 |
| Printing | 0.537 | 2.477 | 0.325 | 0.339 |
| Other | 130.388 | 270.662 | 168.519 | 276.750 |
| Total | 338.173 | 995.384 | 214.455 | 328.570 |

The separate rendered execution replay counted 3,585,660 compiled and zero
interpreted entries. Dependency entries rose from 12,399 to 3,585,463 under
the verifier’s module-path classification. `ascii_field` and `index_entry`
accounted for 1,176,629 and 720,744 calls. Counts alone cannot assign CPU time.

The Ziran benchmark ran with `--zx01-aot --runs 7 --keep --campaign` and a
private JSON destination. `phases.py` used private displays 1461–1467 after
an occupied socket stopped the first attempt before sampling. `verify.py`
checked 5,896 artifacts. A separate pair verified automatic display allocation.

## Campaign action optimization, 26 December 2026

Seven alternating native pairs on Linux CPU 4 compared the rules at `f8ba830`
with the optimized rules using the same `campaign.lua` entry and approved
boards. Each process replayed 25,792 actions and matched the complete 176-row
reference digest in `campaign.py`. The host was shared. These CPU timings
exclude rendered gameplay and cannot establish a launch-to-exit speedup.

| CPU ms | Median | Samples in pair order |
| --- | ---: | --- |
| Actions before | 670.083 | 721.598, 638.965, 657.808, 679.675, 673.537, 670.083, 589.519 |
| Actions after | 270.142 | 295.365, 249.723, 272.199, 270.142, 253.973, 246.404, 281.332 |
| Whole replay before | 1025.443 | 1104.896, 979.510, 1000.683, 1050.053, 1030.208, 1025.443, 901.974 |
| Whole replay after | 626.654 | 689.737, 596.135, 630.489, 626.654, 581.286, 569.389, 649.653 |

The largest gain came from skipping per-step board scans for absent shadows
and shooters. Only six boards contain shadows and five contain shooters.
That change alone reduced action CPU time from 546.154 to 244.087 ms in a
separate seven-pair run. Reusing destination checks and skipping absent tick
actors gave a smaller improvement. Another pinned seven-pair comparison of
both changes against the original measured 512.530 to 184.470 ms.

Build the first binary before changing the rules. Repeat with `name=after`
after editing. The comparison measures `os.clock()` around each action loop
and child CPU usage for the entire process, including decoding and saving.

```sh
name=before
./scripts/ziran.sh build tools/bench/campaign.lua -o "$TMPDIR/$name.zx"
./scripts/ziran.sh build "$TMPDIR/$name.zx" --target native -o "$TMPDIR/$name"
# After building both binaries
taskset -c 4 python3 -B tools/bench/campaign.py "$TMPDIR/before" "$TMPDIR/after"
```

## First checkpoint, 26 December 2026

A native CPU probe over 176 boards measured 148.611 ms loading, 175.967 ms
saving once and 28.822 ms saving again. The first checkpoint decoded each
level again to compare its scenery. Keeping a separate snapshot of the two
normalized scenery layers at load time removes that decode.

Seven alternating pairs on CPU 4 using `campaign.py` matched every reference
row. Whole-process CPU time fell in every pair on the shared host. The median
fell from 702.464 ms at `eccb0fd` to 527.129 ms. These are replay timings only.

| CPU ms | Samples in pair order |
| --- | --- |
| Before | 760.316, 633.821, 767.442, 716.000, 694.623, 680.165, 702.464 |
| After | 527.129, 510.808, 642.856, 605.450, 496.334, 501.837, 537.746 |

## Private browser comparison, 26 December 2026

One shared-host pair compared a fresh `5255f29` player with the archived
`40affedf` site. Both ran locally in clean headless Chromium profiles with
HTTPS blocked, using `tests/web_love_harness.mjs` at 390 × 844. For four
seconds per screen, divide the change in DevTools `ScriptDuration` with
`threadTicks` by the count of distinct animation frame timestamps.

| Screen | 0.6.180 CPU ms/frame | 0.7.1 CPU ms/frame | Frames, old / new |
| --- | ---: | ---: | ---: |
| Title | 4.44 | 6.98 | 246 / 231 |
| Levels | 4.41 | 7.73 | 243 / 211 |
| Level 1 idle | 3.93 | 3.23 | 247 / 247 |
| Level 1 moving | 4.80 | 4.84 | 216 / 239 |

Click Levels at (56, 680) on the archive and (55, 745) on the current
player. The old target misses the new button and silently measures the
title again. Click level 1 at (71, 172), dismiss downloads at (108, 470),
choose swipe at (108, 410) and dismiss the guide at (314, 187). Repeat
Left, Left, Right, Right with a 120 ms delay after each key. Private captures
confirmed the list, dialogs, unobstructed board and changed player position
on both runs. Menu CPU costs increased. The movement difference is too small
to interpret from one pair. This run does not clear the web performance gate.

### Menu follow-up

Timing 90-frame blocks in a separate instrumented browser player showed about
2.5–3 ms per title update in account polling and 4.3–5.5 ms per Levels draw.
The production player now polls an adopted temporary account at 100 ms
intervals on an unchanged browser menu. Startup, account joins and sign-in
keep their original behavior. A single size-dependent canvas holds the
locked card artwork. The level numbers, progress and input remain live.

A consecutive local run used the same four-second method above, in column
order. Each entry gives CPU ms per frame and frame count.

| Screen | Archive | Before | After |
| --- | ---: | ---: | ---: |
| Title | 3.72 (247) | 4.31 (247) | 3.58 (243) |
| Levels | 2.80 (246) | 5.43 (224) | 3.02 (245) |
| Idle | 3.39 (247) | 2.57 (246) | 2.67 (247) |
| Moving | 3.95 (246) | 3.23 (241) | 3.23 (246) |

The local release test confirmed account binding, saved choices and a move
from cell 33 to 32 on both builds. Mean absolute RGB differences on Levels
were under one unit per channel out of 255. The SDK and host load varied.
An earlier, busier candidate run measured 6.35, 7.07, 5.06 and 5.46 ms.
This comparison still leaves Levels above the archive.

Drawing all locked cards before their numbers reduced WebGL `drawArrays`
from about 32 per frame (5,346 in 167 frames) to 13 (2,353 in 181 frames).
Count calls and unique animation timestamps for three seconds on the settled
list in a separate run. The title stayed at 18. Before batching, a second
Levels run took 5.30 ms/frame versus 3.09 for the archive. With batching the
list took 2.85 ms/frame over 247 frames. These shared-host timings vary with
load. The 390 × 844 Levels PNG was byte-identical before and after batching
(SHA-256 `aa716f664e174480b9419fcafd961ff657e632d7470d76100ffbcfc8ff711111`).

### Post-link verification

[Seven Linux pairs](linux-20261226-postlink.json) used `1c29148` before the
menu work. The phase retry with the retained compiler passed verification
of all 5,899 artifacts. Setup, action and encoding medians were 130.851,
190.609 and 17.699 ms for ZX and 15.203, 35.966 and 1.320 for LÖVE.
All 14 rendered runs agreed on 185 frames, 51 moves, cell 226 and the
checkpoint. The 1.145× launch-to-exit result missed 2×. The host remained
busy and SDK inputs changed. The separate CPU sample overran 664 times.

The next browser pair ran the batched player first and then the archive.
Title, Levels, idle and movement used 4.29, 2.85, 3.89 and 4.30 ms/frame
versus 2.80, 2.40, 3.82 and 3.81. The browser performance check stays open.
The browser and unpacked Linux ZX images on `079d0e0` matched each other
and a fresh UTC collection, SHA-256
`b1d7b431613553badf5fab6f46dd300f02520aed65658112fabf1232608b6f93`.

### Six browser pairs on 26 December

[Chromium results](browser-20261226.json) compare `02564a8` with the archived
0.6.180 player. Each pair used fresh local players with HTTPS blocked on
CPUs 4–7. The runs appear in execution order, with each player going first
three times. The host had variable I/O pressure. A focused compiler check
overlapped part of the last candidate run. Screenshots confirmed title,
Levels and Level 1 before and after the arrow sequence in each player.

Median script CPU in ms/frame over four-second intervals was 3.755 vs 3.495
on title, 2.995 vs 2.800 on Levels, 2.810 vs 2.920 at rest and 3.375 vs
3.580 walking. Both menus still need work. The title drew eleven static
rectangles and a triangle per frame for the Levels and Play buttons.

[Six more pairs](browser-20261226-menus.json) on `3827d6f` used the same
method after caching title controls and fitted level numbers. The Levels
screenshot at 390 × 844 matched the preceding player pixel for pixel.
Median script CPU was 4.525 vs 3.450 on title, 2.875 vs 2.720 on Levels,
2.835 vs 3.320 at rest and 3.725 vs 3.755 walking. Both players slowed
in the final pairs. The title ranged from 3.39 to 8.08 on the current
player and 2.56 to 6.17 on the archive. Both menus remain above the archive
median. These shared-host runs do not establish a deployment result.

### Portrait and progress

An instrumented browser build timed 120-frame blocks. Repeated skin reporting
from the title cost 1.6–2.9 ms/frame while the leaderboard was unavailable.
Using the shop's selected skin reduced the portrait work to 0.1–0.2 ms.
The same probe found pending sync even after hydration. In a focused ZX test
100 unchanged status polls made 100 host requests, decoded 100 responses and
formatted 200 progress records. Reusing the validated response and comparing
progress fields retained all host requests and eliminated the repeated decodes
and encodings. Test CPU fell from 86.736 ms to 39.164, 34.747 and 46.539 ms.

[Six complete pairs](browser-20261226-progress.json) on `73b988e` gave
median script CPU 4.475 vs 6.440 on title, 4.535 vs 4.750 on Levels,
4.825 vs 4.575 at rest and 5.425 vs 5.050 walking. Both menus improved
relative to the archive. The shared host experienced severe I/O stalls.
Two navigations timed out and screenshots caught three mismatched pairs.
Those attempts are listed separately. Gameplay needs a quieter comparison.

[A second six pairs](browser-20261226-repeat.json) on the same images under
lighter I/O pressure measured 2.740 vs 4.185 on title, 3.345 vs 3.405 on
Levels, 3.280 vs 3.185 at rest and 3.815 vs 3.915 walking. Screenshots
confirmed all 48 states. Across the twelve complete pairs the respective
medians were 3.555 vs 4.760, 3.955 vs 3.830, 3.470 vs 3.960 and 4.325 vs
4.345. Title improved in eleven pairs. Levels split six each way and idle
play had five wins, six losses and one tie. The sign of the small differences
varies with load. These runs leave the four-screen comparison open.

### Retained boat positions and Linux comparison

A warmed board without boats read 240 terrain cells per frame. With the first
eight positions recorded when terrain changes, it reads none. An isolated ZX
loop around `board.draw` with graphics calls stubbed took 152.751 ms of CPU
for 1,000 frames before and 50.068 ms after. The test covers sailing and the
rider, hull and wake ordering in both orientations.

[Seven production pairs](linux-20261226-board.json) on `ca172fe` verified
5,909 artifacts with stable SDK inputs. Median launch to exit was 1,384.721 ms
for ZX and 1,646.013 ms for stock LÖVE. The unrounded ratio 1.188696× misses
both the app's 1.2× goal and the shared harness's 2× goal. All 14 checkpoints
matched and all 14 campaign replays agreed on 25,792 actions across 176 boards.
Median campaign time was 604.673 vs 333.615 ms. The host still showed variable
load. Stock LÖVE launch times ranged from 1,547.819 to 3,017.243 ms.

The median across frame samples 15–110 was 3.969 vs 2.120 ms in `love.draw`.
For frames 111–185 it was 0.190 vs 0.083 ms. Focus the next probe on board
rendering. With 507 overruns for 164 CPU samples the profile cannot reliably
attribute this gap to individual functions.

[Six matched browser pairs](browser-20261226-board.json) on `ca172fe` used
fresh private Chromium profiles and the archived 0.6.180 player. The four
median script CPU measurements in ms/frame were 1.880 vs 2.850 on title,
2.130 vs 2.230 on Levels, 2.185 vs 2.415 idle and 2.840 vs 2.915 walking.
All four medians improved. A disk audit overlapped the run. The second pair
showed a guide over gameplay in the candidate. Both attempts from that pair
are recorded separately and the entire pair was repeated in the same order.
Screenshots confirmed each state and movement for the six valid pairs.
The comparison applies to local builds only.

### Classic replay CPU, 27 December 2026

The [locked Linux comparison](linux-20261227.json) on `18e2267` measured
1.166594× from launch to exit. The following focused check isolates campaign
CPU and does not measure the rendered Linux target.

`campaign.py` alternated seven pairs of native `campaign.lua` builds with rules from
`16601a6` and `c526bbe` on shared Omega using the same pinned toolchain.
All 14 outputs matched the reference digest for 176 boards and 25,792 actions.

| CPU time in ms | Samples in run order | Median |
| --- | --- | ---: |
| Actions before | 213.283, 224.434, 243.448, 219.592, 217.955, 214.789, 216.612 | 217.955 |
| Actions after | 206.371, 217.540, 199.961, 194.375, 189.262, 221.869, 202.056 | 202.056 |
| Process before | 378.070, 400.027, 437.051, 399.182, 390.439, 384.775, 386.970 | 390.439 |
| Process after | 352.460, 377.782, 350.696, 334.155, 326.330, 379.037, 350.163 | 350.696 |

### Shooter overlay

Run `./scripts/ziran.sh run tools/bench/shooter-draw.lua` with the pinned compiler.
The probe compares drawing commands on every campaign board with shooters,
then alternates the live scan and actor index on the same Level 1 state.
On shared Omega with compiler 4fd690b and one-minute load around 46, all 15
phase comparisons matched. CPU milliseconds per 1,000 overlay calls were

| Pair | Scan | Index |
|---|---:|---:|
| 1 | 199.221 | 4.501 |
| 2 | 197.667 | 4.628 |
| 3 | 207.393 | 7.767 |
| 4 | 206.965 | 5.229 |
| 5 | 182.621 | 4.664 |

The medians were 199.221 and 4.664 ms. Level 1 has no shooters. This isolates
avoiding 240 checks per frame and excludes graphics and launch time. The
locked seven-pair benchmark remains the measure of rendered speed.

### Ordinary player steps

Run `./scripts/ziran.sh run tools/bench/plain-walk.lua` with the pinned toolchain.
The first 50 actions of the approved Level 1 solution match at each save,
action string and cell trace. All 50 skip the full snapshot. Five alternating
pairs after validation on shared Omega (one-minute load 38.04, December 28)
measured 132.558/7.584, 115.554/5.496, 94.184/4.966, 103.079/5.897 and
107.466/5.516 ms of ZX CPU time for full/optimized `play.act`. Medians were
107.466 and 5.516 ms. The comparison forces the full path in the same image.
It excludes rendering, audio, disk I/O and the final win. Keep this diagnostic
separate from rendered comparisons and campaign results.

### Island crossing

Run `./scripts/ziran.sh run tools/bench/crossing.lua` with the pinned toolchain.
At 33 timestamps on Levels 1 and 29, all four departing layers and boat lists
matched fresh builds in both orientations. Level 29 at the chest entrance took
one build per orientation instead of 33. Five alternating ZX CPU pairs for a
portrait slide including the first build measured 282.738/11.258, 290.530/11.963,
273.873/14.864, 228.785/13.733 and 180.643/6.356 ms fresh/reused. Medians were
273.873 and 11.963 ms on shared Omega under load 34.81 during a web build on
December 28. This isolates layer preparation and excludes drawing and presentation.

### Animal updates between moves

Run `./scripts/ziran.sh run tools/bench/animal-idle.lua` on pinned ZX. Level 1
scheduled its first step at 1.201 s. The same 60 earlier timestamps required
14,400 animal checks with the scan forced and zero with the deadline retained.
Five alternating CPU pairs on shared Omega (load 9.11, December 28) measured
13.503/0.233, 13.745/0.234, 13.932/0.237, 14.539/0.264 and 14.634/0.245 ms.
Medians were 13.932 and 0.237 ms. This excludes movement and drawing.

### Player checkpoints on ordinary walks

Run `./scripts/ziran.sh run tools/bench/walk-saves.lua` on pinned ZX. Both
paths wrote 203 records to synthetic storage. The initial Level 1 checkpoint
and the next 50 steps matched fresh encodings in both the campaign save and
route metadata. Five alternating CPU pairs on shared Omega (load 8.18) took
33.410/18.724, 32.973/19.823, 34.770/19.772, 31.383/21.799 and 32.433/22.577 ms
with layer comparisons and tracked invalidation respectively. Medians were
32.973 and 19.823 ms. Timing includes actions and in-memory writes, excluding
validation, final win, disk, sound and rendering. `tests/checkpoint_cells.lua`
checks invalidation after pushes, slides, moving blocks, animal steps and reload.

The second comparison in `walk-saves.lua` holds tracked invalidation constant.
It checks each route metadata string byte for byte against the previous JSON
encoder. On December 29 the same 203 synthetic writes took 24.902/12.891,
22.117/13.639, 21.419/13.909, 18.766/12.637 and 19.995/12.675 CPU ms with
general escaping and fixed-alphabet fields respectively. Medians were 21.419
and 12.891 ms on pinned ZX, alternating order on shared Omega at one-minute
load 16.43 before and after. The same exclusions apply. Separately,
`tests/checkpoint_cells.lua` restores each checkpoint including the win and
checks the route, an escaped owner and final cell 226.

### Direct drawing during island crossings

`./scripts/ziran.sh run tools/bench/crossing-draw.lua` compares all 132 ordered
sprite and primitive streams for Levels 1 and 29 at 60 Hz in both orientations.
With canvas reuse disabled, both paths draw the same layers including animation.
The sparse path includes building the upper-layer lists on the first frame.
Five alternating pinned ZX CPU pairs for 33 Level 29 frames on shared Omega
(load 9.98 during a browser check) took 76.462/66.214, 56.526/46.521,
56.858/44.221, 55.933/45.092 and 56.336/44.991 ms. Medians were 56.526 and
45.092 ms. The graphics callbacks omit rasterization and presentation, so this
measures draw preparation only.

### Puzzle toolbar on the cached margins

Run `SHOVEY_TOOLBAR_SAMPLES=1 sh tests/board_frame_test.sh` with the pinned
SDK. A private Xvfb display renders the four margins at 390×844 with the
Level 1 toolbar drawn directly or retained in the same frame. The two warmed
paths must match pixel for pixel and expose five controls. Each sample times
12 draws and one final canvas readback, excluding board content, startup,
input, and presentation. The separate correctness pass changes locale, level,
hints, orientation, viewport and pixel density (1, 2, 2.75).

On shared Omega, one-minute load rose from 13.50 to 22.42 over the native
build and check. Alternating wall-time pairs in ms were 19.420/20.273,
17.572/6.479, 17.074/5.695, 16.233/5.435 and 18.974/7.932. The first pair
regressed. Medians were 17.572 and 6.479 ms. This is an isolated drawing
comparison and does not establish the complete replay speedup.

### Settled result screen

`SHOVEY_RESULT_SAMPLES=1 sh tests/board_frame_test.sh` uses private Xvfb
and a single software rendering thread. Each path draws the same Level 1
three-star result at 390×844 with a clear and two working targets. A separate
pixel check precedes five alternating pairs of 12 draws and one readback.
The retained path reuses the board canvas after the last star settles.

On shared Omega with one-minute load 16.27 before the build and 15.00 after
the check, direct/retained pairs in ms were 37.648/16.248, 37.513/15.822,
42.552/16.102, 39.491/15.789 and 39.319/16.064. The medians were 39.319
and 16.064 ms. This isolates warmed drawing and excludes the animation,
initial paint, presentation and the rest of the replay.

### Animated result screen

`SHOVEY_RESULT_SAMPLES=1 SHOVEY_RESULT_ANIMATION=1 sh tests/board_frame_test.sh`
uses the same setup with twelve animation times from 0 through 11/30 seconds.
Each sample includes the first card paint, eleven more frames and one readback.
Both paths use warmed assets. The retained path starts each sample with the
existing board canvas and no cached result. Direct and retained frames match at
the start, 0.2 seconds and the final sample time.

On shared Omega the one-minute load was 21.14 before building and 20.25 after
testing. Direct/retained pairs in ms were 35.450/19.918, 37.127/20.583,
34.851/19.772, 34.537/19.808 and 37.255/20.878. Medians were 35.450 and
19.918 ms. This measures only drawing during the animation and excludes
presentation, the transition to settled stars and the full replay.

### Combined board backdrop

Build `tests/board_density.lua` with `--sdk-from main.lua --target native`.
Run the test with `SHOVEY_BACKDROP_SAMPLES=1` on private Xvfb and one
software rendering thread. After comparing direct and cached pictures in
both orientations at 1×, 2× and 2.75×, the probe compares the Level 1
board at 390×844 with the same toolbar, player and warm terrain. It changes
the hint count twice and compares the pixels before the timing samples.
Each sample draws 12 unchanged frames with one readback. This excludes
terrain rebuilds, presentation, startup, updates and the rest of the replay.

Shared Omega one-minute load was 26.55 before and 25.94 after the test.
Five alternating pairs in ms for separate/combined were 19.186/16.084,
17.872/16.789, 18.170/18.262, 21.554/19.552 and 23.651/16.933. Medians were
19.186 and 16.933 ms. One pair reversed. Warm static backdrop draws dropped
from five to one, with moving sprites still drawn separately.

The December 29 cold draw check in `tests/board_density.lua` counts viewport
canvas allocations and backdrop image draws before warming either cache.
On Level 1 at 392×788 and 788×392, each at 1×, 2× and 2.75×, both counts
fell from two to one when terrain began painting directly into the frame.
Warm backdrop draws stayed at one. The six native pictures matched direct
drawing, including after switching to a separate terrain canvas and back.
One-minute host load was 26.67 to 28.25 on the final check. These counts
exclude sprite draws and do not measure frame time or process memory.

On the same six inputs, the combined frame created five canvas quads on
first draw and queried the render target twice on both first and warm draws.
Creating regions only for separate draws and sharing the frame density
reduced those counts to zero quads and one query. Direct pixels matched
through result return, target changes and switches between canvas modes.
One-minute load started at 29.35 before the change and ranged from 28.14
to 26.20 on the final run. These are operation counts only.

### Move effects on the 175 Classic boards

`tests/board_effects_test.lua` compares one synthetic move counter change
per starting board with and without the actor index. Identical projectile
order, origins, destinations and distances took 42,060 shooter checks on
the full path and 4,149 with the index on ZX. This includes projectile
collision checks. Boards with wandering animals or breakable walls still
scan the ground for changes. This measures calls during effect recording,
not a replay, rendered frame rate or elapsed time.

### Direction pad layout

`tests/web_mini_controls.lua` switches to normal play and draws 120 frames
without pointer input per size. At 390×600 the previous version mapped 480
button directions. With layout retained on the play grid, 390×600, 800×425
and 320×560 each mapped four. Hover, press and drag-out feedback are checked
separately. This counts layout calls with graphics stubbed out, not GPU work
or frame time.

### Sensor layers

The December 29 native `tests/board_density.lua` check draws five animated
sensors on four cells, including stacked sensors and a crate target. The
second cached frame at 0.3 seconds matched direct pixels in both orientations
at 1×, 2× and 2.75×. Individual atlas draws including the player went from
10 to 6. This excludes batch and canvas draws. One-minute host load sampled
at 12.74 and 13.79. No elapsed time comparison or full replay was run.

On Level 1, `tests/fish_layers.lua` counts animation lookups with graphics
stubbed. Across eight 0.1-second ticks the same four fish frames required
32 sprite reads before and four after. ZX and native Linux checked each
frame against the direct sprite calculation, then followed four fish moves.

### Result copy area

`sh tests/board_frame_test.sh` compares cached results against direct painting
on private Xvfb, including the star animation, both actions, replay, a reward
change and return to the board. On December 29 the 480×820 settled card with
no reward copied 162,032 logical pixels instead of 393,600. At 820×480 it
copied 126,128. The two regions replace a single full image draw and reuse
the existing host background clear. The canvas allocation stays the same.
Seven layouts matched direct pixels at scales including 2× and 2.75×. This
counts submitted area, not elapsed time or a new locked replay score.

`SHOVEY_RESULT_SAMPLES=1 SHOVEY_RESULT_REGIONS=1 sh tests/board_frame_test.sh`
compares full and partial copies of the same settled 480×820 Level 1 result
with three stars, 1,000 points and the completion reward. Direct painting and
both copies matched before timing. Each sample clears and draws 12 times and
reads back once. Private Xvfb used one software rendering thread. On shared
Omega the one-minute load was 14.68 before building and 15.15 after testing.
The five alternating full/regions pairs in ms were 19.507/9.379, 19.647/9.579,
19.135/9.237, 19.151/9.151 and 18.761/9.033. Median times of 19.151 and
9.237 ms give 2.07× for this operation alone. Both use native Shovey. This
excludes first paint, animation, presentation, play and launch. It does not
compare ZX and stock LÖVE or establish the full replay target.

### Opening sprite loads

`tests/board_density.lua` counts native sprite image creation before running the
pixel checks. With `a817353`, only `atlas.png` loads during initialization,
compared with all three sheets before that change. Level 1 draws moss at move
zero, so `terrain-edges.png` is already needed on the first board frame. The
51-move guest win uses two sheets in total. Explicitly drawing the login skin
then loads `login-skins.png` once across both orientations. These counts do
not measure time to first input or a change in the locked rendering score.

### Crossing floor coordinates

`./scripts/ziran.sh run tools/bench/crossing-draw.lua` checks 264 ordered
frames. The second comparison holds the sparse upper layers fixed, disables
home glow as in the slide and keeps every column visible. The reference uses
per-cell coordinates. The sliding path steps along each snapped row. Across 33
frames in either orientation `math.floor` calls fell from 9,000 to 2,565 on
Level 1 and from 9,333 to 2,139 on Level 29.

Level 29 portrait CPU milliseconds for five alternating pairs, 29 December,
with one-minute host load 20.53 to 20.73. Reference samples were 50.519,
45.774, 47.060, 45.500, 44.653. Stepped samples were 37.121, 38.938, 29.886,
29.820, 30.044. Medians were 45.774 and 30.044 ms. This uses stub graphics
and includes call dispatch. It cannot establish a rendered speedup. The
separate native `tests/board_density.lua` compares actual pixels at slide
offsets in both directions, retaining the full border column.

## Moto movement diagnostic

Build each revision in place while it is current. Use distinct APK names and
reserve the physical Moto for each run. The probe requires a fresh disposable
package, denies Internet access in the manifest and removes itself afterward.

```sh
export ZIRAN=$(python3 scripts/toolchain.py)
python3 tools/bench/android-steps.py --build-only build/player/moto-steps.apk
flock -w 600 ~/.cache/harmony/moto.lock python3 tools/bench/android-steps.py build/player/moto-steps.apk
```

The CSV beside the APK records one Classic 1 move per frame after 12 warmup
frames. Use `--csv PATH` for repeats. Summaries exclude the first move and
victory. Save time overlaps the input or update callback. The interval ends
at the current input and includes the preceding frame's presentation wait.
The companion `.result.csv` records 100 more frames with no additional input.
It includes the win fade, result card and provider work. `elapsed_ms` uses the
player clock since the win. `interval_ms` ends at this frame's update start.
Stage timers overlap and show calls taking at least 1 ms. Callback timings
cannot measure physical touch latency or GPU completion.

[29 December Moto samples](android-steps-20261229.json) used the same ZX image
with two sets of effects, in both orders. At 22050 Hz the first victory sound
blocked for 1787 and 2820 ms. At 48000 Hz it took 22 ms both times. The whole
winning input took 2053 and 3486 ms before, 197 and 200 ms after. Ordinary
interval medians stayed between 17.3 and 17.5 ms. Device load varied, especially
on the last run. These short checks do not establish a rendering speedup.

[Follow-up samples](android-win-20261229.json) compare the same route with
48 kHz effects in both builds. Queuing proofs locally and reusing unchanged
exit cells reduced winning input time from 264 and 489 ms to 164 and 141 ms.
The older build also measured 197 and 200 ms in the earlier sound comparison.
The 489 ms run spent 387 ms saving. Load varied too much to infer a stable
ratio. Those samples ended before the background provider handled queued proofs.

[Shared save and guide samples](android-flush-20261229.json) include timings
inside the winning input. In two pairs run in opposite orders, flushing the
unlock and score with the queued route took the save from 80.6 to 54.5 ms and
88.7 to 48.1 ms. The winning input took 126.8 to 96.5 ms and 111.9 to 73.8 ms.
The same two ZX images were used in reverse order for the second pair.

The final two runs check the guide separately. Reusing the opening lessons on
an unchanged walk reduced the guide callback from 10.8 to 1.2 ms. Sound startup
rose from 20.4 to 28.9 ms and the whole input took 85.2 and 86.8 ms. Across
all six runs, ordinary interval medians were 17.27 to 17.37 ms. The stage
timers overlap. Phone load varied and these short runs give no stable speedup
ratio or measurement of the locked rendering target.

[Result screen samples](android-result-20261229.json) compare `e0d310e` and
`17a62c7` with the extended probe. Both pairs used fresh offline profiles and
the second ran in reverse order. Times below are milliseconds.

| Measurement | Before 1 | After 1 | Before 2 | After 2 |
| --- | ---: | ---: | ---: | ---: |
| Ordinary median frame interval | 17.38 | 17.35 | 17.33 | 17.27 |
| Winning input | 89.6 | 104.6 | 67.6 | 97.0 |
| First card update and draw | 308.6 | 56.6 | 302.9 | 65.7 |
| Slowest update in 100 frames | 341.3 | 157.9 | 339.2 | 165.3 |
| Longest interval after the card appeared | 346.9 | 163.9 | 344.6 | 172.8 |

The first card still follows a 750 ms transition. On the earlier build its
update took 260–268 ms. Drawing it before the first profile poll brought that
update below 0.5 ms. Later frames still pause when the local profile opens.
The winning input was slower in both pairs, including higher sound startup
times. The 100 frames span different durations, so the totals include different
numbers of periodic polls. Phone load varied and one-minute build host load
samples ranged from 75 to 100. These checks cover only the opening puzzle.

## Linux frame pacing, 29 December 2026

`frames.py` runs the packaged player with a disposable profile and no network,
and times every presented frame through the preloaded `frames.c`. Start it on a
private display:

```sh
python3 tools/bench/frames.py --player build --sizes 1152x720 --output frames.json
```

It covers the title, scrolling and then resting on Levels, a still board and a
walk on Level 1. It fails if the saved move count differs from the steps sent.

These runs used Alpha (i7-8700, two CPUs allowed) while its GPU was also busy
with other work. The nested rows are Xephyr without DRI3, so Mesa draws on the
CPU; `LP_NUM_THREADS=1` kept both builds inside the CPU limit. Values are
milliseconds between frames at 1152 by 720, median and 95th percentile, from one
five-second run per screen.

| Screen | Nested before | Nested after |
| --- | --- | --- |
| Title | 11.3 / 11.7 | 11.7 / 13.8 |
| Levels | 29.7 / 30.9 | 9.3 / 30.9 |
| Board | 12.2 / 14.6 | 11.0 / 11.9 |
| Walk | 11.9 / 13.1 | 11.1 / 12.0 |

Only Levels changed. It no longer sets a scissor, which had made every frame
redraw the window; its picture is identical. Scrolling still redraws everything
and accounts for the 95th percentile. Differences on the other screens are noise.

On the RTX 5060 Ti the new build held 9.2 to 9.4 ms on every screen at 480 by
820 and 1920 by 1080, the same rate as a program that only clears its window on
that display. The game used 1.4 to 4.4 ms of CPU per frame and at most 0.09 ms of
GPU time at the median. The pinned `ziran/love` cannot open a window with
NVIDIA's driver, so those runs preloaded a stand-in for the fix in love 989b351.

The results are in `frames-20261229.json`.

`moto-web-20261229.json` holds the frame gaps of the web build on the Moto, measured with `web-frames.mjs`. Give the tool this file and it adds the new run itself.
