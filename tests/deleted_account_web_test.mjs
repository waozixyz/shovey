// Deletes accounts in the browser game against a Mesh server on this machine.
// MESH_SERVER names a built server; no request leaves the machine.
import assert from "node:assert/strict";
import { spawn, execFileSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import { cp, mkdtemp, readFile, rm } from "node:fs/promises";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import {
  entityDocuments,
  publicAccount,
  saveRecord,
  signUp,
  temporaryAccount,
  withGame
} from "./web_love_harness.mjs";

const root = process.env.WEB_PLAYER_PROBE;
const mesh = process.env.MESH_SERVER;
assert(root && mesh, "Set WEB_PLAYER_PROBE and MESH_SERVER");
const node = "https://api.waozi.xyz";
// One address for every start, as saved data belongs to an address.
const home = "https://shovey.xyz";
const source = new URL("../levels/approved.json", import.meta.url);
const [firstLevel, secondLevel] = JSON.parse(await readFile(source)).levels;
const arrows = [
  ["ArrowLeft", 37],
  ["ArrowUp", 38],
  ["ArrowRight", 39],
  ["ArrowDown", 40]
];

const work = await mkdtemp(join(tmpdir(), "shovey-deleted-"));
const port = await new Promise((done) => {
  const probe = createServer().listen(0, "127.0.0.1", () => {
    const { port } = probe.address();
    probe.close(() => done(port));
  });
});
const local = `http://127.0.0.1:${port}`;
const database = join(work, "mesh.db");
let log = "";
const server = spawn(mesh, [], {
  env: {
    PATH: "/usr/bin:/bin",
    HOME: work,
    MESH_ADDR: `127.0.0.1:${port}`,
    MESH_BASE_URL: node,
    MESH_DB: database,
    MESH_LAN_DISCOVERY: "0",
    MESH_LAN_ONLY: "1",
    MESH_LAN_NETWORKS: "127.0.0.1/8",
    MESH_NODE_SYNC_INTERVAL_SECONDS: "0",
    MESH_NODE_IDENTITY_KEY_FILE: join(work, "node.key"),
    MESH_ACCOUNT_PASSWORDS: "1",
    MESH_TOKEN_SECRET_HEX: randomBytes(32).toString("hex")
  },
  stdio: ["ignore", "pipe", "pipe"]
});
for (const output of [server.stdout, server.stderr]) {
  output.on("data", (bytes) => (log = (log + bytes).slice(-3000)));
}

const rows = (sql) =>
  execFileSync("sqlite3", ["-readonly", "-cmd", ".timeout 3000", database, sql], {
    encoding: "utf8"
  }).trim();
const users = () => rows("SELECT user_id_hash FROM server_users ORDER BY 1");

/** Serves the game under its address, sends its account requests to the local
 * server and keeps a list of them. */
async function forward({ origin, command, onEvent }, seen, offline = false) {
  onEvent(({ method, params }) => {
    if (method !== "Fetch.requestPaused") {
      return;
    }
    const { request, requestId } = params;
    const url = new URL(request.url);
    const account = url.origin === node;
    if (account ? offline : url.origin !== home) {
      command("Fetch.failRequest", { requestId, errorReason: "BlockedByClient" }).catch(
        () => {}
      );
      return;
    }
    if (account) {
      seen.push({
        method: request.method,
        path: url.pathname + url.search,
        text: request.url + JSON.stringify(request.headers) + (request.postData || "")
      });
    }
    const headers = Object.fromEntries(
      Object.entries(request.headers).filter(
        ([key]) => !/^(host|connection|content-length|accept-encoding)$/i.test(key)
      )
    );
    const answer = async () => {
      if (request.method === "OPTIONS") {
        return [204, Buffer.alloc(0), "text/plain"];
      }
      const reply = await fetch((account ? local : origin) + url.pathname + url.search, {
        method: request.method,
        headers,
        body: request.method === "GET" ? undefined : request.postData
      });
      return [
        reply.status,
        Buffer.from(await reply.arrayBuffer()),
        reply.headers.get("content-type") || "application/json"
      ];
    };
    answer()
      .then(([responseCode, body, type]) =>
        command("Fetch.fulfillRequest", {
          requestId,
          responseCode,
          responseHeaders: [
            { name: "Content-Type", value: type },
            { name: "Access-Control-Allow-Origin", value: "*" },
            { name: "Access-Control-Allow-Headers", value: "*, Authorization" },
            { name: "Access-Control-Allow-Methods", value: "GET, POST, PUT, DELETE" }
          ],
          body: body.toString("base64")
        })
      )
      .catch(() => {});
  });
  await command("Fetch.enable", { patterns: [{ urlPattern: "*" }] });
}

const steps = (name) => console.log("  " + name);

async function profile(browser) {
  await browser.gameButton("profile");
  await browser.page("profile");
}

async function deleteAccount(browser, button) {
  await profile(browser);
  await browser.profileButton(button);
  await browser.until(
    () => browser.profileNode("entity-server-delete"),
    "No question before the deletion"
  );
  await browser.profileButton("entity-server-delete");
}

async function solve({ evaluate, key, inspect, until }, route) {
  await evaluate("document.querySelector('#ziran-love-canvas').focus()");
  for (let move = 0; move < route.length; move++) {
    await key(...arrows[(Number(route[move]) + (inspect().grid.wide ? 3 : 0)) % 4]);
    await until(
      () => inspect()?.moves > move || inspect()?.page !== "play",
      `Move ${move + 1} was not taken`
    );
  }
}

async function playOffline(browser, detour) {
  const { command, page, gameButton, inspect, until } = browser;
  await forward(browser, [], true);
  await command("Page.navigate", { url: home + "/" });
  await page("title");
  await gameButton("levels");
  await page("levels");
  await gameButton("level-2");
  await page("play");
  await until(() => inspect()?.grid, "No second board");
  await solve(browser, detour + secondLevel.solution);
  await until(() => inspect()?.labels.includes("Level 2 complete"), "Offline win missing");
}

async function checkStars(browser, owner, expectedMoves, offline) {
  const { command, page, gameButton, inspect, until, evaluate } = browser;
  await forward(browser, [], offline);
  await command("Page.navigate", { url: home + "/" });
  await page("title");
  assert.equal(await evaluate(publicAccount), owner);
  await gameButton("levels");
  await page("levels");
  const directory = inspect().saveRoot;
  let hash = 2166136261;
  for (const char of `earned.shovey.classic.account.${owner}.v1`) {
    hash = Math.imul(hash ^ char.charCodeAt(0), 16777619) >>> 0;
  }
  const record = saveRecord(`local.result.${hash}.2`, directory);
  await until(async () => JSON.parse(await evaluate(record))?.moves === expectedMoves,
    `Expected ${expectedMoves} moves on level 2`);
  const expected = expectedMoves === secondLevel.solution.length ? 3 : 2;
  await until(() => {
    const frame = inspect();
    const tile = frame.targets.find(({ id }) => id === "level-2");
    return tile && frame.stars.filter(({ x, y, earned }) => earned &&
      x > tile.rawX && x < tile.rawX + tile.rawW &&
      y > tile.rawY && y < tile.rawY + tile.rawH).length === expected;
  }, `Expected ${expected} stars on level 2`);
}

async function unnamedAccount(browser) {
  const { command, evaluate, until, page, gameButton, inspect } = browser;
  const seen = [];
  await forward(browser, seen);
  await command("Page.navigate", { url: home + "/" });
  await page("title");
  const directory = inspect().saveRoot;
  // What an account earned, without the time of its last change.
  const earned = async (owner) => {
    const text = await evaluate(
      saveRecord(`earned.shovey.classic.account.${owner}.v1`, directory)
    );
    return text && JSON.stringify({ ...JSON.parse(text).earned, updated_at: 0 });
  };
  const first = await until(() => evaluate(temporaryAccount), "No temporary account");
  await until(() => users() === first, "The first account never reached the server");
  await until(() => earned(first), "The campaign did not bind to the account");
  const empty = await earned(first);

  await gameButton("levels");
  await page("levels");
  await gameButton("level-1");
  await page("play");
  await until(() => inspect()?.grid, "No board");
  if (inspect().targets.some(({ id }) => id === "Not now")) {
    await gameButton("Not now");
  }
  await gameButton("Swipe and tap");
  await gameButton("guide-continue");
  await solve(browser, firstLevel.solution);
  await until(async () => {
    const record = await earned(first);
    return record && record !== empty;
  }, "The solved level was not recorded");
  const won = await earned(first);
  steps("solved a level on the first account");

  await command("Page.navigate", { url: home + "/" });
  await delay(1000);
  browser.clear();
  await page("title");
  await deleteAccount(browser, "entity-delete-unnamed");
  const second = await until(async () => {
    const owner = await evaluate(temporaryAccount);
    return owner && owner !== first && owner;
  }, "The game has no account on the device after the deletion");
  assert.equal(users(), "", "The deleted account is still on the server");
  await until(
    async () => (await earned(second)) === won,
    "The progress did not stay on the device"
  );
  steps("deleted; the progress stays on the device");

  const quiet = async (what) => {
    await delay(15000);
    const named = seen.filter(({ text }) => text.includes(second));
    assert.deepEqual(named, [], `${what}: the device's account was sent`);
    const sent = seen.slice(mark).filter(({ method }) => !/GET|OPTIONS/.test(method));
    assert.deepEqual(sent, [], `${what}: something was uploaded`);
    assert.equal(users(), "", `${what}: an account appeared on the server`);
  };
  const mark = seen.length;
  await quiet("After the deletion");
  browser.clear();
  await command("Page.reload");
  await page("title");
  await quiet("After a restart");
  assert.equal(await evaluate(temporaryAccount), second, "A restart changed the account");
  steps(
    `nothing uploaded, also after a restart; other reads: ${JSON.stringify([
      ...new Set(seen.slice(mark).map(({ method, path }) => method + " " + path))
    ])}`
  );

  await profile(browser);
  assert(
    !browser.profileNode("entity-delete-unnamed"),
    "Offers to delete an account that no server has"
  );
  await signUp(browser, "deletedtest");
  await until(() => users() === second, "Signing up did not reach the server");
  await until(
    () => Number(rows("SELECT COUNT(*) FROM server_encrypted_records")) > 0,
    "The kept progress was not uploaded after signing up"
  ).catch((error) => {
    error.message += "; tables " + rows("SELECT group_concat(name) FROM sqlite_master WHERE type='table'");
    throw error;
  });
  assert.equal(await evaluate(publicAccount), second);
  assert.equal(await evaluate(temporaryAccount), "");
  assert.equal(await earned(second), won);
  steps("signed up; the progress reaches the server");
  await delay(1500);
  return second;
}

async function openEditor(browser, owner) {
  await forward(browser, []);
  await browser.command("Page.navigate", { url: home + "/?test-editor=1" });
  await browser.page("editor");
  assert.equal(await browser.evaluate(publicAccount), owner);
}

async function syncDraft(first, second, owner) {
  await openEditor(first, owner);
  await openEditor(second, owner);
  await second.gameButton("Levels");
  await second.page("editor_levels");
  // Loopback HTTP interception does not forward the live WebSocket hints.
  // Allow a full 60-second Entity pull interval plus startup and write time.
  const pullTimeout = 90000;
  const row = (name) => second.inspect().text.find((item) => item.label === name);
  await second.until(() => row("New level"), "Editor catalog did not open");
  assert(!row("Level 1"));
  await first.gameButton("Classic");
  await first.page("editor_edit");
  const stored = entityDocuments((rows) =>
    rows.some((row) => row.name.startsWith("level-record."))
  );
  await first.until(() => first.evaluate(stored), "New draft never reached local Entity storage");
  steps("saved a Classic draft in local Entity storage");
  await second.until(() => second.evaluate(stored), "New draft never synced to Entity", pullTimeout);
  await second.until(() => row("Level 1"), "Synced draft missing from the editor list");
  steps("created a Classic draft and saw it in the other editor");
  await first.gameButton("Name this level");
  await first.command("Input.insertText", { text: "River" });
  await first.key("Enter", 13);
  await first.until(() => first.inspect().labels.includes("River"), "Rename did not commit");
  steps("renamed the draft in the first editor");
  const edited = await second.until(
    () => row("River"), "Rename never reached the other profile", pullTimeout
  );
  await second.click(edited.x + edited.w / 2, edited.y + edited.h / 2);
  await second.page("editor_edit");
  await second.gameButton("Delete");
  await second.gameButton("Delete now");
  await second.page("editor_levels");
  steps("deleted the renamed draft in the second editor");
  await first.until(
    () => first.inspect().page === "editor_levels", "Deleted draft stayed open", pullTimeout
  );
  for (const browser of [first, second]) {
    assert(browser.inspect().labels.includes("New level"));
    assert(!browser.inspect().labels.includes("River"));
  }
  steps("synced the rename and removed the open draft from both editors");
}

async function deleteNamed(browser) {
  const { command, evaluate, until, page } = browser;
  await forward(browser, []);
  await command("Page.navigate", { url: home + "/" });
  await page("title");
  await deleteAccount(browser, "entity-delete-account");
  await until(() => users() === "", "The account is still on the server");
  await until(() => evaluate(temporaryAccount), "No account on the device afterwards");
  await delay(1000);
  steps("deleted the named account on one device");
}

async function restoreOnOther(browser, owner) {
  const { command, evaluate, until, page, profileNode, profileButton } = browser;
  await forward(browser, []);
  await command("Page.navigate", { url: home + "/" });
  await page("title");
  await delay(8000);
  assert.equal(users(), "", "Another device started the deleted account again");
  assert.equal(await evaluate(publicAccount), owner, "The other device lost its account");
  await profile(browser);
  await until(
    () => profileNode("entity-restore-account"),
    "The other device does not ask whether to restore"
  );
  assert(profileNode((item) => /This account was deleted/.test(item.name)));
  if (process.env.SHOT) {
    const { data } = await command("Page.captureScreenshot", { format: "png" });
    const { writeFile } = await import("node:fs/promises");
    await writeFile(process.env.SHOT, Buffer.from(data, "base64"));
  }
  await profileButton("entity-restore-account");
  await until(() => users() === owner, "Restore did not bring the account back");
  steps("the other device asked, and restored it");
}

try {
  for (let tries = 0; ; tries++) {
    try {
      if ((await fetch(local + "/api/v1/node")).ok) {
        break;
      }
    } catch {}
    assert(tries < 100 && server.exitCode === null, "The server did not start: " + log);
    await delay(100);
  }
  const one = join(work, "one"),
    two = join(work, "two");
  let owner;
  const start = { profileDirectory: one };
  await withGame(root, async (browser) => (owner = await unnamedAccount(browser)), start);
  // Chromium's lock belongs to the first folder.
  await cp(one, two, {
    recursive: true,
    filter: (path) => !/\/Singleton[A-Za-z]+$/.test(path)
  });
  // Same account, different offline wins. Reopen each profile before reconnecting
  // so neither the move count nor the stars can come from an in-memory result.
  const other = { profileDirectory: two };
  const par = secondLevel.solution.length;
  const detour = "02020202";
  await withGame(root, (browser) => playOffline(browser, detour), start);
  await withGame(root, (browser) => playOffline(browser, ""), other);
  await withGame(root, (browser) => checkStars(browser, owner, par + detour.length, true), start);
  await withGame(root, (browser) => checkStars(browser, owner, par, true), other);
  await withGame(root, async (better) => {
    await checkStars(better, owner, par, false);
    await withGame(root, (browser) => checkStars(browser, owner, par, false), start);
  }, other);
  await withGame(root, (browser) => checkStars(browser, owner, par, true), other);
  steps("both offline wins converged to the fewest moves and three stars");
  await withGame(root, (first) =>
    withGame(root, (second) => syncDraft(first, second, owner), other), start);
  await withGame(root, deleteNamed, start);
  await withGame(root, (browser) => restoreOnOther(browser, owner), {
    profileDirectory: two
  });
  console.log("Browser deletion: progress kept, nothing uploaded, restored only on request");
} catch (error) {
  error.message += "\nServer: " + log.slice(-800);
  throw error;
} finally {
  server.kill("SIGTERM");
  await rm(work, { recursive: true, force: true });
}
