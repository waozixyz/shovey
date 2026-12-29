import assert from "node:assert/strict";
import { readFile, writeFile } from "node:fs/promises";
import { setTimeout as delay } from "node:timers/promises";
import { saveRecord, temporaryAccount, withGame } from "./web_love_harness.mjs";

const root = process.env.WEB_PLAYER_PROBE;
const moto = process.env.SHOVEY_MOTO_WEB === "1";
if (moto) assert(!process.env.SHOVEY_RESULTS_CAPTURE && !process.env.SHOVEY_LEVELS_CAPTURE);
assert(root, "Run sh tests/run_web_player_probe.sh web_level_results_test");
const source = new URL("../levels/approved.json", import.meta.url);
const bytes = await readFile(source);
const route = JSON.parse(bytes).levels[0].solution;
assert.equal(route.length, 51);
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
    page,
    gameButton,
    swipe,
    key,
    inspect,
    clear
  }) => {
    if (!moto) {
      await command("Network.enable");
      await command("Network.setBlockedURLs", { urls: ["https://*"] });
    }
    const levels = async () => {
      await page("title");
      await gameButton("levels");
      await page("levels");
      assert(!inspect().art.some((asset) => asset.endsWith("/coins.png")));
    };
    const levelStars = (level) => {
      const frame = inspect();
      const tile = frame.targets.find(({ id }) => id === `level-${level}`);
      assert(tile, `Level ${level} is not visible`);
      return frame.stars.filter(({ x, y }) =>
        x > tile.rawX && x < tile.rawX + tile.rawW &&
        y > tile.rawY && y < tile.rawY + tile.rawH
      ).map(({ earned }) => earned);
    };
    const play = (level) =>
      until(
        () => inspect()?.page === "play" && inspect().level === level && inspect().grid,
        `Missing level ${level}`
      );
    const open = async () => {
      await command("Page.navigate", { url: origin + "/?test-preloads=1" });
      await page("title");
      assert(
        inspect().preloads > 0,
        "Current player did not verify its compiled asset inventory"
      );
      const directory = inspect().saveRoot;
      assert(directory.endsWith("/love/arcade.shovey"), directory);
      return directory;
    };
    let refusal;
    const pendingProfile = Boolean(process.env.WEB_PENDING_PROFILE);
    if (pendingProfile) {
      refusal = await command("Page.addScriptToEvaluateOnNewDocument", { source: `
        window.waitingForProfile = false;
        const open = IDBFactory.prototype.open;
        IDBFactory.prototype.open = function(name, ...args) {
          if (name !== "ziran-documents") return open.call(this, name, ...args);
          window.waitingForProfile = true;
          return new EventTarget();
        };` });
    } else if (process.env.WEB_REFUSE_TEMPORARY) {
      refusal = await command("Page.addScriptToEvaluateOnNewDocument", { source: `
        window.refusedKeys = 0;
        const put = IDBObjectStore.prototype.put;
        IDBObjectStore.prototype.put = function(row, ...args) {
          const request = put.call(this, row, ...args);
          if (this.transaction.db.name === "ziran-documents" && row?.name === "account-temporary.json") {
            this.transaction.addEventListener("abort", () => window.refusedKeys++);
            this.transaction.abort();
          }
          return request;
        };` });
    }
    const directory = await open();
    if (moto) {
      console.log("Moto web title", inspect().w, inspect().h, "verified assets", inspect().preloads);
      // Reload the actual game without hashing the entire asset pack again.
      await evaluate("history.replaceState(null, '', '/')");
    }
    if (process.env.WEB_RESULTS_STARTUP_ONLY) {
      assert(inspect().targets.some(({ id }) => id === "Play"));
      console.log("Current browser player initialized and drew its first cover");
      return;
    }
    const guest = pendingProfile || Boolean(process.env.WEB_REFUSE_TEMPORARY);
    if (pendingProfile) {
      assert(await evaluate("window.waitingForProfile"), "Profile database was not requested");
    } else if (guest) {
      await until(() => evaluate("window.refusedKeys > 0"), "No temporary key write was refused");
      assert.equal(await evaluate(temporaryAccount), "");
    }
    const owner = guest ? "" : await until(() => evaluate(temporaryAccount), "Missing temporary account");
    const scope = guest ? "guest" : `account.${owner}`;
    await until(
      () => evaluate(saveRecord(`earned.shovey.classic.${scope}.v1`, directory)),
      "The campaign did not bind to local storage"
    );
    const book = "assets/shovey/shop/book.png";
    const back = "assets/shovey/controls/back.png";
    await gameButton(book);
    const journal = await page("collectibles");
    assert(journal.labels.includes("Journal") && journal.labels.includes("0 / 16"));
    assert.equal(journal.labels.filter((label) => label === "?").length, 16);
    assert(
      !journal.labels.includes("Lucky pebble") && !journal.labels.includes("Rusty key")
    );
    assert(!journal.art.some((asset) => asset.includes("/collectibles/")));
    await gameButton(back);
    await page("title");
    await gameButton("missions");
    const rewards = await page("rewards");
    for (const label of [
      "Missions",
      "Log-in",
      "Meadow",
      "20",
      "25",
      "30",
      "35",
      "40",
      "50",
      "100"
    ]) {
      assert(rewards.labels.includes(label), label);
    }
    const chests = (frame) => frame.art.filter((path) => path.includes("/chest-"));
    const closed = "assets/shovey/shop/chest-closed.png";
    const opened = "assets/shovey/shop/chest-open.png";
    assert.deepEqual(chests(rewards), Array(7).fill(closed));
    assert(rewards.art.includes("assets/shovey/controls/hint.png"));
    assert(rewards.art.includes("assets/shovey/sprites/skin-8-player-down.png"));
    for (let day = 1; day <= 7; day++) {
      assert(rewards.labels.includes(`Day ${day}`));
    }
    assert.equal(rewards.targets.filter(({ id }) => id === "Claim").length, 1);
    await gameButton("Claim");
    await until(
      () =>
        inspect()?.labels.includes("Claimed") &&
        !inspect().targets.some(({ id }) => id === "Claim"),
      "Daily reward did not become claimed"
    );
    const chestRecord = saveRecord(
      `earned.shovey.daily-chest.${scope}.v1`,
      directory
    );
    const claimed = await until(
      () => evaluate(chestRecord),
      "Daily reward was not stored"
    );
    clear();
    await command("Page.reload");
    await page("title");
    if (pendingProfile) assert(await evaluate("window.waitingForProfile"));
    else assert.equal(await evaluate(temporaryAccount), owner);
    assert.equal(await evaluate(chestRecord), claimed);
    await gameButton("missions");
    const reopened = await page("rewards");
    assert.deepEqual(chests(reopened), [opened, ...Array(6).fill(closed)]);
    assert(
      reopened.labels.includes("Claimed") &&
        !reopened.targets.some(({ id }) => id === "Claim")
    );
    await gameButton(back);
    await page("title");
    await levels();
    assert.deepEqual(levelStars(1), [false, false, false]);
    await gameButton("level-1");
    await play(1);
    if (inspect().targets.some(({ id }) => id === "Not now")) {
      await gameButton("Not now");
    }
    await gameButton("Swipe and tap");
    await gameButton("guide-continue");
    let moves = 0;
    for (const direction of route) {
      const grid = inspect().grid;
      const index = (Number(direction) + (grid.wide ? 3 : 0)) % 4;
      if (moto) {
        const x = grid.x + grid.w / 2, y = grid.y + grid.h / 2;
        const [dx, dy] = [[-1, 0], [0, -1], [1, 0], [0, 1]][index];
        const distance = Math.min(grid.w, grid.h) / 5;
        await swipe(x, y, dx * distance, dy * distance);
      } else await key(...arrows[index]);
      moves++;
      await until(
        () => {
          assert(inspect().moves <= moves, `Extra movement on input ${moves}`);
          return inspect().moves === moves;
        },
        `Authored route failed at move ${moves}`
      );
      // The save follows the picture of the step.
      await until(
        () => {
          const { campaign } = inspect(), start = campaign.indexOf("P");
          return start > 0 && parseInt(campaign.slice(start + 12, start + 20), 16) === moves;
        },
        `Move ${moves} was not saved`
      );
    }
    for (const label of ["Level 1 complete", "Score", "1000", "/ 1000"]) {
      await until(() => inspect()?.labels.includes(label), `Missing result ${label}`);
    }
    await delay(1800);
    assert(inspect().labels.includes("Level 1 complete"));
    assert(!inspect().labels.some((label) => /Moves|[★☆]/u.test(label)));
    if (process.env.SHOVEY_RESULTS_CAPTURE) {
      const image = await command("Page.captureScreenshot", { format: "png" });
      await writeFile(
        process.env.SHOVEY_RESULTS_CAPTURE,
        Buffer.from(image.data, "base64")
      );
    }
    const keys = `(async () => await new Promise((resolve, reject) => {
    const request = indexedDB.open('/ziran-save');
    request.onerror = () => reject(request.error);
    request.onsuccess = () => {
      const db = request.result;
      const query = db.transaction('FILE_DATA').objectStore('FILE_DATA').getAllKeys();
      query.onerror = () => { db.close(); reject(query.error); };
      query.onsuccess = () => {
        db.close();
        resolve(query.result.map(String).filter(key => key.startsWith(${JSON.stringify(directory + "/local.result.")}) && key.endsWith('.1')));
      };
    };
  }))()`;
    const records = await until(async () => {
      const value = await evaluate(keys);
      return value.length && value;
    }, "The scoped result did not reach IndexedDB");
    assert.equal(records.length, 1);
    const record = saveRecord(records[0].split("/").at(-1), directory);
    const saved = await evaluate(record);
    assert.deepEqual(
      { ...JSON.parse(saved), board: undefined },
      {
        pack: "shovey.classic",
        owner,
        level: 1,
        moves: 51,
        board: undefined
      }
    );
    assert(Number.isInteger(JSON.parse(saved).board));
    await gameButton("Next");
    await play(2);
    assert(!inspect().labels.includes("Level 1 complete"));
    await gameButton("assets/shovey/controls/back.png");
    await page("levels");
    assert(inspect().targets.some(({ id }) => id === "level-2"));
    assert.deepEqual(levelStars(1), [true, true, true]);
    assert.deepEqual(levelStars(2), [false, false, false]);
    await gameButton("back");
    await page("title");
    clear();
    await command("Page.reload");
    await page("title");
    assert.equal(await evaluate(record), saved);
    await levels();
    assert.deepEqual(levelStars(1), [true, true, true]);
    if (process.env.SHOVEY_LEVELS_CAPTURE) {
      const image = await command("Page.captureScreenshot", { format: "png" });
      await writeFile(process.env.SHOVEY_LEVELS_CAPTURE, Buffer.from(image.data, "base64"));
    }
    await gameButton("level-2");
    await play(2);
    if (guest) {
      await command("Page.removeScriptToEvaluateOnNewDocument", { identifier: refusal.identifier });
      clear();
      await command("Page.reload");
      await page("title");
      const adopted = await until(() => evaluate(temporaryAccount), "Temporary profile did not recover");
      const marker = saveRecord("earned.shovey.guest-adopted.v1", directory);
      await until(async () => (await evaluate(marker)) === adopted, "Guest adoption did not finish");
      assert.equal(await evaluate(record), saved);
      const adoptedKeys = await until(async () => {
        const found = await evaluate(keys);
        return found.length === 2 && found;
      }, "The adopted result was not saved");
      const result = adoptedKeys.find((key) => key !== records[0]);
      const adoptedResult = saveRecord(result.split("/").at(-1), directory);
      const adoptedChest = saveRecord(`earned.shovey.daily-chest.account.${adopted}.v1`, directory);
      const progress = saveRecord(`earned.shovey.classic.account.${adopted}.v1`, directory);
      const transfer = saveRecord(`earned.shovey.wallet-transfer.${adopted}.v1`, directory);
      // Check the destination itself. A guest checkpoint can also unlock Level 2
      // and an in-memory claim can look correct until the next cold start.
      const checkAdoption = async () => {
        assert.equal(await evaluate(temporaryAccount), adopted);
        assert.equal(await evaluate(marker), adopted);
        assert.deepEqual(await evaluate(keys), adoptedKeys);
        assert.equal(await evaluate(record), saved);
        assert.deepEqual(JSON.parse(await evaluate(adoptedResult)), { ...JSON.parse(saved), owner: adopted });
        assert.equal(JSON.parse(await evaluate(progress)).earned.completed, "1");
        assert.equal(await evaluate(adoptedChest), claimed);
        assert.equal(await evaluate(chestRecord), null);
        assert.equal(await evaluate(transfer), null);
        await gameButton("missions");
        const inherited = await page("rewards");
        assert.deepEqual(chests(inherited), [opened, ...Array(6).fill(closed)]);
        assert(inherited.labels.includes("Claimed") && !inherited.targets.some(({ id }) => id === "Claim"));
        await gameButton(back);
        await levels();
        assert.deepEqual(levelStars(1), [true, true, true]);
        await gameButton("level-2");
        await play(2);
      };
      await checkAdoption();
      clear();
      await command("Page.reload");
      await page("title");
      await checkAdoption();
      console.log("First temporary profile retained the guest result, unlock and single chest claim through another reload");
    }
    assert.deepEqual(await readFile(source), bytes);
    console.log(
      "Shovey web Journal, Log-in missions, single durable claim across reload, 51 exact checkpoints, three stars, 1000 points, explicit Next, map Back to title and scoped reload passed"
    );
  },
  { width: 400, height: 800, moto }
);
