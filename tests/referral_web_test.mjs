// Use the current signed Entity client with the Mesh server's loopback fixture.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { cp, mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { basename, join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { publicAccount, temporaryAccount, withGame } from "./web_love_harness.mjs";

const web = process.env.WEB_PLAYER_PROBE;
assert(web, "Run sh tests/run_web_player_probe.sh referral_web_test");
const mesh =
  process.env.MESH_SERVER_ROOT ||
  fileURLToPath(new URL("../../../../../mesh-server/", import.meta.url));
const pageOrigin = "https://shovey.xyz";
const nodeOrigin = "https://api.waozi.xyz";
const work = await mkdtemp(join(tmpdir(), "shovey-referrals-"));
const report = join(work, "mesh.json");
const fixture = process.env.MESH_REFERRAL_FIXTURE;
const child = spawn(
  fixture || "make",
  fixture
    ? ["-test.run=^TestReferralBrowserFixture$", "-test.timeout=30m", "-test.v"]
    : ["test", "TEST_FLAGS=-run ^TestReferralBrowserFixture$ -count=1 -v -timeout=30m"],
  {
    cwd: mesh,
    env: {
      ...process.env,
      GOMAXPROCS: "2",
      CMAKE_BUILD_PARALLEL_LEVEL: "2",
      MESH_REFERRAL_FIXTURE_REPORT: report
    },
    detached: true,
    stdio: ["ignore", "pipe", "pipe"]
  }
);
let fixtureLog = "",
  startupError;
child.on("error", (error) => {
  startupError = error;
});
for (const output of [child.stdout, child.stderr]) {
  output.on("data", (bytes) => {
    fixtureLog = (fixtureLog + bytes).slice(-2500);
  });
}

async function waitFixture() {
  for (const deadline = Date.now() + 300000; Date.now() < deadline;) {
    if (startupError) {
      throw startupError;
    }
    assert.equal(child.exitCode, null, "Mesh fixture stopped: " + fixtureLog);
    try {
      return JSON.parse(await readFile(report, "utf8"));
    } catch (error) {
      if (error.code !== "ENOENT") {
        throw error;
      }
    }
    await delay(200);
  }
  assert.fail("Mesh fixture did not start: " + fixtureLog);
}

try {
  const metadata = await waitFixture();
  assert(
    metadata.synthetic && metadata.real_mldsa && metadata.authority === nodeOrigin
  );
  assert.match(metadata.url, /^http:\/\/127\.0\.0\.1:\d+$/);
  async function fixtureControl(path, body = {}) {
    const response = await fetch(metadata.url + "/fixture/" + path, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Fixture-Key": metadata.control_key
      },
      body: JSON.stringify(body)
    });
    assert(response.ok, `Fixture ${path} returned ${response.status}`);
    return response.json();
  }

  async function application(name, action, search = "") {
    await withGame(
      web,
      async (browser) => {
        const {
          origin,
          command,
          evaluate,
          until,
          page,
          gameButton,
          profileNode,
          profileButton,
          inspect,
          onEvent
        } = browser;
        const transport = [],
          errors = [],
          referralReplies = [];
        let held,
          claims = 0;
        const hidden = new Set([
          "content-length",
          "content-encoding",
          "transfer-encoding",
          "connection"
        ]);
        async function forward({ request, requestId }) {
          const url = new URL(request.url);
          const api = url.origin === nodeOrigin;
          if (!api && url.origin !== pageOrigin) {
            await command("Fetch.failRequest", {
              requestId,
              errorReason: "BlockedByClient"
            });
            return;
          }
          const claim =
            api &&
            url.pathname === "/api/v1/referrals/claim" &&
            request.method === "POST";
          if (claim) {
            claims++;
          }
          const headers = Object.fromEntries(
            Object.entries(request.headers).filter(
              ([key]) =>
                !["host", "connection", "content-length", "accept-encoding"].includes(
                  key.toLowerCase()
                )
            )
          );
          const base = api ? metadata.url : origin;
          const response = await fetch(new URL(url.pathname + url.search, base), {
            method: request.method,
            headers,
            redirect: "manual",
            body: ["GET", "HEAD"].includes(request.method)
              ? undefined
              : request.postData
          });
          const bytes = Buffer.from(await response.arrayBuffer());
          if (api && request.method !== "OPTIONS") {
            const reply = {
              path: url.pathname,
              search: url.search,
              status: response.status
            };
            if (
              url.pathname === "/api/v1/referrals/accepted" &&
              response.status === 200
            ) {
              reply.payload = JSON.parse(bytes.toString());
            }
            referralReplies.push(reply);
          }
          const pending =
            held &&
            !held.observed &&
            url.pathname === "/api/v1/referrals/accepted" &&
            request.method === "GET";
          if (pending) {
            assert.equal(response.status, 200);
            assert(
              bytes.toString().includes(held.person),
              "Delayed acceptance list did not belong to A"
            );
            held.observed = true;
            await held.gate;
          }
          try {
            await command("Fetch.fulfillRequest", {
              requestId,
              responseCode: response.status,
              responseHeaders: [...response.headers]
                .filter(([key]) => !hidden.has(key))
                .map(([name, value]) => ({ name, value })),
              body: bytes.toString("base64")
            });
          } catch (error) {
            if (
              !pending ||
              !/Invalid InterceptionId|Invalid interception|Invalid requestId/i.test(
                String(error)
              )
            ) {
              throw error;
            }
          } finally {
            if (pending) {
              held.completed = true;
            }
          }
        }
        onEvent(({ method, params }) => {
          if (method === "Fetch.requestPaused") {
            transport.push(forward(params).catch((error) => errors.push(error)));
          }
        });
        await command("Fetch.enable", { patterns: [{ urlPattern: "*" }] });
        await command("Page.navigate", { url: pageOrigin + "/" + search });
        const find = (id) => until(() => profileNode(id), `Missing ${id}`);
        const nameLike = (text) => profileNode((node) => node.name.includes(text));
        const referrals = async () => {
          if (inspect()?.page !== "profile") {
            await page("title");
            await gameButton("profile");
            await page("profile");
          }
          if (!profileNode("entity-invite-title")) {
            await profileButton("entity-invite-code");
          }
        };
        const create = async () => {
          await referrals();
          const signin = await find("entity-referrals-signin");
          await profileButton("entity-referrals-signin");
          await find("entity-create-account").catch((error) => {
            error.message += `; clicked ${JSON.stringify(signin)} in ${JSON.stringify(inspect()?.profileFrame)}; controls ${JSON.stringify(inspect()?.profileControls)}`;
            throw error;
          });
          await profileButton("entity-create-account");
          await profileButton("entity-account-confirm-action");
          const owner = await until(
            () => evaluate(publicAccount),
            "Actual signed account did not commit"
          );
          await find("entity-referrals-own-code");
          return owner;
        };
        const confirm = async (code) => {
          if (code) {
            await find("entity-referrals-invitation");
            await profileButton("entity-referrals-invitation");
            await command("Input.insertText", { text: code });
          }
          await find("entity-referrals-review");
          await profileButton("entity-referrals-review");
          assert(
            !profileNode("entity-referrals-gift"),
            "Review accepted without confirmation"
          );
          await find("entity-referrals-accept");
          const before = claims;
          await until(
            () => profileNode("entity-referrals-accept")?.disabled === false,
            "Claim never became available"
          );
          await profileButton("entity-referrals-accept");
          const gift = await find("entity-referrals-gift");
          assert.match(gift.name, /\b20\b/);
          assert.equal(claims, before + 1);
          assert(!profileNode("entity-referrals-review"));
        };
        const logout = async () => {
          const previous = await evaluate(publicAccount);
          await gameButton("Back");
          await profileButton("entity-sign-out");
          await profileButton("entity-account-confirm-action");
          await until(async () => {
            const next = await evaluate(temporaryAccount);
            return next && next !== previous;
          }, "Sign-out did not start a separate temporary account");
          await find("entity-create-account");
          assert(!profileNode("entity-referrals-gift"));
        };
        const delayAccepted = (person) => {
          assert(!held);
          let release;
          const gate = new Promise((resolve) => {
            release = resolve;
          });
          held = { gate, release, person, observed: false, completed: false };
          return {
            seen: () =>
              until(() => held.observed, "A did not request an accepted list"),
            release: async () => {
              release();
              await until(() => held.completed, "A’s delayed response did not finish");
            }
          };
        };
        try {
          await action({
            ...browser,
            referrals,
            create,
            confirm,
            logout,
            delayAccepted,
            find,
            nameLike,
            accepted: () =>
              referralReplies.filter((reply) => reply.payload).at(-1)?.payload.accepted,
            claims: () => claims
          });
          assert.deepEqual(
            browser.missing,
            [],
            "The package did not deliver all requested resources"
          );
        } catch (error) {
          const controls = inspect()?.profileControls?.map(
            ({ id, name, value, disabled }) => ({ id, name, value, disabled })
          );
          throw new Error(
            `${error.message}; referral replies ${JSON.stringify(referralReplies)}; controls ${JSON.stringify(controls)}`,
            { cause: error }
          );
        } finally {
          held?.release();
          await Promise.all(transport);
        }
        assert.deepEqual(errors, [], "Browser fixture transport failed");
      },
      { width: 900, height: 1200, profileDirectory: join(work, name) }
    );
  }

  let inviter, invitation, friend, upstreamCode;
  await application(
    "inviter",
    async (driver) => {
      const title = await driver.page("title");
      assert(
        title.preloads > 0,
        "The running player did not verify its preloaded asset bytes"
      );
      inviter = await driver.create();
      invitation = (await fixtureControl("seed", { account_id: inviter, count: 1 }))
        .code;
    },
    "?test-preloads"
  );
  await application(
    "friend",
    async (driver) => {
      await driver.page("profile");
      await driver.until(
        () => driver.nameLike(`Pending invitation ${invitation}`),
        "Direct invitation link was not handed off"
      );
      friend = await driver.create();
      assert.notEqual(friend, inviter);
      assert.equal(driver.claims(), 0, "Opening an invite or signing up sent a claim");
      await driver.confirm();
    },
    "?ref=" + encodeURIComponent(invitation)
  );
  await cp(join(work, "friend"), join(work, "friend-device"), {
    recursive: true,
    filter: (path) =>
      !["SingletonCookie", "SingletonLock", "SingletonSocket"].includes(basename(path))
  });
  await application("friend-device", async (driver) => {
    await driver.referrals();
    assert.equal(await driver.evaluate(publicAccount), friend);
    await driver.find("entity-referrals-bound");
    assert(
      !driver.profileNode("entity-referrals-review"),
      "The second browser offered a duplicate claim"
    );
  });
  await application("inviter", async (driver) => {
    await driver.referrals();
    const person = await driver.find("entity-referrals-accepted-" + friend);
    assert.equal(person.name, friend.slice(0, 12));
    const acceptedAt = await driver.find("entity-referrals-accepted-date-" + friend);
    assert.match(acceptedAt.name, /^\d{4}-\d{2}-\d{2}$/);
  });
  await application("upstream", async (driver) => {
    await driver.create();
    upstreamCode = (await driver.find("entity-referrals-own-code")).name;
    assert(upstreamCode && upstreamCode !== invitation);
  });
  await application("inviter", async (driver) => {
    await driver.referrals();
    await driver.until(
      () => driver.profileNode("entity-referrals-accepted-" + friend),
      "A lost its accepted friend before the account switch"
    );
    await driver.confirm(upstreamCode);
    const claims = driver.claims();
    await driver.gameButton("Back");
    await driver.find("entity-invite-code");
    const pending = driver.delayAccepted(friend);
    await driver.referrals();
    await pending.seen();
    await driver.logout();
    const replacement = await driver.create();
    assert.notEqual(replacement, inviter);
    assert.notEqual((await driver.find("entity-referrals-own-code")).name, invitation);
    const assertScope = () => {
      for (const id of ["gift", "bound", "review", "accept"]) {
        assert(!driver.profileNode("entity-referrals-" + id));
      }
      assert(
        !driver.profileNode("entity-referrals-accepted-" + friend),
        "A’s accepted list appeared under B"
      );
      assert(
        !driver.profileNode("entity-referrals-invitation")?.value.includes(upstreamCode)
      );
      assert.equal(
        driver.claims(),
        claims,
        "A’s confirmation repeated after account switch"
      );
    };
    assertScope();
    await pending.release();
    for (let frame = 0; frame < 20; frame++) {
      assertScope();
      await delay(100);
    }
    await driver.until(
      () => driver.accepted()?.length === 0,
      "B’s own empty list did not load"
    );
  });
  await fixtureControl("stop");
  console.log(
    "Current Chromium Shovey: signed signup, explicit 20 Dew, accepted friend and date, cross-browser binding, logout and delayed account scope passed"
  );
} finally {
  if (child.exitCode === null && child.signalCode === null && child.pid) {
    const exited = new Promise((resolve) => child.once("exit", resolve));
    const stop = (signal) => {
      try {
        process.kill(-child.pid, signal);
      } catch (error) {
        if (error.code !== "ESRCH") {
          throw error;
        }
      }
    };
    stop("SIGTERM");
    const timer = setTimeout(() => stop("SIGKILL"), 2000);
    await exited;
    clearTimeout(timer);
  }
  await rm(work, { recursive: true, force: true });
}
