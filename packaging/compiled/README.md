# Island packages

`tests/island_catalog_test.py` checks the size and SHA-256 of `shovey-island.zx`
against `packaging/island.json` and verifies that the public player excludes it.
Keep private sources and publisher keys outside this directory.

`python3 scripts/verify-island-delivery.py --released` reads `apps.json` at
the published Shovey tag. When the external Island entry is disabled, the
service still delivers the independently published package to existing buyers.
`packaging/island-delivery.json` pins that signed catalog. Update it only with
the verified publisher manifest for a new Island delivery. When the entry is
enabled, the service must match the released player's `packaging/island.json`.
Both paths require the paid download to deny unauthenticated access with HTTP 403.
