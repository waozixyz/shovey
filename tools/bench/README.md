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
