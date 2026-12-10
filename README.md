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

Shovey Island is an optional paid expansion. Its compiled game is bundled with the standalone
player. Choose Buy to purchase it; verified owners can play without a separate
Island download. Browser collections without the included game use protected
package delivery.
The start of each signed-in session needs a connection to verify access. Once
verified, that session can keep playing offline. Cached packages are checked
against the public catalog's exact size and SHA-256 digest.

[F-Droid submission](https://gitlab.com/fdroid/fdroiddata/-/merge_requests/53911)
· [Report a problem](https://github.com/waozixyz/shovey/issues)

BSD 3-Clause. See [LICENSE](LICENSE).

## Tao development

From the Tao checkout, run the Lua port with Tao's `love` module.

```sh
./ziran run apps/waozi/shovey/main.lua
make -C apps/waozi/shovey tao-linux
```

The Linux build writes `build/shovey` with the public game assets embedded.
The top-right portrait shows the selected skin, as in the original player.
It opens [Entity](../entity/README.md)'s profile in a Shovey window over the
title, with the same profile and account documents as the Entity app.

| Folder | Contents |
| --- | --- |
| `main.lua`, `conf.lua` | The LÖVE entry and its window settings |
| `game/puzzle` | Rules, pieces, the engine, levels, par and replays |
| `game/solver` | The Classic solver |
| `game/play` | The board, its effects and controls |
| `game/map` | World map, level select, secret travel and the finale |
| `game/guide` | Pip's guide and hints |
| `game/shop` | Wallet, daily chest, coins, rewards and collectibles |
| `game/profile` | Progress, save migration and the Entity profile window |
| `game/ui` | Theme, sprites, title and settings |
| `game/i18n` | Translations, read from the player's catalogs in `src/` |
| `game/editor` | The level editor |
| `levels/` | The approved Classic campaign and its publication record |
| `assets/`, `art/` | Game art, fonts and sounds, and their sources |
| `packaging/`, `fastlane/`, `site/` | Android, Linux, F-Droid and Play packaging, store text and the web page |
| `scripts/`, `tools/`, `tests/` | Build and release scripts, level and art tools, and checks |
| `src/` | The released player |
| `docs/` | Screenshots |

`apps.json` and `version.json` stay at the root, where Arcade and F-Droid
read them.

Shovey Island stays private, in the ignored `src/island` folder.
`game/island.lua` brings it into a build made where that folder exists. The
title shows its cover between Classic and the editor only when Island's
pictures can be read too.

The port is in development. The commands below describe the legacy player.

## Android verification

After installing the signed APK on an authorized test phone, check the actual
installed player:

```sh
python3 tests/android_player_smoke_test.py --serial PHONE_SERIAL
```

This opens Shovey without clearing its data, checks startup errors and a visible
screen, and saves phone screenshots under `build/player/android-smoke`. Also
verify the title artwork, Classic map, level sprites and movement on that phone.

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
build-queue -- make world-map-test player-linux
```

Linux and Windows player builds use `ccache` when installed, reusing unchanged
C units in `$XDG_CACHE_HOME/shovey-ccache` (or `~/.cache/shovey-ccache`), with a
512 MB limit. Compiler, header and flag changes invalidate those units;
libraries are linked on every build. Without `ccache`, builds use the normal
compiler. The chest fixture reuses the locked compiler's runtime when present.

On a published release, GitHub verifies and reuses Gitea's signed normal APK
as the identical F-Droid reference. Manual rehearsals still build it from
source; the independent F-Droid reproducibility workflow remains in place.

Test Play, map selection and double-click entry on a private Xvfb display
after building the player:

```sh
sh tests/world_map_selection_ui_test.sh
```

The UI runner defaults to the sibling `waozixyz/apps/breeze` checkout for its
test driver. Set `UI_DRIVER_SOURCE` or pass `--driver-source` to use another
location; `--binary` selects another built player. Generated logs, screenshots,
temporary files and private profiles remain under ignored `work/` directories.

## CrazyGames submission build

Run `make web-crazygames` to build the guest browser edition and write
`work/crazygames.zip`. The ZIP uses relative asset paths and keeps local saves;
it does not include the website's external loading fallback. Run
`make package-crazygames-test` to verify the packaging rules. This prepares a
local Basic Launch candidate; uploading and submitting it through the
[CrazyGames Developer Portal](https://developer.crazygames.com/) is a separate step.
