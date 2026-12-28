// Embed the actual web build with ?mini in a taller page, as waozi.xyz does,
// and check that it opens straight into a level without Profile or the title
// screen, and that the wheel over it never scrolls the embedding page.
import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { localOnly } from "./web_love_harness.mjs";

const root =
  process.env.WEB_TEST_ROOT || new URL("../build/web/", import.meta.url).pathname;
execFileSync("./scripts/ziran.sh", ["run", "tests/web_mini_controls.lua"], {
  cwd: fileURLToPath(new URL("../", import.meta.url)),
  stdio: "inherit"
});
const profile = await mkdtemp(join(tmpdir(), "shovey-mini-"));
const embed = `<!doctype html><meta charset="utf-8"><style>body{margin:0}iframe{display:block;margin:200px 20px;border:0}</style>
<div style="height:200px"></div><iframe id="mini" src="/index.html?mini&theme=waozi" width="390" height="600"></iframe><div style="height:3000px"></div>`;
const server = createServer(async (request, response) => {
  try {
    const path = decodeURIComponent(new URL(request.url, "http://localhost").pathname);
    if (path.includes("..")) {
      throw Error("Invalid path");
    }
    if (path === "/embed.html") {
      response.setHeader("Content-Type", "text/html");
      response.end(embed);
      return;
    }
    response.setHeader(
      "Content-Type",
      path.endsWith(".wasm")
        ? "application/wasm"
        : /\.m?js$/.test(path)
          ? "text/javascript"
          : path.endsWith(".png")
            ? "image/png"
            : "text/html"
    );
    response.end(await readFile(join(root, path === "/" ? "index.html" : path)));
  } catch {
    response.writeHead(404).end();
  }
});
await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
const target = `http://127.0.0.1:${server.address().port}/embed.html`;
const environment = { ...process.env, HARMONY_DESKTOP_RECOVERY: "0" };
for (const key of [
  "DISPLAY",
  "WAYLAND_DISPLAY",
  "XAUTHORITY",
  "DBUS_SESSION_BUS_ADDRESS",
  "SESSION_MANAGER",
  "GDK_DISPLAY"
]) {
  delete environment[key];
}
const browser = spawn(
  process.env.CHROMIUM || "chromium",
  [
    "--headless",
    "--no-sandbox",
    "--disable-gpu",
    "--enable-unsafe-swiftshader",
    "--mute-audio",
    "--disable-dev-shm-usage",
    "--no-first-run",
    localOnly,
    "--no-default-browser-check",
    "--remote-debugging-port=0",
    "--user-data-dir=" + profile,
    "about:blank"
  ],
  { detached: true, env: environment, stdio: ["ignore", "ignore", "pipe"] }
);
let errors = "",
  socket,
  sequence = 0;
browser.stderr.on("data", (value) => (errors = (errors + value).slice(-3000)));
try {
  let port;
  for (let end = Date.now() + 30000; Date.now() < end && !port;) {
    try {
      port = (await readFile(join(profile, "DevToolsActivePort"), "utf8")).split(
        "\n"
      )[0];
    } catch {
      assert.equal(browser.exitCode, null, errors);
      await delay(50);
    }
  }
  assert(port, "Chromium did not start: " + errors);
  const pages = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  socket = new WebSocket(
    pages.find((page) => page.type === "page").webSocketDebuggerUrl
  );
  await new Promise((resolve) =>
    socket.addEventListener("open", resolve, { once: true })
  );
  const pending = new Map(),
    failures = [];
  socket.addEventListener("message", (event) => {
    const message = JSON.parse(event.data);
    if (message.method === "Runtime.exceptionThrown") {
      failures.push(
        message.params.exceptionDetails.exception?.description ||
          message.params.exceptionDetails.text
      );
    }
    if (
      message.method === "Runtime.consoleAPICalled" &&
      message.params.type === "error"
    ) {
      failures.push(
        message.params.args.map((arg) => arg.value ?? arg.description).join(" ")
      );
    }
    if (pending.has(message.id)) {
      pending.get(message.id)(message);
      pending.delete(message.id);
    }
  });
  async function call(method, params = {}) {
    const id = ++sequence;
    const result = new Promise((resolve, reject) => {
      pending.set(id, resolve);
      setTimeout(() => {
        if (pending.delete(id)) {
          reject(Error(method + " timed out"));
        }
      }, 20000).unref();
    });
    socket.send(JSON.stringify({ id, method, params }));
    const message = await result;
    assert(!message.error, JSON.stringify(message.error));
    return message.result;
  }
  async function evaluate(expression) {
    const result = await call("Runtime.evaluate", {
      expression,
      returnByValue: true,
      awaitPromise: true
    });
    assert(!result.exceptionDetails, JSON.stringify(result.exceptionDetails));
    return result.result.value;
  }
  async function wait(expression) {
    for (let end = Date.now() + 60000; Date.now() < end && !failures.length;) {
      if (await evaluate(expression)) {
        return;
      }
      await delay(100);
    }
    throw Error("Timed out: " + expression + "; errors: " + failures.join("|"));
  }
  const mini = 'document.getElementById("mini").contentWindow';
  await call("Runtime.enable");
  await call("Page.enable");
  await call("Emulation.setDeviceMetricsOverride", {
    width: 800,
    height: 900,
    deviceScaleFactor: 1,
    mobile: false
  });
  await call("Page.navigate", { url: target });
  // While the game is still loading, the wheel over it already stays inside.
  await wait(
    `document.getElementById('mini').contentDocument?.getElementById('loading')`
  );
  {
    const early = JSON.parse(
      await evaluate(
        `JSON.stringify(document.getElementById('mini').getBoundingClientRect())`
      )
    );
    await call("Input.dispatchMouseEvent", {
      type: "mouseWheel",
      x: early.x + early.width / 2,
      y: early.y + early.height / 2,
      deltaX: 0,
      deltaY: 600
    });
    await delay(400);
    assert.equal(
      await evaluate("window.scrollY"),
      0,
      "The wheel over the loading game scrolled the page"
    );
  }
  await wait(
    `${mini}?.document.querySelector('#loading.done') && ${mini}.document.querySelector('#ziran-love-canvas')?.width > 0`
  );
  const campaignMoves = `(async () => {
    if (!(await indexedDB.databases()).some(({name}) => name === '/ziran-save')) return -1;
    return await new Promise((resolve, reject) => {
      const request = indexedDB.open('/ziran-save');
      request.onerror = () => reject(request.error);
      request.onsuccess = () => {
        const db = request.result;
        if (!db.objectStoreNames.contains('FILE_DATA')) { db.close(); resolve(-1); return; }
        const get = db.transaction('FILE_DATA').objectStore('FILE_DATA').get('/ziran-save/love/arcade.shovey/local.campaign');
        get.onerror = () => { db.close(); reject(get.error); };
        get.onsuccess = () => {
          db.close();
          if (!get.result) { resolve(-1); return; }
          const text = new TextDecoder().decode(get.result.contents);
          resolve(text.startsWith('C6') && /^P[123]01$/.test(text.slice(1006, 1010)) ? parseInt(text.slice(1018, 1026), 16) : -1);
        };
      };
    });
  })()`;
  async function key(name, code) {
    for (const type of ["keyDown", "keyUp"]) {
      await call("Input.dispatchKeyEvent", {
        type,
        key: name,
        code: name,
        windowsVirtualKeyCode: code
      });
    }
  }
  async function click(x, y) {
    const [clientX, clientY] = await evaluate(`(() => {
      const frame = document.getElementById('mini');
      const canvas = frame.contentDocument.querySelector('#ziran-love-canvas');
      const outer = frame.getBoundingClientRect(), inner = canvas.getBoundingClientRect();
      return [outer.x + inner.x + ${x} * inner.width / canvas.width,
              outer.y + inner.y + ${y} * inner.height / canvas.height];
    })()`);
    for (const [type, buttons] of [
      ["mouseMoved", 0],
      ["mousePressed", 1],
      ["mouseReleased", 0]
    ]) {
      await call("Input.dispatchMouseEvent", {
        type,
        button: "left",
        buttons,
        clickCount: 1,
        x: clientX,
        y: clientY
      });
      if (type === "mousePressed") await delay(60);
    }
  }
  await evaluate(`${mini}.document.querySelector('#ziran-love-canvas').focus({preventScroll: true})`);
  await wait(`${campaignMoves}.then(moves => moves === 0)`);
  await key("ArrowLeft", 37);
  await wait(`${campaignMoves}.then(moves => moves === 1)`);
  const width = await evaluate(`${mini}.document.querySelector('#ziran-love-canvas').width`);
  const buttonCenter = 8 + Math.min(92, (width - 24) / 3) / 2;
  await click(width - buttonCenter, 26);
  await wait(`${campaignMoves}.then(moves => moves === 0)`);
  await click(buttonCenter, 26);
  await delay(250);
  await key("ArrowLeft", 37);
  await delay(800);
  assert.equal(
    await evaluate(campaignMoves),
    0,
    "Levels must leave board input inactive"
  );
  await click(30, 28);
  await delay(250);
  await evaluate(`${mini}.document.querySelector('#ziran-love-canvas').focus({preventScroll: true})`);
  await key("ArrowLeft", 37);
  await wait(`${campaignMoves}.then(moves => moves === 1)`);

  // The page itself scrolls when the wheel is outside the game.
  const beforeWheel = await evaluate("window.scrollY");
  await call("Input.dispatchMouseEvent", {
    type: "mouseWheel",
    x: 600,
    y: 300,
    deltaX: 0,
    deltaY: 400
  });
  await wait(`window.scrollY > ${beforeWheel}`);
  await delay(400);
  const embeddedScroll = await evaluate("window.scrollY");
  const frame = await evaluate(
    `JSON.stringify(document.getElementById('mini').getBoundingClientRect())`
  );
  const box = JSON.parse(frame);
  for (let turn = 0; turn < 4; turn++) {
    await call("Input.dispatchMouseEvent", {
      type: "mouseWheel",
      x: box.x + box.width / 2,
      y: box.y + box.height / 2,
      deltaX: 0,
      deltaY: 600
    });
    await delay(150);
  }
  await delay(500);
  assert.equal(
    await evaluate("window.scrollY"),
    embeddedScroll,
    "The wheel over the embedded game scrolled the page"
  );
  assert.equal(failures.length, 0, failures.join("|"));
  console.log(
    "Mini opens straight into a level with only Levels and Restart, and its wheel stays inside the embed; no screenshots."
  );
} finally {
  if (socket) {
    socket.close();
  }
  if (browser.exitCode === null && browser.signalCode === null) {
    const exited = new Promise((resolve) => browser.once("exit", resolve));
    try {
      process.kill(-browser.pid, "SIGTERM");
    } catch {}
    const kill = setTimeout(() => {
      try {
        process.kill(-browser.pid, "SIGKILL");
      } catch {}
    }, 2000);
    await exited;
    clearTimeout(kill);
  }
  server.close();
  await rm(profile, { recursive: true, force: true });
}
