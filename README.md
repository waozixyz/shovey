<p align="center">
  <img src="fastlane/metadata/android/en-US/images/featureGraphic.png" alt="Shovey — Push. Solve. Come home." width="100%">
</p>

# Shovey

**Push. Solve. Come home.**

A colorful puzzle adventure about finding a path home. Push balls into matching
pits, move crates onto their marks and untangle the board one move at a time.

[Play online](https://shovey.xyz/)
· [Play on itch.io](https://waozi.itch.io/shovey)
· [Download for Android, Linux and Windows](https://github.com/waozixyz/shovey/releases/latest)
· [What's new](src/CHANGELOG.md)

## Find your way home

- **175 Classic puzzles:** discover a route through gardens, sand yards and winding rooms.
- **A world that moves:** portals, levers, gates and wandering animals change the path.
- **Play your way:** swipe, use the movement pad or a keyboard, in portrait or landscape.
- **Keep your progress:** revisit unlocked puzzles and try a fresh approach whenever you like.
- **Make something yours:** create and play your own boards in the integrated editor.

![Shovey Classic: colored balls, crates and a path home](docs/screenshots/hero.png)

## A look inside

<p align="center">
  <img src="docs/screenshots/classic.png" alt="Choose a Classic puzzle and revisit unlocked levels" width="30%">
  <img src="docs/screenshots/editor.png" alt="Paint and test your own puzzle in Shovey Editor" width="64%">
</p>

Open **Shovey Editor** from its cover on the start screen. Start a new board or make your own
copy of a story level. Paint the ground and objects, undo a stroke, then press
**Play** to try it. Drafts save as you edit, and proven puzzles can be exported.

## Yours to play

Play locally without an account. Shovey is free and open source, with no ads or
analytics SDK. Optional account and node features are separate from local play.

Shovey also runs inside [Arcade](https://github.com/waozixyz/arcade) and
[Breeze](https://github.com/waozixyz/breeze).

Shovey Island is an optional paid expansion. The player verifies ownership
before loading its separate protected package. Public downloads contain no
private Island boards; existing published package hashes remain unchanged.

[F-Droid submission](https://gitlab.com/fdroid/fdroiddata/-/merge_requests/53911)
· [Report a problem](https://github.com/waozixyz/shovey/issues)

BSD 3-Clause. See [LICENSE](LICENSE).

## Building from source

Shovey uses Ziran's Lua frontend and its C implementation of the LÖVE API.
Standalone builds use the compiler and source modules pinned in
`packaging/toolchain.json`. The install command restores `ziran.lock`, then
links those exact source revisions for the LÖVE host and Entity integration.
Use Python 3.11 or newer, Node.js 22.18 or newer, npm, curl, Make and a C compiler.
The native library list is in `.github/actions/toolchain/action.yml`.

```sh
./scripts/ziran.sh install
make player
make player-linux
make player-windows
make bundles
```

`make player` builds `build/shovey.zx`, `build/shovey-assets.zip` and its
`build/shovey.json` descriptor from `main.lua`. `make player-linux` builds
`build/shovey` with its public assets embedded, plus the Linux download.
`tao-linux` remains an alias for `player-linux`. Build intermediates live
in Ziran's external cache. Set `ZIRAN` to select a current compiler outside
the Ziran source tree. Standalone builds fetch and verify the exact pinned
compiler source; the Windows build also verifies its compiler and runtime
archives against the manifests in `packaging/windows/`.
`make bundles` builds the portable Classic and editor guests and their
descriptors in `build/games/`.

The top-right portrait opens Entity's profile inside Shovey. Classic progress,
settings and editor drafts are imported once from Arcade's records; the
originals are preserved. New saves retain the `arcade.shovey` identity.

Campaign authors can replay every published Classic route, including the
chest level, through the actual player without changing progress:

```sh
SHOVEY_VERIFY_ROUTES=1 build/shovey
```

`python3 scripts/player.py android` builds a development APK; `--release`
builds an unsigned APK for the existing release signer. Both use the original
`xyz.waozi.shovey` package and version code, and keep the old launcher aliases.
`--gplay` builds the Play APK and `--bundle` builds its AAB with Play Billing.
The normal and F-Droid APKs contain no Google libraries.
No build command installs or publishes an app.

Island is built separately with `python3 scripts/player.py island-package`
when its private source is available. The output and candidate descriptor go
in `build/`; this never changes a published Island hash. The public player
loads the protected guest only after entitlement verification.

`game/` contains the Lua rules, engine, play screens, map, guide, shop,
profile, translations and editor. Entity provides the shared account UI in
TypeScript; the native solver calls the same Lua puzzle rules from C.
`levels/approved.json` is the public Classic campaign. Portable player and
editor guests use the same compiled Lua screens and embed their public assets.

## World map development

Reusable map tools live in `scripts/` and `tests/`. The generator uses Pillow,
NumPy and SciPy. Regenerate the tiles and native geometry from a source pair:

```sh
python3 scripts/tile_world_map.py --version 4
```

Road guides are stored in `scripts/world_map_roads.json`. Source paintings live
under `work/world-map-source/`; generated game tiles and scene metadata live
under `assets/shovey/world-map/`.

Run spacing validation, the map suite and the Linux player build:

```sh
python3 tests/world_map_spacing_test.py
make world-map-test player-linux
```

On a published release, GitHub verifies and reuses Gitea's signed normal APK
as the identical F-Droid reference. Manual rehearsals still build it from
source; the independent F-Droid reproducibility workflow remains in place.

Test Play, map selection and double-click entry on a private Xvfb display
after building the player:

```sh
sh tests/world_map_selection_ui_test.sh
```

UI tests launch the unpacked production executable alongside a separate
observational probe built from the same source. Set `--binary` and `--probe`
to select a matching pair. `tests/build_native_player_probe.sh` builds the
probe; temporary profiles and captures stay outside the checkout.

## CrazyGames submission build

Run `make web-crazygames` to build the guest browser edition and write
`build/crazygames.zip`. The ZIP uses relative asset paths and keeps local saves;
it contains the complete compiled game and its public assets. Run
`make package-crazygames-test` to verify the packaging rules. This prepares a
local Basic Launch candidate; uploading and submitting it through the
[CrazyGames Developer Portal](https://developer.crazygames.com/) is a separate step.
