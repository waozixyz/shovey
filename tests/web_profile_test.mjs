// Verify the actual browser host through input, rendered text and private storage; no pixel captures.
// Exercise Shovey's level selector in its real web shell, with a private profile.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { driverSetup } from "./web_driver.mjs";

const root =
  process.env.WEB_TEST_ROOT || new URL("../build/web/", import.meta.url).pathname;
const profile = await mkdtemp(join(tmpdir(), "shovey-profile-"));
// Files the page asked for and did not get, reported when a wait times out.
const missing = [];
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
          ? "text/javascript"
          : path.endsWith(".png")
            ? "image/png"
            : "text/html"
    );
    response.end(await readFile(join(root, path === "/" ? "index.html" : path)));
  } catch {
    missing.push(request.url);
    response.writeHead(404).end();
  }
});
if (!process.env.WEB_TEST_URL) {
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
}
const target =
  process.env.WEB_TEST_URL || `http://127.0.0.1:${server.address().port}/index.html`;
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
    target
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
    failures = [],
    consoleLines = [];
  socket.addEventListener("message", (event) => {
    const message = JSON.parse(event.data);
    if (message.method === "Runtime.exceptionThrown") {
      failures.push(
        message.params.exceptionDetails.exception?.description ||
          message.params.exceptionDetails.text
      );
    }
    if (message.method === "Runtime.consoleAPICalled") {
      consoleLines.push(
        message.params.type +
          ": " +
          message.params.args
            .map((arg) => arg.value ?? arg.description ?? "")
            .join(" ")
            .slice(0, 300)
      );
      consoleLines.splice(0, consoleLines.length - 20);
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
  async function wait(expression) {
    for (let end = Date.now() + 45000; Date.now() < end;) {
      if (await evaluate(expression)) {
        return;
      }
      await delay(100);
    }
    // What the loading screen waits for: the game's pictures, a sized
    // canvas, its save folder and the Profile.
    const state =
      await evaluate(`(() => { const fs = globalThis.Module?.FS, has = path => { try { return fs?.analyzePath(path).exists; } catch (_) { return 'error'; } }, canvas = document.getElementById('canvas');
      return JSON.stringify({ready:globalThis.Module?.profileReady,status:document.querySelector('#status')?.textContent,result:document.querySelector('#result')?.textContent,
        host:document.querySelector('#zib-controls span')?.textContent,canvas:canvas && [canvas.width, canvas.height],fs:!!fs,
        pictures:has('/assets/shovey/catalog.json'),appPictures:has('/kryon-apps/shovey/assets/shovey/catalog.json'),saves:has('/kryon-apps/shovey')}); })()`);
    throw Error(
      "Timed out: " +
        expression +
        "; state: " +
        state +
        "; errors: " +
        failures.join("|") +
        "; console: " +
        consoleLines.join(" | ") +
        "; missing: " +
        missing.join(" ")
    );
  }
  async function click(x, y) {
    await call("Input.dispatchMouseEvent", {
      type: "mousePressed",
      x,
      y,
      button: "left",
      buttons: 1,
      clickCount: 1
    });
    await delay(100);
    await call("Input.dispatchMouseEvent", {
      type: "mouseReleased",
      x,
      y,
      button: "left",
      buttons: 0,
      clickCount: 1
    });
    await delay(400);
  }
  await call("Runtime.enable");
  await call("Page.enable");
  console.log("Browser connected");
  await call("Page.addScriptToEvaluateOnNewDocument", { source: driverSetup });
  await call("Emulation.setDeviceMetricsOverride", {
    width: 390,
    height: 844,
    deviceScaleFactor: 1,
    mobile: true
  });
  await call("Page.reload");
  await wait(
    `globalThis.Module?.profileReady && document.querySelector('#loading-screen').classList.contains('is-hidden')`
  );
  assert(
    await evaluate(`Module.FS.analyzePath('/tmp/test-driver').exists`),
    "Driver init: " +
      (await evaluate(
        "JSON.stringify({hook:globalThis.profileTestHook, pre:Module.preRun?.length})"
      ))
  );
  let serial = 0;
  async function tree() {
    const command = ++serial + "\ttree\n";
    await evaluate(
      `Module.FS.writeFile('/tmp/test-driver/command', ${JSON.stringify(command)})`
    );
    await wait(`Module.FS.analyzePath('/tmp/test-driver/reply').exists`);
    const reply = await evaluate(
      `Module.FS.readFile('/tmp/test-driver/reply', {encoding: 'utf8'})`
    );
    await evaluate(`Module.FS.unlink('/tmp/test-driver/reply')`);
    const result = JSON.parse(reply);
    assert(result.ok, JSON.stringify(result));
    return result.nodes;
  }
  async function labels() {
    return (await tree()).map((node) => node.label);
  }
  async function openProfile() {
    const row = (await tree()).find(
      (node) => node.key === 20400 && node.kind === "button"
    );
    assert(row, "Missing Profile cover action");
    await click(row.x + row.width / 2, row.y + row.height / 2);
    await wait("Module.profileVisible");
  }
  async function textClick(label) {
    const nodes = await tree();
    const row = nodes.find(
      (node) =>
        node.label === label && (node.role === "button" || node.kind === "button")
    );
    assert(
      row,
      "Missing control: " +
        label +
        "; buttons: " +
        nodes
          .filter((n) => n.role === "button" || n.kind === "button")
          .map((n) => n.label)
          .join("|")
    );
    await click(row.x + row.width / 2, row.y + row.height / 2);
  }
  async function keyClick(key) {
    const row = (await tree()).find((node) => node.key === key && node.visible);
    assert(row, "Missing visible control: " + key);
    await click(row.x + row.width / 2, row.y + row.height / 2);
  }
  console.log("Opening Profile");
  await openProfile();
  let profileText = await labels();
  for (
    const end = Date.now() + 5000;
    !profileText.includes("Not signed in") && Date.now() < end;
  ) {
    await delay(100);
    profileText = await labels();
  }
  assert(
    profileText.includes("Not signed in"),
    "Profile did not render: " +
      profileText.join("|") +
      "; errors: " +
      failures.join("|") +
      "; console: " +
      consoleLines.join(" | ")
  );
  assert(!profileText.includes("Name") && !profileText.includes("Intention"));
  if (process.env.WEB_FAIL_STORAGE) {
    await evaluate(
      `Module.FS.syncfs = function(populate, callback) { setTimeout(() => callback(new Error('Storage fixture refused the write')), 0); }`
    );
  }
  await textClick("Create account");
  let connected = false,
    refused = false;
  for (const end = Date.now() + 20000; Date.now() < end;) {
    const text = await labels();
    if (
      text.some(
        (label) =>
          label.startsWith("Account created") || label.startsWith("Account connected")
      )
    ) {
      connected = true;
      break;
    }
    if (text.some((label) => /could not|couldn't|failed/i.test(label))) {
      refused = true;
      break;
    }
    await delay(20);
  }
  if (process.env.WEB_FAIL_STORAGE) {
    assert(refused && !connected, "A refused storage write was reported as connected");
    assert(
      !(await evaluate(
        `Module.FS.analyzePath('/kryon-apps/profile/account.key').exists`
      )),
      "Failed account creation left a replacement key"
    );
    console.log(
      "Refused browser account storage stays disconnected and removes the unsaved key; no screenshots."
    );
  } else {
    assert(connected, "Account creation did not finish");
    await call("Page.reload");
    await wait("globalThis.Module?.profileReady");
    assert(
      await evaluate(`Module.FS.analyzePath('/kryon-apps/profile/account.key').exists`),
      "Confirmed account was lost on immediate reload"
    );
    await openProfile();
    profileText = await labels();
    assert(profileText.includes("Dew balance"));
    assert(
      !profileText.includes("Not signed in"),
      "Persisted account was not restored"
    );
    if (process.env.WEB_VERIFY_NODE) {
      let confirmed = false;
      for (const end = Date.now() + 25000; Date.now() < end;) {
        const text = await labels();
        if (text.some((label) => /^\d+(?:\.\d+)? Dew$/.test(label))) {
          confirmed = true;
          break;
        }
        await delay(150);
      }
      assert(confirmed, "The node did not confirm the inline Dew balance");
    }
    // A new account has no earned game record. Entering a puzzle and
    // browsing levels must keep that record unchanged.
    const accountProgress = `(() => {
      const found = [];
      const walk = path => {
        for (const name of Module.FS.readdir(path)) {
          if (name === '.' || name === '..') continue;
          const child = path + '/' + name;
          if (Module.FS.isDir(Module.FS.stat(child).mode)) walk(child);
          else if (child.includes('/game-progress/')) {
            const text = Module.FS.readFile(child, {encoding: 'utf8'});
            if (text.includes('"game":"shovey.classic"')) found.push([child, text]);
          }
        }
      };
      walk('/kryon-apps');
      return found.sort((a, b) => a[0].localeCompare(b[0]));
    })()`;
    const earnedBefore = await evaluate(accountProgress);
    assert.deepEqual(earnedBefore, [], "A new account already has game progress");
    await click(40, 28);
    await wait("!Module.profileVisible");
    await textClick("Play");
    assert(
      (await tree()).some((node) => node.key === 20105),
      "Classic did not open its map"
    );
    await keyClick(33001);
    const localPath = "/kryon-apps/shovey/local.campaign";
    await wait(`Module.FS.analyzePath(${JSON.stringify(localPath)}).exists`);
    if ((await labels()).includes("Download new levels when they come out?")) {
      await textClick("Not now");
    }
    if ((await labels()).includes("How do you want to move?")) {
      await textClick("Swipe and tap");
    }
    const campaign = await evaluate(
      `Module.FS.readFile(${JSON.stringify(localPath)}, {encoding: 'utf8'})`
    );
    assert.match(campaign, /^C[1-6]/, "Classic did not save its device campaign");
    assert.equal(
      parseInt(
        campaign.slice(
          2,
          campaign.startsWith("C5") || campaign.startsWith("C6") ? 6 : 4
        ),
        16
      ),
      1
    );
    assert.deepEqual(
      await evaluate(accountProgress),
      earnedBefore,
      "Opening Classic wrote unearned account progress"
    );
    await textClick("Back");
    assert(
      (await tree()).some((node) => node.key === 20105),
      "Back did not return to the map"
    );
    const lastVisibleBefore = Math.max(
      ...(await tree())
        .filter((node) => node.visible && node.key > 33000 && node.key < 34000)
        .map((node) => node.key)
    );
    await call("Input.dispatchMouseEvent", {
      type: "mouseWheel",
      x: 195,
      y: 500,
      deltaX: 0,
      deltaY: 2200
    });
    await delay(500);
    assert(
      (await tree()).some(
        (node) => node.visible && node.key > lastVisibleBefore && node.key < 34000
      ),
      "Scrolling did not reveal later level cards"
    );
    assert.equal(
      await evaluate(
        `Module.FS.readFile(${JSON.stringify(localPath)}, {encoding: 'utf8'})`
      ),
      campaign,
      "Scrolling changed the device campaign"
    );
    assert.deepEqual(
      await evaluate(accountProgress),
      earnedBefore,
      "Scrolling wrote account progress"
    );
    // Editor offers only the creator's own levels, never campaign levels, even
    // ones this device unlocked; it never changes Classic or account progress.
    await keyClick(20022);
    assert(
      (await labels()).includes("Play"),
      "Map Back did not return to the collection cover"
    );
    const header = campaign.startsWith("C5") || campaign.startsWith("C6") ? 6 : 4;
    const editorFixture =
      campaign.slice(0, 2) +
      (2).toString(16).padStart(header - 2, "0") +
      campaign.slice(header);
    await evaluate(
      `Module.FS.writeFile(${JSON.stringify(localPath)}, ${JSON.stringify(editorFixture)})`
    );
    for (let cover = 0; cover < 3 && !(await labels()).includes("Open"); cover++) {
      await textClick("Next");
    }
    await textClick("Open");
    await textClick("Levels");
    const editorNodes = await tree();
    assert(
      !editorNodes.some((node) => node.key >= 260000 && node.key < 270000),
      "Editor offered campaign levels"
    );
    assert(
      !editorNodes.some((node) => (node.label || "").includes("Story")),
      "Editor offered story levels"
    );
    assert(
      editorNodes.some((node) => node.label === "New level"),
      "Editor did not offer a new own level"
    );
    assert.equal(
      await evaluate(
        `Module.FS.readFile(${JSON.stringify(localPath)}, {encoding: 'utf8'})`
      ),
      editorFixture,
      "Editor changed Classic progress"
    );
    assert.deepEqual(
      await evaluate(accountProgress),
      earnedBefore,
      "Editor published device-only unlocks"
    );
    console.log(
      "Web Profile, inline Dew, account persistence, device-only level navigation and own-levels-only Editor passed without writing unearned account progress; no screenshots."
    );
  }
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
