import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { saveRecord, withGame } from "./web_love_harness.mjs";

const root = process.env.WEB_PLAYER_PROBE;
assert(root, "Run sh tests/run_web_player_probe.sh web_live_campaign_test");
const approved = JSON.parse(
  await readFile(
    process.env.WEB_TEST_CAMPAIGN ||
      new URL("../levels/approved.json", import.meta.url),
    "utf8"
  )
);
const builtIn = approved.levels.length;
const longer = structuredClone(approved);
longer.levels.push({ ...structuredClone(approved.levels[0]), number: builtIn + 1 });
const broken = structuredClone(longer);
broken.levels[builtIn].solution = "0";
const older = structuredClone(approved);
older.levels.pop();

await withGame(
  root,
  async ({
    origin,
    command,
    evaluate,
    until,
    click,
    inspect,
    page,
    clear,
    onEvent
  }) => {
    const publication = "435c51fbedc3c928f54124560b46116a";
    const url = `https://api.waozi.xyz/api/v1/publications/${publication}`;
    let document = longer,
      served = 0;
    const replies = [];
    onEvent(({ method, params }) => {
      if (method !== "Fetch.requestPaused") {
        return;
      }
      assert.equal(params.request.url, url);
      served++;
      const body = document
        ? JSON.stringify({
            publication: {
              id: publication,
              format: "shovey-campaign-1",
              title: "Shovey Classic",
              levels: document.levels.length,
              visibility: "public"
            },
            document
          })
        : "{}";
      replies.push(
        command("Fetch.fulfillRequest", {
          requestId: params.requestId,
          responseCode: document ? 200 : 503,
          body: Buffer.from(body).toString("base64"),
          responseHeaders: [
            { name: "Content-Type", value: "application/json" },
            { name: "Access-Control-Allow-Origin", value: "*" }
          ]
        })
      );
    });
    await command("Fetch.enable", { patterns: [{ urlPattern: url }] });

    const button = async (id) => {
      const target = await until(
        () => inspect()?.targets.find((item) => item.id === id && item.visible),
        `Missing ${id}`
      );
      await click(target.x + target.w / 2, target.y + target.h / 2);
    };
    const endOfSelector = async (count) => {
      await button("levels");
      await page("levels");
      await command("Input.dispatchMouseEvent", {
        type: "mouseWheel",
        x: 195,
        y: 380,
        deltaX: 0,
        deltaY: 100000
      });
      const last = await until(
        () => inspect()?.labels.includes(String(count)) && inspect(),
        `Last level ${count} never appeared`
      );
      const visibleNumbers = last.labels
        .filter((label) => /^\d+$/.test(label))
        .map(Number);
      assert.equal(Math.max(...visibleNumbers), count);
      await button("back");
      await page("title");
    };

    await command("Page.navigate", { url: origin + "/" });
    assert.equal((await page("title")).count, builtIn);
    assert.equal(served, 0, "Campaign updates require a choice");
    await button("Play");
    await button("Not now");
    await button("Swipe and tap");
    await button("guide-continue");
    await button("assets/shovey/shop/settings.png");
    await button("Download");
    await button("close-settings");
    await button("assets/shovey/controls/back.png");
    await until(
      () => inspect()?.campaignReady && inspect().count === builtIn + 1,
      "Winning publication was not applied",
      60000
    );
    await endOfSelector(builtIn + 1);
    assert(served > 0);
    assert.equal(await evaluate(saveRecord("level-updates")), "on");
    const cached = await evaluate(saveRecord("live-campaign-0"));
    assert(cached.startsWith(`L2${(builtIn + 1).toString(16).padStart(3, "0")}`));
    assert.match(await evaluate(saveRecord("live-campaign-mark")), /^\d+$/);

    const reload = async (next) => {
      document = next;
      const previous = served;
      clear();
      await command("Page.reload");
      await until(
        () => served > previous && inspect()?.campaignReady,
        "Publication request did not finish",
        60000
      );
    };
    await reload(null);
    assert.equal(inspect().count, builtIn + 1);
    await endOfSelector(builtIn + 1);
    assert.equal(await evaluate(saveRecord("live-campaign-0")), cached);

    await evaluate(`new Promise((resolve, reject) => {
    const request = indexedDB.open('/ziran-save');
    request.onerror = () => reject(request.error);
    request.onsuccess = () => {
      const db = request.result, tx = db.transaction('FILE_DATA', 'readwrite');
      const store = tx.objectStore('FILE_DATA');
      const keys = store.openKeyCursor();
      keys.onsuccess = () => {
        const cursor = keys.result;
        if (!cursor) return;
        if (cursor.key.startsWith('/ziran-save/love/arcade.shovey/live-campaign-')) store.delete(cursor.primaryKey);
        cursor.continue();
      };
      tx.oncomplete = () => { db.close(); resolve(); };
      tx.onerror = () => { db.close(); reject(tx.error); };
    };
  })`);
    for (const next of [broken, older]) {
      await reload(next);
      assert.equal(inspect().count, builtIn);
      await endOfSelector(builtIn);
    }
    await Promise.all(replies);
    console.log(
      `Live campaign: ${builtIn + 1} proved levels, exact offline reload, losing route and shorter publication refused`
    );
  },
  { width: 390, height: 844 }
);
