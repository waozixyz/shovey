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
