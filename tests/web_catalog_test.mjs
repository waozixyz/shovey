import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { withGame } from "./web_love_harness.mjs";

const root = process.env.WEB_PLAYER_PROBE;
const { levels } = JSON.parse(await readFile(new URL("../levels/approved.json", import.meta.url)));
await withGame(root, async ({ origin, command, until, page, gameButton, inspect, clear, resize }) => {
  await command("Network.enable");
  await command("Network.setBlockedURLs", { urls: ["https://*"] });
  const open = async (query) => {
    clear();
    await command("Page.navigate", { url: origin + "/" + query });
    await page("title");
    assert.equal(inspect().count, levels.length);
  };
  await open("?test-catalog=1");
  await gameButton("Play");
  for (const id of ["Not now", "Swipe and tap", "guide-continue", "assets/shovey/controls/back.png"]) {
    await gameButton(id);
  }
  await page("title");
  for (const [width, height] of [[390, 844], [844, 390]]) {
    await resize(width, height);
    await page("title");
    await gameButton("levels");
    await until(() => inspect()?.checkedLevels === levels.length && inspect().page === "levels",
      "Not all boards opened and restored", 180000);
    console.log(`Browser ${width}x${height} opened and restored ${levels.length} boards`);
    await open("");
    await gameButton("levels");
    await gameButton(`level-${levels.length}`);
    await page("play");
    assert.equal(inspect().level, levels.length);
    await open("?test-catalog=1");
  }
});
