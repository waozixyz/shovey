// Time every browser frame while Classic is played by touch on the Moto.
//
//   flock -w 600 ~/.cache/harmony/moto.lock \
//     node tools/bench/web-frames.mjs SITE LEVEL SAVE [RESULTS.json [RUN]]
//
// WEB_FRAMES_DESKTOP=1 uses headless Chromium. Add WEB_FRAMES_TOUCH=1 to
// exercise the swipe path in that browser instead of sending arrow keys.
// SITE is a packaged web player. SAVE comes from
// `tests/guide_test.sh --fixture LEVEL`. WEB_FRAMES_PROFILE=FILE also writes a
// CPU profile; its overhead makes that run's times unusable as results.
// RESULTS.json keeps every run by name, with each frame's gap. RUN is the current
// commit unless you name it. Another level joins the same run.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFile, writeFile } from "node:fs/promises";
import { setTimeout as delay } from "node:timers/promises";
import { join } from "node:path";
import { decodePng } from "../../tests/screen_picture.mjs";
import { saveRecord, withGame } from "../../tests/web_love_harness.mjs";

const [root, level, saveFile, output, runName] = process.argv.slice(2);
assert(root && level && saveFile, "Usage: web-frames.mjs SITE LEVEL SAVE [RESULTS.json [RUN]]");
const desktop = process.env.WEB_FRAMES_DESKTOP === "1";
const touch = !desktop || process.env.WEB_FRAMES_TOUCH === "1";
const profileFile = process.env.WEB_FRAMES_PROFILE;
const moves = Number(process.env.WEB_FRAMES_MOVES || 40);
// The time from one step to the next, like a person who plays.
const pace = Number(process.env.WEB_FRAMES_PACE || 450);
const save = (await readFile(saveFile, "utf8")).trim();
assert.match(save, /^C6/);
const levels = JSON.parse(await readFile(new URL("../../levels/approved.json", import.meta.url))).levels;
const route = levels[level - 1].solution.slice(0, moves).replace(/[^0-3].*$/, "");
assert(route.length, "The route does not start with a move");
// A whole solution also shows the win, the result and the way to the next level.
const wins = route.length === levels[level - 1].solution.length;

// Runs before the page's own scripts and wraps the game's frame callback.
const recorder = `(() => {
  const request = window.requestAnimationFrame.bind(window);
  const state = window.__frames = { at: [], work: [], on: false, last: 0 };
  window.requestAnimationFrame = (callback) => request((now) => {
    const start = performance.now();
    try { callback(now); } finally {
      if (state.on) {
        // Several callbacks can share one refresh.
        if (state.at.at(-1) === now) state.work[state.work.length - 1] += performance.now() - start;
        else { state.at.push(now); state.work.push(performance.now() - start); }
      }
    }
  });
})()`;

const rank = (sorted, part) => sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * part))];
const round = (value) => Math.round(value * 100) / 100;
function summary({ at, work }, refresh) {
  const gaps = at.slice(1).map((time, index) => time - at[index]);
  const sorted = [...gaps].sort((a, b) => a - b);
  const busy = [...work].sort((a, b) => a - b);
  const missed = gaps.reduce((total, gap) => total + Math.max(0, Math.round(gap / refresh) - 1), 0);
  return {
    frames: gaps.length, missed, late: gaps.filter((gap) => gap > refresh * 1.5).length,
    interval: { p50: round(rank(sorted, 0.5)), p95: round(rank(sorted, 0.95)), p99: round(rank(sorted, 0.99)), worst: round(sorted.at(-1)) },
    work: { p50: round(rank(busy, 0.5)), p95: round(rank(busy, 0.95)), p99: round(rank(busy, 0.99)), worst: round(busy.at(-1)) }
  };
}

async function saveResults(report) {
  const stored = await readFile(output, "utf8").catch((error) => {
    if (error.code !== "ENOENT") throw error;
    return "{}";
  });
  const results = JSON.parse(stored);
  const commit = execFileSync("git", ["rev-parse", "--short", "HEAD"], { encoding: "utf8" }).trim();
  const site = JSON.parse(await readFile(join(root, "build.json"), "utf8").catch(() => "{}"));
  const run = (results[runName || commit] ||= {});
  Object.assign(run, { commit, runtime: site.runtime_sha256, measured: new Date().toISOString(), refresh_ms: report.refresh });
  const level = (run["level_" + report.level] = {
    load_ms: report.loaded, input: touch ? "swipe" : "keyboard", guide_after: report.guideAfter,
    before: report.before, win_state: report.winState, after: report.after
  });
  for (const [name, { frames, missed, interval, raw }] of Object.entries(report.phases)) {
    level[name] = {
      frames, missed, p95_ms: interval.p95, p99_ms: interval.p99, worst_ms: interval.worst,
      gaps_ms: raw.at.slice(1).map((time, index) => Math.round((time - raw.at[index]) * 10) / 10)
    };
  }
  // One line for each list of gaps.
  const text = JSON.stringify(results, null, 2).replace(/\[\s+([\d.,\s]+?)\s+\]/g, (_, gaps) => "[" + gaps.replace(/\s+/g, "") + "]");
  assert.deepEqual(JSON.parse(text), JSON.parse(JSON.stringify(results)));
  await writeFile(output, text + "\n");
}

const settings = {
  width: 480, height: 820, moto: !desktop,
  asset: async (path, response) => {
    if (path === "/seed") { response.writeHead(200, { "Content-Type": "text/html" }).end("<!doctype html><body style='background:#10192f'>"); return true; }
    if (path !== "/" && path !== "/index.html") return false;
    if (!(await readFile(join(root, "build.json")).catch(() => null))) return false;
    const page = (await readFile(join(root, "index.html"), "utf8"))
      .replace('<base href="https://shovey.xyz/">', '<base href="./">')
      .replace('const runtimeOrigin = "https://shovey.xyz/";', 'const runtimeOrigin = "";');
    response.writeHead(200, { "Content-Type": "text/html; charset=utf-8" }).end(page);
    return true;
  }
};

await withGame(root, async ({ origin, command, evaluate, until, click, swipe, key, onEvent }) => {
  onEvent(({ method, params }) => {
    const line = method === "Runtime.consoleAPICalled" ? params.args.map((argument) => argument.value).join(" ").trim() : "";
    if (line.startsWith("parts")) console.log(line);
  });
  if (desktop && touch) await command("Emulation.setTouchEmulationEnabled", { enabled: true });
  if (desktop) await command("Page.navigate", { url: origin + "/seed" });
  // Emscripten's file store: a version 21 database with one file per record.
  await evaluate(`new Promise((done, fail) => {
    const open = indexedDB.open('/ziran-save', 21);
    open.onupgradeneeded = () => {
      const store = open.result.createObjectStore('FILE_DATA');
      store.createIndex('timestamp', 'timestamp', { unique: false });
    };
    open.onerror = () => fail(open.error);
    open.onsuccess = () => {
      const db = open.result, change = db.transaction('FILE_DATA', 'readwrite');
      const store = change.objectStore('FILE_DATA'), timestamp = new Date();
      for (const path of ['/ziran-save/love', '/ziran-save/love/arcade.shovey'])
        store.put({ timestamp, mode: 16895 }, path);
      for (const [name, text] of ${JSON.stringify([["local.campaign", save], ["level-updates", "off"], ["controls", "off"]])})
        store.put({ timestamp, mode: 33206, contents: new TextEncoder().encode(text) }, '/ziran-save/love/arcade.shovey/' + name);
      change.oncomplete = () => { db.close(); done(true); };
      change.onerror = () => fail(change.error);
    };
  })`);
  await command("Page.addScriptToEvaluateOnNewDocument", { source: recorder });
  await command("Page.navigate", { url: origin + "/?play" });
  await until(() => evaluate("(!document.querySelector('#loading') || !!document.querySelector('#loading.done')) && document.querySelector('#ziran-love-canvas')?.width > 0"), "Shovey did not load");
  const canvas = await evaluate("document.getElementById('ziran-love-canvas').getBoundingClientRect().toJSON()");
  const middle = [canvas.left + canvas.width / 2, canvas.top + canvas.height / 2];
  const bottom = Math.min(68, canvas.height * (canvas.height > canvas.width ? 0.085 : 0.045));
  const play = [canvas.left + canvas.width / 2 + 36, canvas.top + canvas.height - bottom - 32];
  // Only the title has the yellow Play button in this place.
  const onTitle = async () => {
    // The whole page: a cropped screenshot shows its crop on the phone's screen.
    const { data } = await command("Page.captureScreenshot", { format: "png" });
    const shot = decodePng(Buffer.from(data, "base64")), scale = shot.width / (await evaluate("innerWidth"));
    const rgb = shot.at(Math.round((play[0] + 1) * scale), Math.round((play[1] - 20) * scale));
    return rgb >> 16 > 235 && ((rgb >> 8) & 255) > 175 && (rgb & 255) < 120;
  };
  const picture = async () => {
    if (process.env.WEB_FRAMES_PICTURE)
      await writeFile(process.env.WEB_FRAMES_PICTURE, Buffer.from((await command("Page.captureScreenshot", { format: "png" })).data, "base64"));
  };
  await delay(3000);
  await until(onTitle, "The title did not open").catch(async (error) => { await picture(); throw error; });
  const state = async () => {
    const value = await evaluate(saveRecord("local.campaign"));
    const board = value.slice(1006);
    return {
      level: parseInt(board.slice(2, 4), 16), cell: parseInt(board.slice(4, 6), 16),
      moves: parseInt(board.slice(12, 20), 16), won: board.slice(28, 30) === "01"
    };
  };
  // The Moto's display shows a picture every 17.32 ms, measured while idle.
  const refresh = desktop ? 1000 / 60 : 17.32;
  const report = { level: Number(level), refresh, canvas: await evaluate("[document.getElementById('ziran-love-canvas').width, document.getElementById('ziran-love-canvas').height, devicePixelRatio]"), phases: {} };
  const phase = async (name, run) => {
    if (profileFile) { await command("Profiler.enable"); await command("Profiler.setSamplingInterval", { interval: 500 }); await command("Profiler.start"); }
    await evaluate("(__frames.at = [], __frames.work = [], __frames.on = true)");
    await run();
    const frames = await evaluate("(__frames.on = false, { at: __frames.at, work: __frames.work })");
    if (profileFile) await writeFile(`${profileFile}-${name}.cpuprofile`, JSON.stringify((await command("Profiler.stop")).profile));
    report.phases[name] = summary(frames, refresh);
    report.phases[name].raw = frames;
    console.log(name, JSON.stringify(report.phases[name], (k, v) => (k === "raw" ? undefined : v)));
  };
  report.loaded = Math.round(await evaluate("performance.now()"));
  console.log("loaded after", report.loaded, "ms");
  await delay(3000);
  await phase("title", () => delay(4000));
  await phase("opening", async () => { await click(...play); await delay(1500); });
  await until(async () => {
    if (!(await onTitle())) return true;
    await click(...play);
    await delay(1200);
    return !(await onTitle());
  }, "Play did not open the board");
  await delay(2000);
  // Close opening advice first. A tap can also walk one step.
  for (let i = 0; i < 3; i++) { await click(...middle); await delay(700); }
  if ((await state()).moves) {
    // Restart, third from the right in the toolbar, so the route fits the board.
    await click(canvas.left + canvas.width - 118, canvas.top + 22);
    await delay(1500);
  }
  const before = await state();
  await picture();
  assert.equal(before.level, Number(level), "The fixture opened the wrong level");
  assert.equal(before.moves, 0, "The board did not start fresh");
  await phase("idle", () => delay(4000));
  const step = async (direction) => {
    const distance = canvas.width / 5;
    const [dx, dy] = [[-1, 0], [0, -1], [1, 0], [0, 1]][Number(direction)];
    if (!touch) await key(["ArrowLeft", "ArrowUp", "ArrowRight", "ArrowDown"][direction], 37 + Number(direction));
    else await swipe(...middle, dx * distance, dy * distance);
  };
  await phase("moves", async () => {
    const steps = wins ? route.slice(0, -1) : route;
    for (let i = 0; i < steps.length; i++) {
      await step(steps[i]);
      await delay(pace);
      // Level 3 first reaches the door lesson at cell 151, after move 51.
      // Dismiss the card before it consumes the remaining swipes.
      if (Number(level) === 3 && i + 1 === 51) {
        await click(...middle);
        report.guideAfter = i + 1;
        await delay(pace);
      }
    }
    await delay(500);
  });
  // Next, in the middle of the button row of the result card.
  const compact = canvas.height < 540, coins = Number(level) % 3 === 0;
  const panel = compact ? (coins ? 320 : 286) : (coins ? 410 : 374);
  const nextButton = [middle[0], canvas.top + Math.max(16, (canvas.height - panel) / 2) + panel - (compact ? 41 : 51)];
  if (wins) {
    await phase("win", async () => { await step(route.at(-1)); await delay(5000); });
    const saved = await state();
    report.winState = saved;
    assert(saved.won && saved.level === Number(level),
      `Level ${level} did not finish after ${route.length} inputs, saved ${JSON.stringify(saved)}`);
  }
  if (wins && Number(level) === 175) {
    // The result leads to the voyage home and the credits.
    await phase("finale", async () => { await click(...nextButton); await delay(26000); });
    await picture();
  }
  else if (wins) {
    await phase("next", async () => { await click(...nextButton); await delay(2500); });
  }
  else await phase("repeat", async () => {
    for (let i = 0; i < 12; i++) { await step("0213"[i % 4]); await delay(pace); }
    await delay(300);
  });
  await delay(1500);
  report.before = before;
  report.after = await state();
  if (wins && Number(level) < 175) assert.equal(report.after.level, Number(level) + 1, "Next did not advance");
  console.log("state", JSON.stringify([before, report.after]), "sent", route.length);
  if (output) await saveResults(report);
}, settings);
