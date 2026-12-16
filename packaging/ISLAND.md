# Island packages

Build a private ZX04 candidate with `python3 scripts/player.py island-package`.
Verify it with `python3 tests/island_delivery_test.py --bundle build/shovey-island.zx`.
Keep the image, private sources and publisher keys out of the public repository.
Building a candidate leaves the signed delivery and published descriptor unchanged.

`python3 scripts/verify-island-delivery.py --released` reads `apps.json` at
the published Shovey tag. When the external Island entry is disabled, the
service still delivers the independently published package to existing buyers.
`packaging/island-delivery.json` pins that signed catalog. Update it only with
the verified publisher manifest for a new Island delivery. When the entry is
enabled, the service must match the released player's `packaging/island.json`.
Both paths require the paid download to deny unauthenticated access with HTTP 403.
