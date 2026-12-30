// Exercise the Lua player through actual Chromium pointer and keyboard events.
import assert from "node:assert/strict";
import { setTimeout as delay } from "node:timers/promises";
import { withGame, saveRecord } from "./web_love_harness.mjs";

const root = process.env.WEB_PLAYER_PROBE;
assert(root, "Run sh tests/run_web_player_probe.sh web_tap_beside_board_test");
const width = Number(process.env.WEB_TEST_WIDTH || 960);
const height = Number(process.env.WEB_TEST_HEIGHT || 600);
const arrows = [
  ["ArrowLeft", 37],
  ["ArrowUp", 38],
  ["ArrowRight", 39],
  ["ArrowDown", 40]
];

await withGame(
  root,
  async ({
    origin,
    command,
    evaluate,
    until,
    click,
    key,
    sendPointer,
    inspect,
    clear,
    page
  }) => {
    const button = async (id) => {
      const target = await until(
        () => inspect()?.targets.find((item) => item.id === id),
        `Missing ${id}`
      );
      await click(target.x + target.w / 2, target.y + target.h / 2);
    };
    const guide = () =>
      until(
        () => inspect()?.targets.some((item) => item.id === "guide-continue"),
        "Pip did not appear"
      );
    const closeGuide = async (action, label) => {
      // The save follows the picture of the last step.
      await until(() => {
        const { campaign, moves } = inspect(), at = campaign.indexOf("P");
        return parseInt(campaign.slice(at + 12, at + 20), 16) === moves;
      }, `${label}: the last step was not saved`);
      const before = inspect();
      await action();
      await until(
        () => !inspect()?.targets.some((item) => item.id === "guide-continue"),
        `${label} did not close Pip`
      );
      assert.equal(inspect().cell, before.cell, label);
      assert.equal(inspect().moves, before.moves, label);
      assert.equal(inspect().campaign, before.campaign, label);
    };
    const replay = async () => {
      await button("assets/shovey/shop/settings.png");
      await page("settings");
      await button("Pip’s tips");
      await guide();
    };
    const moved = async (actions) => {
      const before = inspect().cell;
      for (const action of actions) {
        await action();
        for (let i = 0; i < 7; i++) {
          if (inspect().cell !== before) {
            return;
          }
          await delay(85);
        }
      }
      assert.fail("Shovey did not move");
    };
    const swipe = async (dx, dy) => {
      const { grid } = inspect();
      const x = grid.x + grid.w / 2,
        y = grid.y + grid.h / 2;
      await sendPointer("mousePressed", x, y, 1);
      await sendPointer("mouseMoved", x + dx, y + dy, 1);
      await delay(75);
      await sendPointer("mouseReleased", x + dx, y + dy, 0);
    };
    await command("Network.enable");
    await command("Network.setBlockedURLs", { urls: ["https://*"] });
    await command("Page.navigate", { url: origin + "/" });
    const title = await page("title");
    // Android browsers otherwise tint the whole game on each tap.
    assert.equal(
      await evaluate("getComputedStyle(document.getElementById('ziran-love-canvas')).webkitTapHighlightColor"),
      "rgba(0, 0, 0, 0)"
    );
    for (const forbidden of [
      "Profile",
      "Dew",
      "Sign in",
      "Buy",
      "Fullscreen",
      "Waozi",
      "itch.io"
    ]) {
      assert(
        !title.labels.some((label) =>
          label.toLowerCase().includes(forbidden.toLowerCase())
        ),
        forbidden
      );
    }
    await button("Play");
    await button("Not now");
    await until(
      () => inspect()?.labels.includes("How do you want to move?"),
      "Initial controls question missing"
    );
    await button("Swipe and tap");
    await guide();
    assert(!inspect().labels.includes("How do you want to move?"));
    await moved(
      arrows.map(
        ([name, code]) =>
          () =>
            key(name, code)
      )
    );
    await guide();
    const { grid } = inspect();
    assert(grid.x > 0, "This viewport leaves room alongside the board");
    const centreY = grid.y + grid.h / 2;
    await closeGuide(() => click(grid.x / 2, centreY), "Tap beside the board");
    for (const [action, label] of [
      [() => click(grid.x + grid.w / 2, centreY), "Tap on the board"],
      [() => swipe(100, 0), "Swipe"],
      [() => button("guide-continue"), "Got it"],
      [() => key("Enter", 13), "Enter"],
      [() => key("Escape", 27), "Escape"]
    ]) {
      await replay();
      await closeGuide(action, label);
    }
    await moved(
      [grid.x / 2, (grid.x + grid.w + width) / 2].map((x) => () => click(x, centreY))
    );
    await moved(
      [
        [-100, 0],
        [0, -100],
        [100, 0],
        [0, 100]
      ].map(
        ([dx, dy]) =>
          () =>
            swipe(dx, dy)
      )
    );
    await button("assets/shovey/shop/settings.png");
    await button("Movement pad");
    await button("close-settings");
    const pad = await until(() => inspect()?.pad, "The movement pad did not appear");
    assert.equal(pad.x, 16);
    assert.equal(pad.y + pad.size, height - 16);
    const unit = pad.size / 3;
    await moved(
      [
        [0.5, 1.5],
        [1.5, 0.5],
        [2.5, 1.5],
        [1.5, 2.5]
      ].map(
        ([x, y]) =>
          () =>
            click(pad.x + x * unit, pad.y + y * unit)
      )
    );
    const saved = inspect().campaign;
    await until(
      async () =>
        (await evaluate(saveRecord("local.campaign", inspect().saveRoot))) === saved,
      "Campaign checkpoint was not committed to IndexedDB"
    );
    clear();
    await command("Page.reload");
    await page("title");
    assert.equal(inspect().campaign, saved);
    assert.equal(await evaluate(saveRecord("controls", inspect().saveRoot)), "on");
    await button("Level 1");
    assert.deepEqual(await until(() => inspect()?.pad, "Saved movement pad did not reopen"), pad);
    console.log(
      `Shovey ${width}×${height}: six Pip dismissals, keyboard beneath the tip, tap, swipe, pad and exact reload passed`
    );
  },
  { width, height }
);
