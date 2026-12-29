import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFile } from "node:fs/promises";
import { setTimeout as delay } from "node:timers/promises";
import { saveRecord, withGame } from "./web_love_harness.mjs";

const root = process.env.WEB_PLAYER_PROBE;
assert(root, "Run sh tests/run_web_player_probe.sh web_selector_latest_test");
const fixture = execFileSync(
  "sh",
  [new URL("./guide_test.sh", import.meta.url).pathname, "--fixture", "74"],
  { encoding: "utf8" }
).trimEnd();
const leverFixture = execFileSync(
  "sh",
  [new URL("./guide_test.sh", import.meta.url).pathname, "--fixture", "7"],
  { encoding: "utf8" }
).trimEnd();
const { levels } = JSON.parse(
  await readFile(new URL("../levels/approved.json", import.meta.url), "utf8")
);
const arrows = [
  ["ArrowLeft", 37],
  ["ArrowUp", 38],
  ["ArrowRight", 39],
  ["ArrowDown", 40]
];
const back = "assets/shovey/controls/back.png";

// Fish move independently between frames. Compare the stationary board bytes and count each species.
function stationaryCampaign(text) {
  const positionAt = text.indexOf("P");
  assert(positionAt > 0, "Campaign position is missing");
  const cells = text.split(""),
    fish = [0, 0, 0];
  for (let cell = 0; cell < 240; cell++) {
    const at = positionAt + 32 + cell * 6;
    const kind = parseInt(text.slice(at, at + 2), 16);
    if (kind < 89 || kind > 91) {
      continue;
    }
    fish[kind - 89]++;
    assert(parseInt(text.slice(at + 4, at + 6), 16) <= 4, "Invalid fish facing");
    cells.splice(at, 2, "4", "0"); // ShoveyFish rests on water (64).
    cells.splice(at + 4, 2, "0", "4");
  }
  return { state: cells.join(""), fish };
}

await withGame(
  root,
  async ({ origin, command, evaluate, until, click, key, resize, sendPointer, inspect, clear, page }) => {
    const shown = (id) =>
      inspect()?.targets.find((item) => item.id === id && item.visible);
    const button = async (id) => {
      const item = await until(() => shown(id), `Missing visible ${id}`);
      await click(item.x + item.w / 2, item.y + item.h / 2);
    };
    const playing = (level) =>
      until(
        () => inspect()?.page === "play" && inspect().level === level && shown(back),
        `Board ${level} did not open`
      );
    const card = (level) =>
      until(
        () => inspect()?.page === "levels" && shown(`level-${level}`),
        `Level ${level} is outside the selector viewport`
      );
    const wheelToFirst = async () => {
      await command("Input.dispatchMouseEvent", {
        type: "mouseWheel",
        x: inspect().w / 2,
        y: inspect().h / 2,
        deltaX: 0,
        deltaY: -100000
      });
      await card(1);
      await delay(400);
      assert(shown("level-1"), "Manual scrolling snapped back");
    };

    await command("Page.navigate", { url: origin + "/" });
    const initial = await page("title");
    assert(shown("Play"));
    assert(initial.art.includes("assets/shovey/shop/dew.png"));
    assert(!initial.art.some(path => path.includes("shovey-editor")));
    assert(!shown("next-cover") && !shown("previous-cover"));
    for (const [from, to] of [[0.85, 0.02], [0.02, 0.98]]) {
      await sendPointer("mousePressed", initial.w * from, initial.h / 2, 1);
      await sendPointer("mouseMoved", initial.w * to, initial.h / 2, 1);
      await sendPointer("mouseReleased", initial.w * to, initial.h / 2, 0);
      await delay(100);
      assert.equal(inspect().page, "title");
      const background = inspect().artBounds.find(({path}) => path.includes("shovey-portrait.jpg"));
      assert.deepEqual([background.x, background.y, background.w, background.h], [0, 0, initial.w, initial.h]);
    }
    await key("ArrowRight", 39);
    await key("ArrowLeft", 37);
    assert(!inspect().art.some(path => path.includes("shovey-editor")));
    await button("Play");
    await button("Not now");
    await button("Swipe and tap");
    await until(() => shown("guide-continue"), "Pip introduction did not open");
    assert(inspect().art.includes("assets/shovey/pip.png"), "Pip artwork is missing");
    const before = stationaryCampaign(inspect().campaign);
    const at = before.state.indexOf("P");
    assert.equal(before.state.slice(at + 12, at + 20), "00000000");
    const cell = (parseInt(before.state.slice(at + 4, at + 6), 16) + 1)
      .toString(16)
      .padStart(2, "0");
    const expected =
      before.state.slice(0, at + 4) +
      cell +
      "02" +
      before.state.slice(at + 8, at + 12) +
      "00000001" +
      before.state.slice(at + 20);
    await key(...arrows[2]);
    await until(
      () => inspect()?.moves === 1,
      "Keyboard input under Pip did not move Shovey"
    );
    assert(shown("guide-continue"), "Movement dismissed Pip");
    // The save follows the picture of the step.
    const saved = () => parseInt(inspect().campaign.slice(at + 12, at + 20), 16) === 1;
    await until(saved, "The step was not saved");
    const after = inspect().campaign;
    assert.deepEqual(stationaryCampaign(after), { state: expected, fish: before.fish });
    await button("guide-continue");
    await until(() => !shown("guide-continue"), "Pip did not dismiss");
    assert.equal(inspect().campaign, after, "Dismissing Pip changed the checkpoint");
    const directory = inspect().saveRoot;
    await until(
      async () =>
        (await evaluate(saveRecord("local.guide.seen", directory))) === "G100000001",
      "Pip acknowledgment was not durable"
    );
    // Flushes commit the whole in-memory save tree, so a session that is still
    // running can restore stale records over injected ones. Unload the game on
    // an inert same-origin document before writing IndexedDB, then start it.
    const install = async (records) => {
      await command("Page.navigate", { url: origin + "/fixture-install" });
      await until(
        async () => (await evaluate("document.URL")) === origin + "/fixture-install",
        "Fixture document did not replace the game"
      );
      await evaluate(`new Promise((resolve, reject) => {
    const request = indexedDB.open('/ziran-save');
    request.onerror = () => reject(request.error);
    request.onsuccess = () => {
      const db = request.result, tx = db.transaction('FILE_DATA', 'readwrite');
      const store = tx.objectStore('FILE_DATA');
      for (const [name, value] of Object.entries(${JSON.stringify(records)})) {
        store.put({ mode: 33206, timestamp: new Date(), contents: new TextEncoder().encode(value) }, ${JSON.stringify(directory)} + '/' + name);
      }
      tx.oncomplete = () => { db.close(); resolve(); };
      tx.onerror = () => { db.close(); reject(tx.error); };
    };
  })`);
      clear();
      await command("Page.navigate", { url: origin + "/" });
    };
    await install({
      "local.campaign": fixture,
      "local.guide.seen": "G1ffffffff",
      controls: "off",
      "level-updates": "off"
    });
    await page("title");
    await button("levels");
    await card(74);
    await button("level-74");
    await playing(74);
    for (const [width, height, latest] of [
      [390, 844, 74],
      [960, 600, 2]
    ]) {
      await resize(width, height);
      await until(
        () => inspect()?.w === width && inspect().h === height,
        "Viewport did not resize"
      );
      await button(back);
      await card(latest);
      await wheelToFirst();
      await button("level-1");
      await playing(1);
      await button(back);
      await card(1);
      if (latest === 74) {
        await button("level-1");
        await playing(1);
        let moves = 0;
        for (const direction of levels[0].solution) {
          await key(...arrows[Number(direction)]);
          moves++;
          await until(
            () => inspect()?.moves === moves,
            `Authored solution stopped at move ${moves}`
          );
        }
        await until(
          () => inspect()?.labels.includes("Level 1 complete") && shown("Next"),
          "Winning level 1 showed no result"
        );
        await button("Next");
        await playing(2);
        await button(back);
        await card(2);
      }
      await button(latest === 74 ? "level-2" : "level-1");
    }
    await install({
      "local.campaign": leverFixture,
      "local.guide.seen": "G1ffffffdf",
      controls: "off",
      "level-updates": "off"
    });
    await page("title");
    await button("levels");
    await card(7);
    await button("level-7");
    await playing(7);
    await until(() => inspect()?.topic === 5, "Lever lesson did not appear");
    let demonstrated = false;
    for (const direction of levels.find(level => level.number === 7).solution) {
      const moves = inspect().moves;
      await key(...arrows[(Number(direction) + (inspect().grid.wide ? 3 : 0)) % 4]);
      await until(() => inspect()?.moves > moves, "Lever route did not accept input beneath Pip");
      if (inspect().topic !== 5) {
        demonstrated = true;
        break;
      }
    }
    assert(demonstrated && !shown("guide-continue"), "Using the lever left its dialog open");
    await until(async () => {
      const seen = await evaluate(saveRecord("local.guide.seen", directory));
      return seen && (parseInt(seen.slice(-8), 16) & 32) !== 0;
    }, "Demonstrated lever lesson was not saved");
    clear();
    await command("Page.reload");
    await page("title");
    await button("levels");
    await card(7);
    await button("level-7");
    await playing(7);
    assert.equal(inspect().topic, -1, "Completed lever advice returned after reload");
    console.log(
      "Pip art, exact checkpoints, lever auto-completion/reload; selector focus 74, 1 and 2 in portrait and landscape"
    );
  },
  {
    asset: (path, response) => {
      if (path !== "/fixture-install") {
        return false;
      }
      response
        .writeHead(200, { "Content-Type": "text/html" })
        .end("<!doctype html><title>fixture</title>");
      return true;
    }
  }
);
