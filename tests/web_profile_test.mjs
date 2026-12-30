import assert from "node:assert/strict";
import {
  answerSignUp,
  entityDocuments,
  publicAccount,
  temporaryAccount,
  saveRecord,
  signUp,
  withGame
} from "./web_love_harness.mjs";

const root = process.env.WEB_PLAYER_PROBE;
assert(root, "Run sh tests/run_web_player_probe.sh web_profile_test");
const classicRecords = entityDocuments((rows) =>
  rows
    .filter(
      (row) =>
        row.name.startsWith("game-progress.") &&
        row.text.includes('"game":"shovey.classic"')
    )
    .map((row) => [row.name, row.text])
    .sort()
);

await withGame(
  root,
  async (browser) => {
    const {
      origin,
      command,
      evaluate,
      until,
      page,
      gameButton,
      key,
      profileNode,
      profileButton,
      inspect,
      clear
    } = browser;
    const signUps = await answerSignUp(browser);
    const label = (text) => profileNode((node) => node.name === text);
    const open = async () => {
      await gameButton("profile");
      const frame = await page("profile");
      assert.deepEqual(frame.profileFrame, { x: 0, y: 0, w: frame.w, h: frame.h });
      assert(!frame.labels.includes("Profile"), "Game duplicated the Entity title");
      assert.equal(
        frame.profileControls.filter(({ name }) => name === "Profile").length,
        1
      );
      assert.equal(frame.targets.filter(({ id }) => id === "Back").length, 1);
    };
    const start = async () => {
      await command("Page.navigate", { url: origin + "/?test-preloads=1" });
      await page("title");
      await open();
      await until(
        () => profileNode("entity-create-account"),
        "Guest account controls did not appear"
      );
      assert(!label("Name") && !label("Intention"));
      assert(!profileNode("entity-sign-out"));
      return until(
        () => evaluate(temporaryAccount),
        "Hidden account was not persisted"
      );
    };
    const original = await start();
    if (process.env.WEB_FAIL_STORAGE) {
      await evaluate(`(() => {
        window.accountRefusals = 0;
        const put = IDBObjectStore.prototype.put;
        IDBObjectStore.prototype.put = function (row, ...args) {
          const request = put.call(this, row, ...args);
          if (this.transaction.db.name === "ziran-documents" && this.name === "documents" &&
              row?.name === "account-temporary.json") {
            this.transaction.addEventListener("abort", () => window.accountRefusals++);
            this.transaction.abort();
          }
          return request;
        };
      })()`);
    }
    await signUp(browser, "shoveytest");
    if (process.env.WEB_FAIL_STORAGE) {
      await until(
        () => evaluate("window.accountRefusals > 0"),
        "Signup did not attempt to promote the temporary account"
      );
      await until(
        () =>
          profileNode("entity-server-error") &&
          label("Could not save the account change."),
        "A refused account write was not reported"
      ).catch((error) => {
        error.message += `; controls ${JSON.stringify(inspect()?.profileControls)}`;
        throw error;
      });
      assert.equal(
        await evaluate(temporaryAccount),
        original,
        "Failed signup lost the temporary account"
      );
      assert(!profileNode("entity-sign-out"), "Failed signup connected the account");
      assert(
        profileNode("entity-server-sign-up")?.disabled === false,
        "Failed signup left the guest unable to retry"
      );
      console.log("Browser kept the temporary account after refusing signup");
      return;
    }

    await until(
      () => profileNode("entity-account-notice") || profileNode("entity-sign-out"),
      "Signup never confirmed"
    );
    const owner = await until(
      () => evaluate(publicAccount),
      "Confirmed account did not commit to IndexedDB"
    );
    assert.equal(owner, original, "Signup replaced the temporary account");
    assert.deepEqual(
      signUps.map((sent) => [sent.user_id_hash, sent.username]),
      [[original, "shoveytest"]]
    );
    assert(!JSON.stringify(signUps).includes("only for this test"));
    assert.equal(await evaluate(temporaryAccount), "");
    clear();
    await command("Page.reload");
    await page("title");
    await open();
    await until(
      () => profileNode("entity-sign-out"),
      "Persisted account was not restored"
    );
    assert.equal(await evaluate(publicAccount), owner);
    await profileButton("entity-dew");
    await until(
      () => label("Dew balance"),
      "Profile did not render inline Dew",
      10000
    ).catch((error) => {
      error.message += `; profile controls ${JSON.stringify(inspect()?.profileControls.map(({ name, role }) => [name, role]))}`;
      throw error;
    });
    if (process.env.WEB_VERIFY_NODE) {
      await until(
        () => profileNode((node) => /^\d+(?:\.\d+)? Dew$/.test(node.name)),
        "The node did not confirm the inline Dew balance"
      );
    }
    assert(!profileNode("entity-dew-amount"));
    assert(!profileNode((node) => /Monero|XMR|Refresh/.test(node.name)));
    await profileButton("entity-buy-dew");
    await until(
      () => profileNode("entity-dew-amount"),
      "Buy Dew did not show payment options"
    );
    await gameButton("Back");
    await until(() => profileNode("entity-buy-dew"), "Buy Dew did not return to Dew");
    await gameButton("Back");
    await until(
      () => profileNode("entity-invite-code"),
      "Dew did not return to Profile"
    );
    const before = await evaluate(classicRecords);
    assert.deepEqual(before, [], "A new account already has Classic progress");
    await gameButton("Back");
    await page("title");
    await gameButton("levels");
    await page("levels");
    await gameButton("level-1");
    await page("play");
    await until(() => inspect()?.grid, "Classic did not show its first board");
    // The cards appear one after the other once the page has faded in.
    await until(async () => {
      const card = inspect()?.targets.find(
        ({ id, visible }) => visible && ["Not now", "Swipe and tap", "guide-continue"].includes(id)
      );
      if (card) {
        const frame = inspect();
        await gameButton(card.id);
        await until(() => inspect() !== frame, `Classic did not dismiss ${card.id}`);
        return false;
      }
      return inspect()?.grid && inspect().topic < 0 && inspect().targets.length > 1;
    }, "Classic setup still covers the board");
    await evaluate("document.querySelector('#ziran-love-canvas').focus()");
    await key("ArrowLeft", 37);
    // The save follows the picture of the step.
    const moved = await until(() => {
      const frame = inspect(), at = frame?.campaign.indexOf("P");
      return frame?.moves === 1 && parseInt(frame.campaign.slice(at + 12, at + 20), 16) === 1 && frame;
    }, "Classic did not accept and save a real move");
    const directory = moved.saveRoot;
    const campaign = moved.campaign;
    assert.match(campaign, /^C[1-6]/);
    const header = /^C[56]/.test(campaign) ? 6 : 4;
    const state = header + (header === 6 ? 1000 : 175);
    assert.equal(parseInt(campaign.slice(state + 12, state + 20), 16), 1);
    await until(
      async () =>
        (await evaluate(saveRecord("local.campaign", directory))) === campaign,
      "Classic’s move did not commit to IndexedDB"
    );
    assert.equal(parseInt(campaign.slice(2, header), 16), 1);
    assert.deepEqual(
      await evaluate(classicRecords),
      before,
      "Opening Classic wrote unearned account progress"
    );
    await gameButton("assets/shovey/controls/back.png");
    const initialLevels = await page("levels");
    const lastCard = (frame) =>
      Math.max(
        ...frame.labels
          .slice(2)
          .filter((label) => /^\d+$/.test(label))
          .map(Number)
      );
    await command("Input.dispatchMouseEvent", {
      type: "mouseWheel",
      x: 195,
      y: 500,
      deltaX: 0,
      deltaY: 2200
    });
    await until(
      () => lastCard(inspect()) > lastCard(initialLevels),
      "Scrolling did not reveal later level cards"
    );
    assert(
      (await evaluate(saveRecord("local.campaign", directory))) === campaign,
      "Scrolling changed the device checkpoint"
    );
    assert.deepEqual(
      await evaluate(classicRecords),
      before,
      "Scrolling wrote account progress"
    );
    await gameButton("back");
    await page("title");

    const unlocked =
      campaign.slice(0, 2) + "2".padStart(header - 2, "0") + campaign.slice(header);
    await command("Page.navigate", { url: origin + "/checkpoint.html" });
    await until(
      () =>
        evaluate(
          "location.pathname === '/checkpoint.html' && document.readyState === 'complete'"
        ),
      "Player still holds the previous device checkpoint"
    );
    await evaluate(`new Promise((resolve, reject) => {
    const request = indexedDB.open('/ziran-save');
    request.onerror = () => reject(request.error);
    request.onsuccess = () => {
      const db = request.result, tx = db.transaction('FILE_DATA', 'readwrite');
      const key = ${JSON.stringify(directory + "/local.campaign")};
      tx.objectStore('FILE_DATA').put({mode: 33206, timestamp: new Date(), contents: new TextEncoder().encode(${JSON.stringify(unlocked)})}, key);
      tx.oncomplete = () => { db.close(); resolve(); };
      tx.onerror = () => { db.close(); reject(tx.error); };
    };
  })`);
    assert.equal(await evaluate(saveRecord("local.campaign", directory)), unlocked);
    clear();
    await command("Page.navigate", { url: origin + "/" });
    await page("title");
    assert(
      !inspect().targets.some(({ id }) =>
        ["next-cover", "previous-cover", "Open"].includes(id)
      )
    );
    assert(!inspect().art.some((path) => path.includes("shovey-editor")));
    assert.equal(
      await evaluate(saveRecord("local.campaign", directory)),
      unlocked,
      "Returning to the public title changed Classic progress"
    );
    assert.deepEqual(
      await evaluate(classicRecords),
      before,
      "Returning to the public title published device-only unlocks"
    );
    await gameButton("missions");
    const missions = await page("rewards");
    assert(
      missions.targets.some(({ id }) => id === "Claim"),
      "An unfinished board blocked the login reward after reload"
    );
    console.log(
      "Shovey browser profile: durable signup, inline Dew, device-only browsing and game-only title passed"
    );
  },
  {
    asset(path, response) {
      if (path !== "/checkpoint.html") {
        return false;
      }
      response.writeHead(200, { "Content-Type": "text/html" }).end("<!doctype html>");
      return true;
    }
  }
);
