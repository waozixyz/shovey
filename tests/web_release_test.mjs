// Exercise the current site package against real Chromium storage and input.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { decodePng } from "./screen_picture.mjs";
import { saveRecord, temporaryAccount, withGame } from "./web_love_harness.mjs";

const deployed = process.env.SHOVEY_TEST_URL;
const moto = process.env.SHOVEY_MOTO_WEB === "1";
const root =
  process.argv[2] || fileURLToPath(new URL("../build/web-site/", import.meta.url));
const poisoned = [];
let damage;

// The check of the published site opens that site and says so here.
const settings = { width: 720, height: 1280, live: deployed !== undefined, moto };
if (!deployed) {
  settings.asset = async (path, response) => {
    if (damage && path === damage.path) {
      damage.requests++;
      response
        .writeHead(damage.status, { "Content-Type": damage.type })
        .end(damage.body);
      return true;
    }
    if (path === "/index.js" || path === "/runtime.js") {
      poisoned.push(path);
      response.writeHead(200, {
        "Content-Type": "text/javascript",
        "Cache-Control": "public, max-age=14400"
      });
      response.end('throw Error("Stale cached Shovey runtime")');
      return true;
    }
    if (path === "/" || path === "/index.html" || path === "/missing-package.zx") {
      const page = (await readFile(join(root, "index.html"), "utf8"))
        .replace('<base href="https://shovey.xyz/">', '<base href="./">')
        .replace(
          'const runtimeOrigin = "https://shovey.xyz/";',
          'const runtimeOrigin = "";'
        );
      response.writeHead(200, { "Content-Type": "text/html; charset=utf-8" }).end(page);
      return true;
    }
    return false;
  };
}

await withGame(
  root,
  async ({ origin, command, evaluate, until, click, swipe, key, missing }) => {
    const target = new URL(deployed || origin + "/");
    // The published game would sign up an account on the live server at every check.
    if (!moto) {
      await command("Network.enable");
      await command("Network.setBlockedURLs", { urls: ["https://api.waozi.xyz/*"] });
    }
    const navigate = await command("Page.navigate", { url: target.href });
    assert(!navigate.errorText, navigate.errorText);
    if (!target.search) {
      const link = `Array.from(document.querySelectorAll('#landing a[href="?play"]')).find(link => link.getClientRects().length)`;
      await until(() => evaluate(`!!(${link})`), "Landing Play link is missing");
      assert(
        await evaluate(
          `Array.from(document.styleSheets).some(sheet => { try { return sheet.cssRules.length > 0; } catch { return false; } })`
        )
      );
      assert(
        await evaluate(
          `!document.querySelector('#ziran-love-canvas') && !performance.getEntriesByType('resource').some(({name}) => new URL(name).pathname.startsWith('/runtime-'))`
        )
      );
      if (moto) {
        const button = await evaluate(`(${link}).getBoundingClientRect().toJSON()`);
        await click(button.left + button.width / 2, button.top + button.height / 2);
      } else {
        await evaluate(`(${link}).focus()`);
        await key("Enter", 13);
      }
      await until(
        () => evaluate(`location.search === '?play'`),
        "Landing Play could not open the game"
      );
    }
    await until(
      () =>
        evaluate(
          `!!document.querySelector('#loading.done') && document.querySelector('#ziran-love-canvas')?.width > 0`
        ),
      "Shovey did not load"
    );
    assert.equal(await evaluate("location.origin"), target.origin);
    assert(
      !(await evaluate(
        `document.getElementById('loading').classList.contains('error')`
      ))
    );
    const receipt = await evaluate(
      `fetch('/build.json', {cache:'no-store'}).then(response => response.json())`
    );
    const prefix = "runtime-" + receipt.runtime_sha256.slice(0, 24) + "-";
    assert.match(receipt.runtime_sha256, /^[a-f0-9]{64}$/);
    const runtime = await evaluate(
      `performance.getEntriesByType('resource').map(entry => new URL(entry.name).pathname.split('/').at(-1)).filter(name => name.startsWith('runtime-'))`
    );
    assert(runtime.includes(receipt.runtime_entry) && runtime.includes(receipt.image));
    assert(runtime.some((name) => name.endsWith(".wasm")));
    for (const name of runtime) {
      assert(name.startsWith(prefix));
      assert.match(
        (receipt.deployment_files ?? receipt.files)[name].sha256,
        /^[0-9a-f]{64}$/
      );
    }
    const signature = await evaluate(
      `fetch(${JSON.stringify(receipt.image)}).then(response => response.arrayBuffer()).then(bytes => new TextDecoder().decode(bytes.slice(0, 4)))`
    );
    assert.equal(signature, "ZX01");
    if (!deployed) {
      assert.deepEqual(poisoned, [], "A stale runtime URL was requested");
      const missingType = await evaluate(
        `fetch('/missing-package.zx').then(reply => reply.headers.get('Content-Type'))`
      );
      assert(
        missingType.startsWith("text/html"),
        "Fixture must imitate Pages for a missing asset"
      );
      assert.deepEqual(missing, []);
    }
    assert.notEqual(
      await evaluate(saveRecord("level-updates")),
      "on",
      "Level updates must stay opt-in"
    );
    const canvas = await evaluate(`(() => {
      const canvas = document.getElementById('ziran-love-canvas');
      return canvas.getBoundingClientRect().toJSON();
    })()`);
    const clickCanvas = (x, y) => click(canvas.left + x, canvas.top + y);
    const owner = await until(
      () => evaluate(temporaryAccount),
      "Missing temporary account"
    );
    await until(
      () => evaluate(saveRecord(`earned.shovey.classic.account.${owner}.v1`)),
      "The released game did not bind the temporary account save"
    );
    // Center of the 64 px Play button in game/ui/title.lua.
    const bottom = Math.min(68, canvas.height * (canvas.height > canvas.width ? 0.085 : 0.045));
    const playX = canvas.width / 2 + 36, playY = canvas.height - bottom - 32;
    // loadProgress binds the owner before the atlas, sounds and title art load.
    // On the phone let the remaining startup steps draw without capturing the screen.
    if (moto) {
      await evaluate(`new Promise(done => {
        let frames = 0;
        requestAnimationFrame(function frame() {
          if (++frames >= 12) done(true); else requestAnimationFrame(frame);
        });
      })`);
    } else await until(async () => {
      const { data } = await command("Page.captureScreenshot", {
        format: "png",
        clip: { x: canvas.left + playX, y: canvas.top + playY - 21, width: 4, height: 4, scale: 1 }
      });
      const rgb = decodePng(Buffer.from(data, "base64")).at(1, 1);
      return (rgb >> 16) > 235 && ((rgb >> 8) & 255) > 175 && (rgb & 255) < 120;
    }, "The title Play button was not presented");
    await clickCanvas(playX, playY);
    const checkpoint = async () => {
      const value = await evaluate(saveRecord("local.campaign"));
      if (!value || !/^C[56]/.test(value)) {
        return null;
      }
      const state = value.slice(1006);
      return {
        level: parseInt(state.slice(2, 4), 16),
        cell: parseInt(state.slice(4, 6), 16),
        moves: parseInt(state.slice(12, 20), 16),
        state
      };
    };
    const initial = await until(async () => {
      const value = await checkpoint();
      return value?.level === 1 && value;
    }, "Level 1 did not start");
    assert.equal(initial.moves, 0);
    assert(
      await evaluate("document.activeElement === document.getElementById('ziran-love-canvas')"),
      "Play focused a text field, which opens the soft keyboard on mobile"
    );
    // First launch asks about campaign updates before movement controls.
    const updatesWidth = Math.min(canvas.width - 24, 480);
    await clickCanvas(
      (canvas.width - updatesWidth) / 2 + 16 + (updatesWidth - 44) / 4,
      canvas.height / 2 + 48
    );
    await until(
      async () => (await evaluate(saveRecord("level-updates"))) === "off",
      "Not now was not saved"
    );
    const choiceWidth = Math.min(canvas.width - 24, 500);
    await clickCanvas(
      (canvas.width - choiceWidth) / 2 + 16 + (choiceWidth - 44) / 4,
      canvas.height / 2 - 12
    );
    await until(
      async () => (await evaluate(saveRecord("controls"))) === "off",
      "Swipe and tap was not saved"
    );
    assert.notEqual(await evaluate(saveRecord("level-updates")), "on");
    await clickCanvas(canvas.width / 2, canvas.height / 2);
    if (moto) {
      await swipe(canvas.left + canvas.width / 2, canvas.top + canvas.height / 2, -canvas.width / 5, 0);
    } else await key("ArrowLeft", 37);
    const after = await until(async () => {
      const value = await checkpoint();
      return value?.moves === 1 && value;
    }, "Left did not move Shovey");
    assert.equal(after.level, 1);
    for (const { state } of [initial, after]) {
      assert.match(state, /^P[123]01[0-9a-f]{2}/);
    }
    assert.equal(after.cell, initial.cell - 1);
    if (moto) {
      await command("Page.reload");
      await until(() => evaluate(`!!document.querySelector('#loading.done')`), "Game did not reload");
      await until(async () => (await evaluate(temporaryAccount)) === owner, "Offline profile did not reload");
      assert.deepEqual(await checkpoint(), after);
      assert.deepEqual(missing, []);
      console.log("Moto package passed landing, Play, ZX01, touch controls, first swipe and exact reload");
      return;
    }
    const frames = evaluate(
      `new Promise(done => { let count = 0, start = performance.now(); function frame(now) { if (++count && now - start < 3000) requestAnimationFrame(frame); else done(count); } requestAnimationFrame(frame); })`
    );
    // Input and the frame observer run concurrently in the browser.
    await delay(200);
    for (let index = 0; index < 10; index++) {
      await key(index % 2 ? "ArrowLeft" : "ArrowRight", index % 2 ? 37 : 39);
      await delay(155);
    }
    const frameCount = await frames;
    // Resize the running board across density and orientation changes, then restore it.
    for (const [width, height, scale, bw, bh] of [
      [390, 844, 2, 372, 620], [844, 390, 2, 540, 324],
      [392, 788, 2.75, 372, 620], [788, 392, 2.75, 540, 324],
      [720, 1280, 1, 696, 1160]
    ]) {
      await command("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: scale, mobile: false });
      await until(async () => {
        const { data } = await command("Page.captureScreenshot", { format: "png" });
        const picture = decodePng(Buffer.from(data, "base64"));
        if (picture.width !== width * scale || picture.height !== height * scale) return false;
        const pixel = (u, v) => picture.at(Math.floor((u + .5) * scale), Math.floor((v + .5) * scale));
        const x = (width - bw) / 2, y = 52 + (height - 60 - bh) / 2;
        const rim = [[x - 1, height / 2], [x + bw, height / 2], [width / 2, y + bh]];
        // Fractional scaling can blend the inner edge with the adjacent tile.
        if (!rim.every(([u, v]) => [-1, 0, 1].some(d =>
          pixel(u + d, v) === 0x743d23 || pixel(u, v + d) === 0x743d23))) return false;
        const colors = new Set();
        let grass = 0, samples = 0;
        for (let u = x; u < x + bw; u += 9) {
          for (let v = y; v < y + bh; v += 9) {
            const rgb = pixel(u, v), green = (rgb >> 8) & 255;
            if (green > (rgb >> 16) && green > (rgb & 255)) grass++;
            colors.add(rgb);
            samples++;
          }
        }
        return colors.size > 50 && grass > samples / 5;
      }, `Wrong board bounds or missing tiles at ${width}x${height} DPR ${scale}`);
    }
    if (!deployed && receipt.data_package) {
      // Exercise the actual Pages loader with a fresh module instance for each
      // failure. Its package promise must reject before the native factory runs.
      const manifest = JSON.parse(
        await readFile(join(root, receipt.data_package), "utf8")
      );
      const part = manifest.chunks[0];
      const loader = receipt.data_package.replace(/\.data\.json$/, ".mjs");
      const corrupt = await readFile(join(root, part.name));
      corrupt[0] ^= 1;
      const changed = structuredClone(manifest);
      changed.chunks[0].name = "../private";
      for (const [mode, path, status, type, body, expected] of [
        ["missing", part.name, 404, "text/plain", "", "Missing game data"],
        ["html", part.name, 200, "text/html", "<html></html>", "Missing game data"],
        [
          "truncated",
          part.name,
          200,
          "application/octet-stream",
          corrupt.subarray(0, 8),
          "Damaged game data chunk"
        ],
        [
          "corrupt",
          part.name,
          200,
          "application/octet-stream",
          corrupt,
          "Damaged game data chunk"
        ],
        [
          "path",
          receipt.data_package,
          200,
          "application/json",
          JSON.stringify(changed),
          "Damaged game data manifest"
        ]
      ]) {
        damage = { path: "/" + path, status, type, body, requests: 0 };
        const message = await evaluate(
          `import(${JSON.stringify("./" + loader + "?case=" + mode)}).then(module => module.default()).then(() => "", error => error.message)`
        );
        assert.equal(damage.requests, 1, mode);
        assert(message.startsWith(expected), `${mode}: ${message}`);
      }
      damage = undefined;
      console.log(
        "Pages loader rejected missing, HTML, truncated, corrupt and redirected game data"
      );
    }
    assert(
      frameCount > 30,
      `The board drew only ${frameCount} frames in three seconds during movement`
    );
    console.log(
      `Release page loaded its immutable runtime and real ZX01; played level 1 from cell ${initial.cell} to ${after.cell}`
    );
  },
  settings
);
