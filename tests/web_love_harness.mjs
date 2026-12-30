import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { openMoto } from "./moto_chrome.mjs";
import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { mkdir, mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { extname, join, resolve } from "node:path";
import { setTimeout as delay } from "node:timers/promises";

const types = {
  ".html": "text/html",
  ".js": "text/javascript",
  ".mjs": "text/javascript",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".json": "application/json"
};

// Every page a test opens may reach this machine only. The game signs a temporary
// account up by itself, and live servers accept pages from 127.0.0.1.
export const localOnly =
  "--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1 , EXCLUDE localhost";

export function saveRecord(name, directory = "/ziran-save/love/arcade.shovey") {
  return `(async () => {
    if (!(await indexedDB.databases()).some(({name}) => name === '/ziran-save')) return null;
    return await new Promise((resolve, reject) => {
      const request = indexedDB.open('/ziran-save');
      request.onerror = () => reject(request.error);
      request.onsuccess = () => {
        const db = request.result;
        if (!db.objectStoreNames.contains('FILE_DATA')) { db.close(); resolve(null); return; }
        const get = db.transaction('FILE_DATA').objectStore('FILE_DATA').get(${JSON.stringify(directory + "/" + name)});
        get.onerror = () => { db.close(); reject(get.error); };
        get.onsuccess = () => {
          db.close();
          resolve(get.result ? new TextDecoder().decode(get.result.contents) : null);
        };
      };
    });
  })()`;
}

export function entityDocuments(projectRows) {
  return `(async () => {
    if (!(await indexedDB.databases()).some(({name}) => name === 'ziran-documents')) return null;
    return await new Promise((resolve, reject) => {
      const request = indexedDB.open('ziran-documents');
      request.onerror = () => reject(request.error);
      request.onsuccess = () => {
        const db = request.result;
        const get = db.transaction('documents').objectStore('documents').getAll();
        get.onerror = () => { db.close(); reject(get.error); };
        get.onsuccess = () => { db.close(); resolve((${projectRows})(get.result)); };
      };
    });
  })()`;
}

export const publicAccount = entityDocuments(
  (rows) =>
    rows
      .find((row) => row.namespace === "entity" && row.name === "account.key")
      ?.text.match(/^public_id=([0-9a-f]{64})$/m)?.[1] || ""
);

export const temporaryAccount = entityDocuments((rows) => {
  const document = rows.find(
    (row) => row.namespace === "entity" && row.name === "account-temporary.json"
  );
  const key = rows.find(
    (row) => row.namespace === "entity" && row.name === "account.key"
  );
  const id = key?.text.match(/^public_id=([0-9a-f]{64})$/m)?.[1];
  return document && id && JSON.parse(document.text).accounts.includes(id) ? id : "";
});

const accountNode = "https://api.waozi.xyz";

// Answer the account server's sign-up inside the test, so that no request
// reaches a live server. `more` may answer other requests with an object, or
// with a status and an object; what it leaves out is refused.
export async function answerSignUp({ command, onEvent }, more = () => undefined) {
  const seen = [];
  const answer = (request) => {
    const { method, url, postData } = request;
    const { pathname, searchParams } = new URL(url);
    if (method === "OPTIONS") {
      return [204, ""];
    }
    if (method === "GET" && pathname === "/api/v1/node") {
      return [200, { status: "ok", capabilities: ["sync", "account-password-v1"] }];
    }
    if (method === "GET" && pathname === "/api/v1/sync/challenge") {
      const nonce = "5c".repeat(32);
      return [200, { user_id_hash: searchParams.get("user_id"), nonce }];
    }
    if (method === "POST" && pathname === "/api/v1/account/password") {
      const body = JSON.parse(postData);
      seen.push(body);
      const now = Math.floor(Date.now() / 1000);
      return [
        200,
        {
          status: "ok",
          account_id: body.user_id_hash,
          auth_token: "test-token",
          expires_in_seconds: 3600,
          server_time: now,
          account_alias: body.username,
          profile_icon: 0
        }
      ];
    }
    const body = more(request);
    if (Array.isArray(body)) {
      return body;
    }
    return body ? [200, body] : [503, { error: "unavailable in this test" }];
  };
  onEvent(({ method, params }) => {
    if (method !== "Fetch.requestPaused") {
      return;
    }
    const [responseCode, body] = answer(params.request);
    command("Fetch.fulfillRequest", {
      requestId: params.requestId,
      responseCode,
      responseHeaders: [
        { name: "Content-Type", value: "application/json" },
        { name: "Access-Control-Allow-Origin", value: "*" },
        { name: "Access-Control-Allow-Headers", value: "*, Authorization" },
        {
          name: "Access-Control-Allow-Methods",
          value: "GET, POST, PUT, DELETE"
        }
      ],
      body: Buffer.from(body && JSON.stringify(body)).toString("base64")
    }).catch(() => {});
  });
  await command("Fetch.enable", {
    patterns: [{ urlPattern: accountNode + "/*" }]
  });
  return seen;
}

/** Fill in the sign-up dialog of a guest and send it. */
export async function signUp({ command, until, profileNode, profileButton }, name) {
  await profileButton("entity-create-account");
  for (const [field, text] of [
    ["entity-server-username", name],
    ["entity-server-new-password", "only for this test"]
  ]) {
    await until(() => profileNode(field), `Sign-up has no ${field}`);
    await profileButton(field);
    await command("Input.insertText", { text });
  }
  await profileButton("entity-server-sign-up");
}

export async function withGame(
  root,
  test,
  {
    width = 390,
    height = 844,
    asset = null,
    profileDirectory = null,
    moto = false,
    live = false
  } = {}
) {
  assert(!moto || (!live && !profileDirectory), "Moto requires an isolated offline run");
  const marker = `/moto-test-${randomUUID()}`;
  root = resolve(root);
  const missing = [];
  const server = createServer(async (request, response) => {
    const path = new URL(request.url, "http://localhost").pathname;
    if (moto) {
      response.setHeader("Content-Security-Policy", "connect-src 'self' blob: data:");
      if (path === marker) return response.writeHead(200, { "Content-Type": "text/html" }).end("<!doctype html><title>Shovey test</title><body style='background:#10192f'>");
    }
    if (path === "/favicon.ico") {
      return response.writeHead(204).end();
    }
    try {
      if (asset && (await asset(path, response))) {
        return;
      }
      const file = resolve(root, "." + (path === "/" ? "/index.html" : path));
      assert(file.startsWith(root + "/"));
      const body = await readFile(file);
      response
        .writeHead(200, {
          "Content-Type": types[extname(file)] || "application/octet-stream"
        })
        .end(body);
    } catch {
      missing.push(path);
      response.writeHead(404).end();
    }
  });
  const profile = moto ? null : profileDirectory || (await mkdtemp(join(tmpdir(), "shovey-web-")));
  if (profile) {
    await mkdir(profile, { recursive: true });
    await rm(join(profile, "DevToolsActivePort"), { force: true });
  }
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  const origin = `http://127.0.0.1:${server.address().port}`;
  const env = { ...process.env, HARMONY_DESKTOP_RECOVERY: "0" };
  for (const key of [
    "DISPLAY",
    "WAYLAND_DISPLAY",
    "XAUTHORITY",
    "DBUS_SESSION_BUS_ADDRESS",
    "SESSION_MANAGER",
    "GDK_DISPLAY"
  ]) {
    delete env[key];
  }
  const browser = moto ? null : spawn(
    process.env.CHROMIUM || "chromium",
    [
      "--headless",
      "--no-sandbox",
      "--disable-gpu",
      "--enable-unsafe-swiftshader",
      "--mute-audio",
      "--disable-dev-shm-usage",
      "--no-first-run",
      "--remote-debugging-port=0",
      `--user-data-dir=${profile}`,
      ...(live ? [] : [localOnly]),
      "about:blank"
    ],
    { env, detached: true, stdio: ["ignore", "ignore", "pipe"] }
  );
  const failures = [],
    pending = new Map(),
    listeners = [];
  let socket,
    serial = 0,
    frame = null,
    stderr = "";
  browser?.on("error", (error) => failures.push(error.message));
  browser?.stderr.on("data", (data) => {
    stderr = (stderr + data).slice(-2000);
  });
  const until = async (predicate, description, timeout = moto ? 90000 : 30000) => {
    for (let end = Date.now() + timeout; Date.now() < end && !failures.length;) {
      const value = await predicate();
      if (value) {
        return value;
      }
      await delay(60);
    }
    throw Error(
      `${description}; browser errors ${failures.join(" | ")}; missing ${missing}; last frame ${frame?.page}/${frame?.level}/${frame?.moves} at ${frame?.w}×${frame?.h}, pointer ${JSON.stringify(frame?.mouse)}`
    );
  };
  let phone, cleanOrigin, command;
  try {
    if (moto) {
      phone = await openMoto(origin + marker);
      socket = new WebSocket(phone.url);
    } else {
      const port = await until(async () => {
        try {
          return (await readFile(join(profile, "DevToolsActivePort"), "utf8")).split(
            "\n"
          )[0];
        } catch {
          if (browser.exitCode !== null) {
            throw Error(stderr);
          }
        }
      }, "Chromium did not start");
      const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
      socket = new WebSocket(
        targets.find((target) => target.type === "page").webSocketDebuggerUrl
      );
    }
    await new Promise((done, reject) => {
      socket.onopen = done;
      socket.onerror = reject;
    });
    socket.onmessage = (event) => {
      const message = JSON.parse(event.data);
      const waiter = pending.get(message.id);
      if (waiter) {
        pending.delete(message.id);
        waiter(message);
      }
      if (message.method === "Runtime.exceptionThrown") {
        failures.push(
          message.params.exceptionDetails.exception?.description ||
            message.params.exceptionDetails.text
        );
      }
      if (message.method === "Runtime.consoleAPICalled") {
        const line = message.params.args
          .map((argument) => argument.value ?? argument.description)
          .join(" ");
        if (line.startsWith("Shovey test frame ")) {
          frame = JSON.parse(line.slice(18));
        }
        if (
          message.params.type === "error" &&
          !line.startsWith("Failed to load resource:")
        ) {
          failures.push(line);
        }
      }
      for (const listen of listeners) {
        listen(message);
      }
    };
    command = async (method, params = {}) => {
      const id = ++serial;
      const message = await new Promise((done, reject) => {
        const timer = setTimeout(() => {
          pending.delete(id);
          reject(Error(method + " timed out"));
        }, moto ? 90000 : 20000);
        pending.set(id, (reply) => {
          clearTimeout(timer);
          done(reply);
        });
        socket.send(JSON.stringify({ id, method, params }));
      });
      assert(!message.error, JSON.stringify(message.error));
      return message.result;
    };
    const evaluate = async (expression) => {
      const reply = await command("Runtime.evaluate", {
        expression,
        returnByValue: true,
        awaitPromise: true
      }).catch((error) => {
        throw Error(
          `Browser evaluation failed for ${expression.trim().slice(0, 240)}`,
          { cause: error }
        );
      });
      assert(!reply.exceptionDetails, JSON.stringify(reply.exceptionDetails));
      return reply.result.value;
    };
    const screenPoints = async (points) => {
      if (!frame) return points;
      return evaluate(`(() => {
        const canvas = document.querySelector('#ziran-love-canvas');
        const bounds = canvas.getBoundingClientRect();
        return ${JSON.stringify(points)}.map(([x, y]) => [
          bounds.left + x * bounds.width / canvas.width,
          bounds.top + y * bounds.height / canvas.height
        ]);
      })()`);
    };
    const touch = (type, point) => command("Input.dispatchTouchEvent", {
      type, touchPoints: point ? [{ x: point[0], y: point[1], id: 0 }] : []
    });
    const swipe = async (x, y, dx, dy) => {
      assert(moto);
      const [start, end] = await screenPoints([[x, y], [x + dx, y + dy]]);
      // Send in order on one socket. Waiting for USB replies between events
      // can turn a short swipe into a 300 ms hold and repeat the move.
      await Promise.all([touch("touchStart", start), touch("touchMove", end), touch("touchEnd")]);
    };
    const sendPointer = async (type, x, y, buttons) => {
      if (moto && type === "mouseMoved" && !buttons) return;
      if (moto && type === "mouseReleased") return touch("touchEnd");
      [[x, y]] = await screenPoints([[x, y]]);
      if (moto) return touch(type === "mousePressed" ? "touchStart" : "touchMove", [x, y]);
      return command("Input.dispatchMouseEvent", {
        type,
        x,
        y,
        button: "left",
        buttons,
        clickCount: 1
      });
    };
    const click = async (x, y) => {
      await sendPointer("mouseMoved", x, y, 0);
      await sendPointer("mousePressed", x, y, 1);
      await delay(60);
      await sendPointer("mouseReleased", x, y, 0);
    };
    const key = async (name, code) => {
      for (const type of ["keyDown", "keyUp"]) {
        await command("Input.dispatchKeyEvent", {
          type,
          key: name,
          code: name,
          windowsVirtualKeyCode: code
        });
      }
    };
    const resize = async (width, height) => {
      await command("Emulation.setDeviceMetricsOverride", {
        width,
        height,
        deviceScaleFactor: 1,
        mobile: false
      });
      if (frame) {
        await evaluate("window.dispatchEvent(new Event('resize'))");
      }
    };
    await command("Runtime.enable");
    await command("Page.enable");
    if (moto) {
      await command("Network.enable");
      await command("Network.setBlockedURLs", { urls: ["https://*", "ws://*", "wss://*"] });
      await until(() => evaluate(`location.href === ${JSON.stringify(origin + marker)} && document.visibilityState === 'visible'`), "Test tab is hidden");
      assert(await evaluate("(async () => !(await indexedDB.databases()).length && !localStorage.length && !sessionStorage.length)()"), "Test origin is already in use");
      cleanOrigin = true;
    } else await resize(width, height);
    const page = async (name) => {
      const first = await until(
        () => frame?.page === name && frame,
        `Missing ${name} page`
      );
      if (moto) return first;
      const [currentWidth, currentHeight] = await evaluate("[innerWidth, innerHeight]");
      if (first.w === currentWidth && first.h === currentHeight) {
        return first;
      }
      await resize(currentWidth, currentHeight);
      return until(
        () =>
          frame?.page === name &&
          frame.w === currentWidth &&
          frame.h === currentHeight &&
          frame,
        `Missing ${name} at ${currentWidth}×${currentHeight}`
      );
    };
    // The old page can still send a frame after the command.
    const reload = async () => {
      await evaluate("window.oldPage = true");
      await command("Page.reload");
      await until(() => evaluate("!window.oldPage").catch(() => false), "The page did not reload");
      frame = null;
      return page("title");
    };
    const gameButton = async (id) => {
      const target = await until(
        () => frame?.targets.find((item) => item.id === id && item.visible),
        `Missing ${id} control`
      );
      await click(target.x + target.w / 2, target.y + target.h / 2);
    };
    const profileNode = (selector) =>
      frame?.profileControls.find((node) =>
        typeof selector === "string" ? node.id === selector : selector(node)
      );
    const profileButton = async (selector) => {
      for (let attempt = 0; attempt < 20; attempt++) {
        const node = profileNode(selector);
        const panel = frame?.profileFrame;
        if (node && panel && !node.disabled) {
          const x = panel.x + node.x + node.w / 2;
          const y = panel.y + node.y + node.h / 2;
          if (y >= panel.y && y < panel.y + panel.h) {
            await click(x, y);
            return;
          }
          // The page under the mouse scrolls.
          await sendPointer("mouseMoved", panel.x + panel.w / 2, panel.y + panel.h / 2, 0);
          await command("Input.dispatchMouseEvent", {
            type: "mouseWheel",
            x: panel.x + panel.w / 2,
            y: panel.y + panel.h / 2,
            deltaX: 0,
            deltaY: y < panel.y ? -320 : 320
          });
        }
        await delay(125);
      }
      const visible = frame?.profileControls.map(({ id, name }) => id || name);
      assert.fail(
        `Missing visible Entity control ${selector}; current controls ${JSON.stringify(visible)}`
      );
    };
    await test({
      origin,
      reload,
      command,
      evaluate,
      until,
      click,
      key,
      sendPointer,
      swipe,
      resize,
      missing,
      page,
      gameButton,
      profileNode,
      profileButton,
      inspect: () => frame,
      clear: () => {
        frame = null;
      },
      onEvent: (handler) => listeners.push(handler)
    });
    assert.deepEqual(failures, []);
  } catch (error) {
    if (failures.length) {
      error.message += `; Chromium errors ${JSON.stringify(failures)}`;
    }
    throw error;
  } finally {
    try {
      try {
        if (cleanOrigin) {
          await command("Page.navigate", { url: "about:blank" });
          await command("Storage.clearDataForOrigin", { origin, storageTypes: "indexeddb,local_storage,cache_storage" });
        }
      } finally {
        socket?.close();
        await phone?.close();
      }
      if (browser && browser.exitCode === null && browser.signalCode === null && browser.pid) {
        const exited = new Promise((done) => browser.once("exit", done));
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
    } finally {
      await new Promise((done) => server.close(done));
      if (profile && !profileDirectory) await rm(profile, { recursive: true, force: true });
    }
  }
}
