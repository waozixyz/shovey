.DEFAULT_GOAL := all
ZIRAN ?= ./scripts/ziran.sh
EDITOR_BINARY ?= build/shovey-level-editor
JS_RUNTIME ?= node

# Exercise every behavior fixture in the VM and the current native provider.
define ziran_test
sh tests/run_lua_test.sh $(1)
endef

.PHONY: all levels bundles landscape previews solver bench test play import-tool scenery-tool routes-tool public-test scenery-pictures editor-card web web-test web-itch web-zx web-zx-test package-crazygames-test web-crazygames

.PHONY: editor editor-ui-test editor-save-test editor-glm-test editor-server-test star-merge-test
editor-server-test:
	python3 tests/editor_chest_test.py
	python3 tests/editor_server_test.py
	python3 tests/editor_queue_test.py
	python3 tests/editor_cancel_test.py

editor-glm-test: solver
	python3 tests/editor_glm_test.py
	$(call ziran_test,solver_test)

.PHONY: public-editor-test
public-editor-test:
	python3 tests/public_editor_test.py

editor-save-test: editor solver
	python3 tests/developer_editor_save_test.py
	python3 tests/editor_file_test.py

star-merge-test: editor
	$(call ziran_test,board_effects_test)
	env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS -u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 SDL_AUDIODRIVER=dummy \
		xvfb-run -a -n 400 -s '-screen 0 1600x1100x24' python3 tests/star_merge_ui_test.py --binary '$(EDITOR_BINARY)'

editor-ui-test star-merge-test: export KRYON_TEST_DRIVER=1

editor-ui-test: public-editor-test star-merge-test editor-server-test
	env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS HARMONY_DESKTOP_RECOVERY=0 \
		xvfb-run -a -n 400 -s '-screen 0 1600x1100x24' python3 tests/developer_editor_ui_test.py
	env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS -u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 \
		xvfb-run -a -n 400 -s '-screen 0 1600x1100x24' python3 tests/developer_editor_launch_ui_test.py
	env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS -u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 \
		xvfb-run -a -n 400 -s '-screen 0 1600x1100x24' python3 tests/developer_editor_designs_ui_test.py
	env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS -u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 \
		xvfb-run -a -n 400 -s '-screen 0 1600x1100x24' python3 tests/editor_chest_ui_test.py
	env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS HARMONY_DESKTOP_RECOVERY=0 \
		xvfb-run -a -n 400 -s '-screen 0 1600x1100x24' python3 tests/developer_editor_approval_ui_test.py
	env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS HARMONY_DESKTOP_RECOVERY=0 \
		xvfb-run -a -n 400 -s '-screen 0 1600x1100x24' python3 tests/editor_any_route_ui_test.py
	env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS HARMONY_DESKTOP_RECOVERY=0 \
		xvfb-run -a -n 400 -s '-screen 0 1600x1100x24' python3 tests/editor_memory_test.py --binary $(EDITOR_BINARY)

editor: levels
	python3 scripts/editor.py build

.PHONY: admin-editor
admin-editor: solver
	python3 scripts/package-editor.py

# Portable Classic/editor integration in an actual Love host.
.PHONY: inbe-ui-test
inbe-ui-test: bundles
	$(ZIRAN) build tests/hosted_player_check.lua -o build/shovey-hosted-check.zx
	$(ZIRAN) build build/shovey-hosted-check.zx --sdk-from tests/hosted_player_check.lua --target native -o build/shovey-hosted-check
	env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS \
		-u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 SDL_AUDIODRIVER=dummy \
		xvfb-run -a -n 400 -s '-screen 0 1600x1100x24' python3 tests/inbe_navigation_ui_test.py --vm
	env -u DISPLAY -u WAYLAND_DISPLAY -u XAUTHORITY -u DBUS_SESSION_BUS_ADDRESS \
		-u SESSION_MANAGER -u GDK_DISPLAY HARMONY_DESKTOP_RECOVERY=0 SDL_AUDIODRIVER=dummy \
		xvfb-run -a -n 400 -s '-screen 0 1600x1100x24' python3 tests/inbe_navigation_ui_test.py

all: player

# Production and development use the same Lua player and stable artifacts.
.PHONY: player player-zx player-linux tao-linux tao-android player-bundle android-direct android-fdroid android-gplay install
player player-zx:
	python3 scripts/player.py collection

player-linux tao-linux:
	python3 scripts/player.py linux

tao-android:
	python3 scripts/player.py android

player-bundle:
	python3 scripts/player.py android --bundle

android-direct:
	python3 scripts/player.py android --release

android-fdroid:
	python3 scripts/player.py android --fdroid

android-gplay:
	python3 scripts/player.py android --gplay

BIN_DIR ?= $(HOME)/.local/bin
DATA_DIR ?= $(if $(XDG_DATA_HOME),$(XDG_DATA_HOME),$(HOME)/.local/share)
PLAYER_DIR := $(DATA_DIR)/xyz.waozi.shovey/player
install: player-linux
	mkdir -p '$(BIN_DIR)' '$(DATA_DIR)/applications' '$(DATA_DIR)/icons/hicolor/256x256/apps' '$(PLAYER_DIR)'
	set -eu; stage=$$(mktemp -d '$(DATA_DIR)/xyz.waozi.shovey/.install.XXXXXXXX'); \
		trap 'if test -d "$$stage/previous" && ! test -e "$(PLAYER_DIR)"; then mv "$$stage/previous" "$(PLAYER_DIR)"; fi; rm -rf "$$stage"' EXIT; \
		mkdir "$$stage/next"; \
		cp -R build/shovey build/shovey.zx build/shovey-runtime "$$stage/next/"; \
		mv '$(PLAYER_DIR)' "$$stage/previous"; \
		mv "$$stage/next" '$(PLAYER_DIR)'
	printf '%s\n' '#!/bin/sh' 'exec "$(PLAYER_DIR)/shovey" "$$@"' > '$(BIN_DIR)/shovey.new'
	chmod 0755 '$(BIN_DIR)/shovey.new'
	mv -f '$(BIN_DIR)/shovey.new' '$(BIN_DIR)/shovey'
	python3 -c "from PIL import Image; Image.open('assets/branding/shovey-icon.png').resize((256, 256), Image.Resampling.LANCZOS).save('$(DATA_DIR)/icons/hicolor/256x256/apps/xyz.waozi.shovey.png')"
	install -m 0644 packaging/linux/xyz.waozi.shovey.desktop '$(DATA_DIR)/applications/'

# The player and tools read the canonical JSON directly.
.PHONY: levels
levels:
	python3 tools/levels/levels.py validate

landscape:
	python3 tools/levels/landscape.py --check

bundles: levels
	python3 scripts/build-bundles.py --ziran '$(ZIRAN)'

# All platform routes select the current Lua entry.
.PHONY: desktop web-zx web
desktop: player-linux
web-zx: web
web:
	python3 scripts/player.py web

web-itch: web

# CrazyGames Basic Launch: a self-contained relative-only ZIP made from the
# verified compiled web build, with index.html at the archive root.
CRAZYGAMES_OUT ?= build/crazygames.zip
web-crazygames: web
	python3 scripts/package_crazygames.py --output '$(CRAZYGAMES_OUT)'

package-crazygames-test:
	sh tests/package_crazygames_test.sh

web-test: web
	sh tests/run_web_player_probe.sh web_mini_test web_tap_beside_board_test web_live_campaign_test
	$(JS_RUNTIME) tests/web_copy_test.mjs

# Requires Mesh's signed referral-fixture.test; all state and traffic stay local.
.PHONY: referral-web-test
referral-web-test:
	sh tests/run_web_player_probe.sh referral_web_test

# Deletes and restores accounts in the browser. MESH_SERVER names a built server.
.PHONY: deleted-account-web-test
deleted-account-web-test:
	sh tests/run_web_player_probe.sh deleted_account_web_test

# The profile and the live campaign run on the ZX player's web edition.
web-zx-test:
	sh tests/run_web_player_probe.sh web_profile_test web_live_campaign_test web_selector_latest_test web_level_results_test web_dialog_colors_test

previews:
	python3 tools/levels/levels.py previews



solver:
	sh tools/solver/build.sh

# Benchmark the current solver against the authored campaign.
bench: levels solver
	$(ZIRAN) build tools/bench/bench.lua --target native -o build/shovey-bench

.PHONY: chest-fixture
chest-fixture:
	$(ZIRAN) run tests/chest_fixture.lua

.PHONY: artifact-test artifact-provider-test
artifact-test:
	python3 tests/packaged_catalog_test.py
	python3 tests/build_artifacts_test.py

artifact-provider-test:
	python3 tests/build_artifacts_test.py --providers --ziran '$(ZIRAN)'

.PHONY: game-maps-test
game-maps-test:
	python3 tests/game_maps_test.py

.PHONY: level-select-test
level-select-test:
	$(call ziran_test,level_select_focus_test)

.PHONY: secret-results-test
secret-results-test:
	python3 tests/secret_results_test.py

# Both suites check generated pictures that are absent from a clean checkout.
public-test test: secret-results-test previews

.PHONY: collectibles-test
collectibles-test:
	sh tests/collectibles_test.sh

.PHONY: shop-test
shop-test: collectibles-test levels
	sh tests/daily_chest_test.sh
	sh tests/shop_state_test.sh
	sh tests/shop_view_test.sh
	sh tests/shop_host_test.sh
	sh tests/island_unlock_test.sh
	python3 tests/island_package_test.py
	python3 tests/island_catalog_test.py
	python3 tests/island_campaign_config_test.py
	python3 tests/island_live_delivery_test.py
	python3 tests/island_publication_test.py

.PHONY: forest-puzzle-test
forest-puzzle-test: solver
	$(call ziran_test,forest_puzzle_test)
	python3 tests/forest_levels_test.py

official-update-test: levels
	$(call ziran_test,official_update_test)

public-test: hints-loading-test barrels-test solver laws game-maps-test level-select-test shop-test official-update-test forest-puzzle-test
	python3 tests/star_start_test.py
	python3 tests/editor_server_test.py
	python3 tests/campaign_publication_test.py
	$(call ziran_test,board_effects_test)
	$(call ziran_test,boat_layers_test)
	$(call ziran_test,shooter_puzzle_test)
	sh tests/guide_test.sh
	python3 tests/hidden_levels_test.py
	sh tests/secret_travel_test.sh
	sh tests/rewards_test.sh
	sh tests/shared_progress_test.sh
	sh tests/completion_path_test.sh
	sh tests/level_replay_test.sh
	python3 tools/levels/levels.py validate
	python3 tools/levels/landscape.py --check
	python3 tests/levels_test.py
	python3 tests/sprite_atlas_test.py
	$(call ziran_test,sprite_frames_test)
	python3 tests/classic_difficulty_test.py
	python3 tests/classic_63_65_68_test.py
	python3 tests/classic_73_74_test.py
	python3 tests/classic_variety_test.py
	python3 tests/assets_test.py

# Preserve the original law domains as independent exhaustive Lua checks.
.PHONY: laws
laws:
	sh tests/run_lua_test.sh level_change_laws progress_laws

test: hints-loading-test barrels-test solver laws game-maps-test shop-test forest-puzzle-test
	python3 tests/play_release_notes_test.py
	python3 tests/pages_packaging_test.py
	python3 tests/star_start_test.py
	python3 tests/editor_server_test.py
	python3 tests/campaign_publication_test.py
	python3 tests/build_artifacts_test.py
	$(call ziran_test,board_effects_test)
	$(call ziran_test,boat_layers_test)
	$(call ziran_test,shooter_puzzle_test)
	sh tests/guide_test.sh
	python3 tests/hidden_levels_test.py
	sh tests/secret_travel_test.sh
	sh tests/rewards_test.sh
	python3 tools/levels/levels.py validate
	python3 tests/levels_test.py
	python3 tests/sprite_atlas_test.py
	$(call ziran_test,sprite_frames_test)
	python3 tests/classic_difficulty_test.py
	python3 tests/classic_63_65_68_test.py
	python3 tests/classic_73_74_test.py
	python3 tests/classic_variety_test.py
	python3 tests/assets_test.py
	sh tests/editor_field_test.sh
	sh tests/editor_sharing_test.sh
	sh tests/engine_test.sh
	$(call ziran_test,solver_test)
	sh tests/controls_test.sh
	sh tests/shared_progress_test.sh
	sh tests/completion_path_test.sh
	sh tests/level_replay_test.sh
	$(MAKE) bundles

# Authoring tools use the same Lua engine as the player.
play: levels
	$(ZIRAN) build tools/play/play.lua --target native -o build/shovey-play

import-tool: levels
	$(ZIRAN) build tools/levels/import_edits.lua --target native -o build/shovey-import-edits

scenery-tool: levels
	$(ZIRAN) build tools/levels/scenery_tool.lua --target native -o build/shovey-scenery

routes-tool: levels
	$(ZIRAN) build tools/levels/routes_tool.lua --target native -o build/shovey-shorten

SCENERY_LEVELS ?= 1
scenery-pictures: levels
	@for level in $(SCENERY_LEVELS); do \
		sh tools/pixel/capture.sh tools/levels/scenery_picture.lua build/scenery-level-$$(printf %02d $$level).png $$level || exit 1; \
	done

editor-card: levels
	sh tools/pixel/capture.sh tools/pixel/editor_card.lua assets/shovey-editor/preview.png

.PHONY: barrels-test
barrels-test: solver
	$(call ziran_test,barrels_test)
	python3 tests/barrels_levels_test.py

.PHONY: hints-loading-test
hints-loading-test: levels
	sh tests/hints_loading_test.sh
	$(call ziran_test,live_campaign_test)

.PHONY: island-collectible-book-test
island-collectible-book-test:
	@if test -f src/island/lua/island_keepsakes.lua; then $(MAKE) island-collectible-book-test-private; else echo "Private Island source unavailable; book test skipped"; fi

island-collectible-book-test-private:
	$(call ziran_test,island_collectible_book_test)

.PHONY: island-gameplay-test
island-gameplay-test:
	@if test -f src/island/lua/island_engine.lua; then $(MAKE) island-gameplay-test-private; else echo "Private Island source unavailable; gameplay test skipped"; fi

island-gameplay-test-private:
	python3 scripts/island_campaign.py
	$(call ziran_test,island_gameplay_test)

.PHONY: publication
publication: solver
	mkdir -p build/campaign-publisher
	$(ZIRAN) build tools/publication.ts --target native -o build/campaign-publisher/publication
	cp build/shovey-solve-classic build/campaign-publisher/shovey-solve-classic

.PHONY: player-windows
player-windows:
	python3 scripts/player.py windows
