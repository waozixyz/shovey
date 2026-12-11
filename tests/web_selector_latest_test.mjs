// The actual browser game opens its selector at earned progress, then keeps
// the level the player left or advanced from in view. Scrolling stays free.
import assert from "node:assert/strict";
import { spawn, execFileSync } from "node:child_process";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { driverSetup } from "./web_driver.mjs";

const root =
  process.env.WEB_TEST_ROOT || new URL("../build/web/", import.meta.url).pathname;
const fixture = execFileSync("sh",
  [new URL("./guide_test.sh", import.meta.url).pathname, "--fixture", "74"],
  { encoding: "utf8" }
).trimEnd();
const campaign = JSON.parse(
  await readFile(new URL("../levels/approved.json", import.meta.url), "utf8")
);
const levelOneSolution = campaign.levels[0].solution;
// Fish wander between frames and are persisted with the next player move.
// Compare every other saved field, including objects and the water beneath
// each fish, and require each fish species' population to remain unchanged.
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

const profile = await mkdtemp(join(tmpdir(), "shovey-selector-"));
const server = createServer(async (request, response) => {
  try {
    const path = decodeURIComponent(new URL(request.url, "http://localhost").pathname);
    if (path.includes("..")) {
      throw Error("Invalid path");
    }
    response.setHeader(
      "Content-Type",
      path.endsWith(".wasm")
        ? "application/wasm"
        : path.endsWith(".js")
          ? "application/javascript"
          : "application/octet-stream"
    );
    if (path === "/" || path.endsWith(".html")) {
      response.setHeader("Content-Type", "text/html");
    }
    response.end(await readFile(join(root, path === "/" ? "index.html" : path)));
  } catch {
    response.writeHead(404).end();
  }
});
await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
const target = `http://127.0.0.1:${server.address().port}/`;
const environment = { ...process.env };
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
    "--disable-dev-shm-usage",
    "--no-first-run",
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
  assert(port, errors);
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
    const result = await call("Runtime.evaluate", { expression, returnByValue: true });
    assert(!result.exceptionDetails, JSON.stringify(result.exceptionDetails));
    return result.result.value;
  }
  async function wait(predicate, message) {
    for (let end = Date.now() + 30000; Date.now() < end;) {
      if (await predicate()) {
        return;
      }
      await delay(80);
    }
    throw Error(message + "; browser errors: " + failures.join("|"));
  }
  let serial = 0;
  async function tree() {
    const command = ++serial + "\ttree\n";
    await evaluate(
      `Module.FS.writeFile('/tmp/test-driver/command', ${JSON.stringify(command)})`
    );
    await wait(
      () => evaluate(`Module.FS.analyzePath('/tmp/test-driver/reply').exists`),
      "No UI driver response"
    );
    const reply = JSON.parse(
      await evaluate(`Module.FS.readFile('/tmp/test-driver/reply', {encoding:'utf8'})`)
    );
    await evaluate(`Module.FS.unlink('/tmp/test-driver/reply')`);
    assert(reply.ok, JSON.stringify(reply));
    return reply.nodes;
  }
  // An actionable button for a label in ONE committed snapshot: decide and
  // click from the same frame, because a second read can land on a
  // transition whose label has no button yet.
  function actionable(nodes, label) {
    return nodes.find(
      (node) =>
        node.label === label &&
        (node.role === "button" || node.kind === "button") &&
        node.visible &&
        node.enabled
    );
  }
  async function press(label, nodes) {
    const node = actionable(nodes || (await tree()), label);
    assert(node, "Missing button: " + label);
    await clickNode(node);
  }
  // The level selector opens a level directly from its preview card.
  async function pressKey(id) {
    const node = (await tree()).find(
      (node) => node.key === id && (node.role === "button" || node.kind === "button")
    );
    assert(node, "Missing button key: " + id);
    await clickNode(node);
  }
  async function playFromMap() {
    await wait(
      async () => (await tree()).some((n) => n.key === 20105),
      "Play did not open the map"
    );
    await pressKey(33001);
  }
  async function clickNode(node) {
    const x = node.x + node.width / 2,
      y = node.y + node.height / 2;
    await call("Input.dispatchMouseEvent", {
      type: "mousePressed",
      x,
      y,
      button: "left",
      buttons: 1,
      clickCount: 1
    });
    await delay(80);
    await call("Input.dispatchMouseEvent", {
      type: "mouseReleased",
      x,
      y,
      button: "left",
      buttons: 0,
      clickCount: 1
    });
    await delay(200);
  }
  async function key(code, keyCode) {
    for (const type of ["keyDown", "keyUp"]) {
      await call("Input.dispatchKeyEvent", {
        type,
        key: code,
        code,
        windowsVirtualKeyCode: keyCode
      });
      await delay(80);
    }
  }
  async function playing(level) {
    const nodes = await tree();
    if (
      !nodes.some((n) => n.label === "Restart") ||
      nodes.some((n) => n.key === 20105)
    ) {
      return false;
    }
    const saved = await evaluate(
      `Module.FS.readFile('/kryon-apps/shovey/local.campaign', {encoding:'utf8'})`
    );
    const at = saved.indexOf("P");
    return at >= 0 && parseInt(saved.slice(at + 2, at + 4), 16) === level;
  }
  async function cardInView(level) {
    const nodes = await tree();
    const viewport = nodes.find((node) => node.key === 20105);
    const card = nodes.find(
      (node) => node.key === 33000 + level && node.visible && node.enabled
    );
    return (
      viewport &&
      card &&
      card.x >= viewport.x &&
      card.x + card.width <= viewport.x + viewport.width &&
      card.y >= viewport.y &&
      card.y + card.height <= viewport.y + viewport.height
    );
  }
  async function wheelToFirst() {
    for (let attempt = 0; attempt < 64; attempt++) {
      const nodes = await tree();
      const viewport = nodes.find((node) => node.key === 20105);
      assert(viewport, "Map viewport is missing");
      const waypoint = nodes.find(
        (node) => node.key === 33001 && node.visible && node.enabled
      );
      if (
        waypoint &&
        waypoint.x >= viewport.x &&
        waypoint.x + waypoint.width <= viewport.x + viewport.width &&
        waypoint.y >= viewport.y &&
        waypoint.y + waypoint.height <= viewport.y + viewport.height
      ) {
        return;
      }
      // Use the actual scroll viewport; no selection or scroll state is injected.
      const x = viewport.x + viewport.width / 2,
        y = viewport.y + viewport.height / 2;
      await call("Input.dispatchMouseEvent", { type: "mouseMoved", x, y, buttons: 0 });
      await call("Input.dispatchMouseEvent", {
        type: "mouseWheel",
        x,
        y,
        deltaX: 0,
        deltaY: -1000
      });
      await delay(350);
    }
    throw Error("Manual wheel navigation did not reveal level 1");
  }
  await call("Runtime.enable");
  await call("Page.enable");
  await call("Page.addScriptToEvaluateOnNewDocument", { source: driverSetup });
  await call("Emulation.setDeviceMetricsOverride", {
    width: 390,
    height: 844,
    deviceScaleFactor: 1,
    mobile: true
  });
  await call("Page.navigate", { url: target });
  await wait(
    () =>
      evaluate(
        `globalThis.Module?.FS?.analyzePath('/tmp/test-driver').exists && document.querySelector('#loading-screen').classList.contains('is-hidden')`
      ),
    "Game did not load"
  );
  await wait(
    async () => (await tree()).some((n) => n.label === "Play" && n.kind === "button"),
    "Fresh Play cover did not appear"
  );
  await press("Play");
  await playFromMap();
  for (let step = 0; step < 10; step++) {
    const nodes = await tree();
    if (actionable(nodes, "Not now")) {
      await press("Not now", nodes);
    } else if (actionable(nodes, "Swipe and tap")) {
      await press("Swipe and tap", nodes);
    } else if (nodes.some((n) => n.key === 20604)) {
      break;
    } else {
      await delay(100);
    }
  }
  await wait(
    async () => (await tree()).some((n) => n.key === 20604),
    "Pip introduction did not appear"
  );
  const introduction = await tree();
  assert(
    introduction.some((n) => n.label === "Pip" && n.kind === "image"),
    "Pip artwork is missing"
  );
  const beforeSnapshot = stationaryCampaign(
    await evaluate(
      `Module.FS.readFile('/kryon-apps/shovey/local.campaign', {encoding:'utf8'})`
    )
  );
  const beforeTip = beforeSnapshot.state;
  // Pip leaves keyboard play available. On level 1 the cell to the right
  // is empty: one key changes only player, facing and move count in the
  // saved position (engine.zi), keeping earned progress and the stationary
  // board. Independently wandering fish retain their species and counts.
  const positionAt = beforeTip.indexOf("P");
  assert(positionAt > 0, "Campaign position is missing");
  assert.equal(beforeTip.slice(positionAt + 12, positionAt + 20), "00000000");
  const nextPlayer = (parseInt(beforeTip.slice(positionAt + 4, positionAt + 6), 16) + 1)
    .toString(16)
    .padStart(2, "0");
  const expectedTip =
    beforeTip.slice(0, positionAt + 4) +
    nextPlayer +
    "02" +
    beforeTip.slice(positionAt + 8, positionAt + 12) +
    "00000001" +
    beforeTip.slice(positionAt + 20);
  await call("Input.dispatchKeyEvent", {
    type: "keyDown",
    key: "ArrowRight",
    code: "ArrowRight",
    windowsVirtualKeyCode: 39,
    nativeVirtualKeyCode: 39
  });
  await call("Input.dispatchKeyEvent", {
    type: "keyUp",
    key: "ArrowRight",
    code: "ArrowRight",
    windowsVirtualKeyCode: 39,
    nativeVirtualKeyCode: 39
  });
  await delay(200);
  const afterTip = await evaluate(
    `Module.FS.readFile('/kryon-apps/shovey/local.campaign', {encoding:'utf8'})`
  );
  assert.deepEqual(
    stationaryCampaign(afterTip),
    { state: expectedTip, fish: beforeSnapshot.fish },
    "Keyboard play under Pip must save exactly one rightward step, preserving progress, fish populations and the stationary board"
  );
  assert(
    (await tree()).some((n) => n.key === 20604),
    "Movement dismissed Pip"
  );
  await pressKey(20604);
  await wait(
    async () => !(await tree()).some((n) => n.key === 20604),
    "Pip did not dismiss"
  );
  assert.equal(
    await evaluate(
      `Module.FS.readFile('/kryon-apps/shovey/local.campaign', {encoding:'utf8'})`
    ),
    afterTip,
    "Dismissing Pip must not move Shovey"
  );
  assert.equal(
    await evaluate(
      `Module.FS.readFile('/kryon-apps/shovey/local.guide.seen', {encoding:'utf8'})`
    ),
    "G100000001"
  );
  await call("Runtime.evaluate", {
    awaitPromise: true,
    expression: `new Promise(resolve => {
    Module.FS.mkdirTree('/kryon-apps/shovey');
    Module.FS.writeFile('/kryon-apps/shovey/local.campaign', ${JSON.stringify(fixture)});
    Module.FS.writeFile('/kryon-apps/shovey/local.guide.seen', 'G1ffffffff');
    Module.FS.writeFile('/kryon-apps/shovey/controls', 'off');
    Module.FS.writeFile('/kryon-apps/shovey/level-updates', 'off');
    Module.FS.syncfs(false, resolve);
  })`
  });
  await call("Page.reload");
  await wait(
    () =>
      evaluate(
        `globalThis.Module?.FS?.analyzePath('/tmp/test-driver').exists && document.querySelector('#loading-screen').classList.contains('is-hidden')`
      ),
    "Game did not reload"
  );
  await wait(
    async () =>
      (await tree()).some(
        (n) => n.label === "Play" && (n.role === "button" || n.kind === "button")
      ),
    "Play cover did not appear"
  );
  await press("Play");
  await wait(
    async () => (await tree()).some((n) => n.key === 20105),
    "Play did not open the map"
  );
  await wait(() => cardInView(74), "The selector did not reveal earned level 74");
  await pressKey(33074);
  await wait(() => playing(74), "Earned level did not open");
  const arrows = [
    ["ArrowLeft", 37],
    ["ArrowUp", 38],
    ["ArrowRight", 39],
    ["ArrowDown", 40]
  ];
  for (const [index, [width, height]] of [
    [390, 844],
    [960, 600]
  ].entries()) {
    await call("Emulation.setDeviceMetricsOverride", {
      width,
      height,
      deviceScaleFactor: 1,
      mobile: true
    });
    await delay(250);
    await press("Back");
    const focusedLevel = index === 0 ? 74 : 2;
    await wait(
      () => cardInView(focusedLevel),
      "Expected selector focus card is not visible"
    );
    await wheelToFirst();
    await delay(500);
    assert(
      (await tree()).some((n) => n.key === 33001 && n.visible && n.enabled),
      "Selector snapped back during manual scrolling"
    );
    await press("1");
    await wait(() => playing(1), "Older level did not open");
    await press("Back");
    await wait(
      () => cardInView(1),
      "Returning from level 1 moved its selector card out of view"
    );
    if (index === 0) {
      await pressKey(33001);
      for (const direction of levelOneSolution) {
        await key(...arrows[Number(direction)]);
      }
      // A regular level shows its stars and score; its Next level opens level 2.
      await wait(
        async () =>
          (await tree()).some((n) => n.label === "Level 1 complete") &&
          (await tree()).some((n) => n.key === 20905 && n.enabled !== false),
        "Winning level 1 showed no result"
      );
      await pressKey(20905);
      await wait(() => playing(2), "Winning level 1 did not advance to level 2");
      await press("Back");
      await wait(() => cardInView(2), "Finishing level 1 did not keep level 2 in view");
    }
    await pressKey(index === 0 ? 33002 : 33001);
  }
  assert.equal(failures.length, 0, failures.join("|"));
  console.log(
    "Pip artwork, keyboard play, touch dismissal without movement and saved acknowledgement; selector: earned level74 opens once, then replayed level1 and finished level2 stay visible in portrait/landscape"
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
