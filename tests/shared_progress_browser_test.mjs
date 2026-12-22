// Real browser input against a disposable headless Chromium profile.
import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { readFile, mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, extname, resolve } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { localOnly } from "./web_love_harness.mjs";

const root = resolve(process.argv[2]);
const types = {
  ".html": "text/html",
  ".js": "text/javascript",
  ".mjs": "text/javascript",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".wav": "audio/wav",
  ".json": "application/json"
};
const missing = [],
  errors = [];
const server = createServer(async (req, res) => {
  const url = new URL(req.url, "http://x");
  const path = url.pathname;
  if (path === "/favicon.ico") {
    res.writeHead(204);
    res.end();
    return;
  }
  try {
    const file = resolve(root, "." + (path === "/" ? "/index.html" : path));
    if (!file.startsWith(root + "/")) {
      throw Error("Path");
    }
    const data = await readFile(file);
    res.writeHead(200, {
      "Content-Type": types[extname(file)] || "application/octet-stream"
    });
    res.end(data);
  } catch {
    missing.push(path);
    res.writeHead(404);
    res.end();
  }
});
await new Promise((r) => server.listen(0, "127.0.0.1", r));
const profile = await mkdtemp(join(tmpdir(), "shovey-progress-browser-"));
const env = { ...process.env, HARMONY_DESKTOP_RECOVERY: "0" };
for (const key of [
  "DISPLAY",
  "WAYLAND_DISPLAY",
  "XAUTHORITY",
  "DBUS_SESSION_BUS_ADDRESS",
  "SESSION_MANAGER"
]) {
  delete env[key];
}
const browser = spawn(
  process.env.CHROMIUM || "chromium",
  [
    "--headless=new",
    "--disable-gpu",
    "--enable-unsafe-swiftshader",
    "--mute-audio",
    "--no-sandbox",
    "--disable-dev-shm-usage",
    "--no-first-run",
    localOnly,
    "--remote-debugging-port=0",
    `--user-data-dir=${profile}`,
    "about:blank"
  ],
  { env, stdio: ["ignore", "ignore", "pipe"] }
);
let browserFailure = "",
  browserDiagnostics = "";
browser.on("error", (error) => {
  browserFailure = error.message;
});
browser.stderr.on("data", (chunk) => {
  browserDiagnostics = (browserDiagnostics + chunk).slice(-2000);
});
let socket,
  sequence = 0;
const pending = new Map();
const command = (method, params = {}) =>
  new Promise((resolve, reject) => {
    const id = ++sequence;
    const timer = setTimeout(() => {
      pending.delete(id);
      reject(Error(method + " timed out"));
    }, 20000);
    pending.set(id, { resolve, reject, timer });
    socket.send(JSON.stringify({ id, method, params }));
  });
let phase;
const until = async (expected, timeout = 60000) => {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    if (errors.length || phase && phase !== expected) break;
    if (phase === expected) return;
    await delay(100);
  }
  throw Error(`Expected ${expected}, reached ${phase ?? "no checkpoint"}\n${errors.slice(-8).join("\n")}\n${missing.join("\n")}`);
};
try {
  let port;
  for (let i = 0; i < 600; i++) {
    if (browserFailure || browser.exitCode !== null || browser.signalCode !== null) {
      throw Error("Browser could not start: " + (browserFailure || browserDiagnostics));
    }
    try {
      port = (await readFile(join(profile, "DevToolsActivePort"), "utf8")).split(
        "\n"
      )[0];
      break;
    } catch {}
    await delay(50);
  }
  if (!port) {
    throw Error("Browser startup timed out: " + browserDiagnostics);
  }
  const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  socket = new WebSocket(targets.find((t) => t.type === "page").webSocketDebuggerUrl);
  await new Promise((r, j) => {
    socket.onopen = r;
    socket.onerror = j;
  });
  socket.onmessage = (e) => {
    const m = JSON.parse(e.data);
    if (m.method === "Runtime.exceptionThrown") {
      errors.push(
        m.params.exceptionDetails.exception?.description ||
          m.params.exceptionDetails.text
      );
    }
    if (m.method === "Runtime.consoleAPICalled") {
      const text = m.params.args.map((a) => a.value || a.description).join(" ").trim();
      if (m.params.type === "error" || text.startsWith("Shovey browser progress failed ")) errors.push(text);
      if (text.startsWith("Shovey browser progress passed ")) phase = text.split(" ").at(-1);
    }
    const p = pending.get(m.id);
    if (!p) {
      return;
    }
    clearTimeout(p.timer);
    pending.delete(m.id);
    m.error ? p.reject(Error(JSON.stringify(m.error))) : p.resolve(m.result);
  };
  await command("Runtime.enable");
  await command("Page.enable");
  const { identifier } = await command("Page.addScriptToEvaluateOnNewDocument", {
    source: `(() => {
      const put = IDBObjectStore.prototype.put;
      let reject = false;
      IDBObjectStore.prototype.put = function(entry, key) {
        if (!String(key).endsWith('/earned.shovey.classic.account.' + 'a'.repeat(64) + '.v1')) return put.apply(this, arguments);
        if (reject) throw new DOMException('injected flush failure', 'QuotaExceededError');
        const text = new TextDecoder().decode(entry.contents);
        if (text.includes('"pending":true') && text.includes('"completed":"01"')) reject = true;
        return put.apply(this, arguments);
      };
    })()`
  });
  await command("Page.navigate", { url: `http://127.0.0.1:${server.address().port}/` });
  await until("initial");
  await command("Page.removeScriptToEvaluateOnNewDocument", { identifier });
  phase = undefined;
  await command("Page.reload");
  await until("recovered");
  phase = undefined;
  await command("Page.reload");
  await until("acknowledged");
  console.log(
    "Shovey browser progress: IDBFS hydration, failed flush, atomic pending reload, durable acknowledgement and new account isolation passed"
  );
} finally {
  const exited =
    !browser.pid || browser.exitCode !== null || browser.signalCode !== null
      ? Promise.resolve()
      : new Promise((r) => browser.once("exit", r));
  if (socket?.readyState === WebSocket.OPEN) {
    await command("Browser.close").catch(() => {});
  }
  if (browser.exitCode === null && browser.signalCode === null) {
    browser.kill("SIGTERM");
  }
  await exited;
  socket?.close();
  server.closeAllConnections();
  await new Promise((r) => server.close(r));
  await rm(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 });
}
