# Building Shovey

Ziran compiles Shovey's Lua sources into a portable ZX image. The game calls
Ziran's C implementation of the LÖVE API. The original Love2D executable is
only used for comparison tests.
Standalone builds use the compiler and source modules pinned in
`packaging/toolchain.json`. The install command restores `ziran.lock`, then
links every locked package to its exact pinned source revision. The restore
downloads the published registry bundles to verify their metadata only; every
module the game runs is compiled from the pinned sources, so no precompiled
module image is a code input. The install refuses to run unless the toolchain
pins cover the lock exactly and the links end up wiring every locked package.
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
`build/shovey`, a launcher that runs the same `build/shovey.zx` with the
packaged `ziran-run`, providers and public assets in `build/shovey-runtime/`.
The Linux download contains the same layout. Keep these files together.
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

`python3 scripts/player.py android` builds a development APK. For an unsigned
direct download, use `make android-direct` (`--release`). `make android-fdroid`
(`--fdroid`) builds a separate APK that waits for the player to sign in.
Both use the original `xyz.waozi.shovey` package, version code and launcher
aliases. Neither includes Google libraries. `--gplay` builds the Play APK and
`--bundle` builds its AAB with Play Billing. The direct, Play and web editions
try to create a temporary profile after local startup, outside active play.
A guest can keep playing if creation fails. Run `sh tests/run_web_player_probe.sh
web_offline_guest web_level_results_test` for both storage paths.

Test on a phone with `python3 scripts/player.py android --offline`. It builds
`build/shovey-offline.apk` with the release's content as the separate app
`xyz.waozi.shovey.offline`. That app has no internet permission, so it creates no
account on the live server and leaves an installed Shovey alone.
No build command installs or publishes an app.

`make web` builds the current browser game in `build/web`. Master updates deploy
that game to https://shovey.xyz for testing independently of Android releases.
Package it with `python3 scripts/prepare-pages.py build/web` and verify it with
`python3 tests/pages_browser_test.py build/web` before deploying to Pages.
Publishing an Android release remains a separate step.

Island is built separately with `python3 scripts/player.py island-package`
when its private source is available. The output and candidate descriptor go
in `build/`; this never changes a published Island hash. The public player
loads the protected guest only after entitlement verification.

`game/` contains the Lua rules, engine, play screens, level selector, guide, shop,
profile, translations and editor. Entity provides the shared account UI in
TypeScript; the native solver calls the same Lua puzzle rules from C.
`levels/approved.json` is the public Classic campaign. Portable player and
editor guests use the same compiled Lua screens and embed their public assets.

GitHub verifies the signed direct download from Gitea against the release
commit. It builds and signs F-Droid separately and compares the unsigned APK
byte for byte with an independent F-Droid rebuild before attaching it.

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
