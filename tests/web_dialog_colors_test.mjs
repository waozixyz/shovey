import assert from "node:assert/strict";
import { mkdir, readdir, readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { decodePng, edgeContrast, hex, inkOnGround } from "./screen_picture.mjs";
import { answerSignUp, signUp, withGame } from "./web_love_harness.mjs";

const root = process.env.WEB_PLAYER_PROBE;
assert(root, "Run sh tests/run_web_player_probe.sh web_dialog_colors_test");
const pictures = process.env.WEB_DIALOG_PICTURES;
const TEXT = 4.5,
  EDGE = 3;
const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

/** Pages, cards and dialogs of the game, from its source. */
async function gameDialogs() {
  const player = await read("../game/player.lua");
  const table = player.match(/\nlocal pages = \{\n([\s\S]*?)\n\}/)[1];
  const pages = [...table.matchAll(/(?:^|[\s,])(\w+) = (?:\{ draw|\w+[,\n])/gm)].map(
    (match) => match[1]
  );
  for (const match of player.matchAll(/pages\.(editor\w*) = \{ draw/g)) pages.push(match[1]);
  const drawn = player.match(/\nfunction love\.draw\(\)([\s\S]*?)\nend\n/)[1];
  const board = (await read("../game/play/shovey_view.lua")).match(
    /\nfunction play\.draw\(view\)([\s\S]*?)\nend\n/
  )[1];
  const cards = [
    ...(drawn + board).matchAll(/\b([a-z]\w*\.(?:draw|choose))\(view[,)]/g)
  ].map((match) => match[1]);
  const tabs = (await read("../game/shop/shop_view.lua"))
    .match(/for index, tab in ipairs\(\{([^}]*)\}/)[1]
    .match(/\w+/g)
    .map((tab) => "shop " + tab);
  return [
    ...new Set([...tabs, ...pages.filter((name) => name !== "draw"), ...cards])
  ].sort();
}

const problems = [];

async function sweep(browser, mode) {
  const { origin, command, evaluate, until, page, inspect } = browser;
  const { profileNode, profileButton } = browser;
  await answerSignUp(browser);
  const load = async (path) => {
    browser.clear();
    await command("Page.navigate", { url: origin + path });
    // The canvas takes the window's size only once its first frame is up.
    await until(inspect, "The game did not start", 120000);
    await new Promise((done) => setTimeout(done, 500));
    return page("title");
  };
  if (pictures) {
    await mkdir(pictures, { recursive: true });
  }
  const states = (await load("/")).states.split(",");
  for (const name of await gameDialogs()) {
    if (!states.includes(name)) {
      problems.push(`${name} is new: add it to tests/dialog_states.lua`);
    }
  }

  // Every button of the account window is pressed once and what it opens is
  // measured, so a new window needs no entry here. These open the system's
  // file chooser or leave the page.
  const outside = /import-key|export-key|-close$|key-reminder|^Back$/;
  const pin = "2580";
  const settled = async () => {
    let before = "";
    await until(async () => {
      const now = JSON.stringify(inspect()?.profileControls);
      const same = now === before;
      before = now;
      await new Promise((done) => setTimeout(done, 250));
      return same;
    }, "The account window did not settle");
  };
  const front = () => {
    const nodes = inspect().profileControls;
    return JSON.stringify(nodes.map(({ id, name, role }) => id || role + name));
  };
  // Close notices first: they lie over the page like in the real game.
  const close = () =>
    until(async () => {
      const button =
        profileNode(({ id }) => /(notice|reminder|error)-close$/.test(id)) ||
        profileNode(({ id }) => /-close$/.test(id));
      if (!button) {
        return true;
      }
      await profileButton(button.id).catch(() => {});
      await settled();
      return false;
    }, "A window does not close");
  const accountWindows = async (who) => {
    const open = async () => {
      await close();
      await show("title");
      await show("profile");
      await until(() => profileNode("entity-language"), "The profile did not open");
      await settled();
      await close();
      // The wheel scrolls the page the pointer is on.
      await browser.sendPointer("mouseMoved", 190, 300, 0);
      if (who === "signed in") {
        await until(
          () => !profileNode("entity-sign-out").disabled,
          "Sign-out stays off"
        );
      }
    };
    await open();
    await measure(`profile ${who}`);
    const buttons = inspect()
      .profileControls.filter(
        (node) =>
          /button|link|tab/.test(node.role) &&
          !node.disabled &&
          !outside.test(node.id) &&
          !outside.test(node.name)
      )
      .map(({ id, name }) => ({ id, name }));
    for (const button of buttons) {
      const name = `${who} ${button.id || button.name}`;
      const same = (node) =>
        button.id ? node.id === button.id : node.name === button.name;
      try {
        await open();
        const base = front();
        await profileButton(same);
        await until(() => front() !== base, "It opens nothing", 10000);
        await settled();
        await measure(name);
      } catch (error) {
        problems.push(`${mode} ${name}: ${error.message.slice(0, 200)}`);
      }
    }
    return open;
  };
  const type = async (field, text) => {
    await until(() => profileNode(field), `There is no ${field}`);
    await profileButton(field);
    await command("Input.insertText", { text });
  };
  const signedInWindows = async () => {
    const open = await accountWindows("signed in");
    await open();
    await profileButton("entity-dew");
    await until(() => profileNode("entity-buy-dew"), "Dew has no purchase");
    await profileButton("entity-buy-dew");
    await until(() => profileNode("entity-dew-amount"), "Dew shows no amounts");
    await settled();
    await measure("Dew purchase");
    await open();
    if (!profileNode("entity-device-pin")) {
      console.log("Browsers offer no PIN, so its windows were not opened");
      return;
    }
    await profileButton("entity-device-pin");
    await type("entity-pin-new", pin);
    await type("entity-pin-confirm", pin);
    await measure("PIN typed");
    await profileButton("entity-pin-set");
    await until(() => !profileNode("entity-pin-new"), "The PIN was not set");
    await open();
    await profileButton("entity-device-pin");
    await settled();
    await measure("PIN change");
    await load("/");
    await show("profile");
    await until(() => profileNode("entity-unlock"), "The account is not locked");
    await profileButton("entity-unlock");
    await settled();
    await measure("PIN unlock");
  };

  const measure = async (name) => {
    await new Promise((done) => setTimeout(done, 700));
    // A picture counts only when the page did not change while it was taken.
    let shot, frame;
    await until(async () => {
      frame = JSON.stringify([inspect().text, inspect().profileControls]);
      shot = Buffer.from(
        (await command("Page.captureScreenshot", { format: "png" })).data,
        "base64"
      );
      await new Promise((done) => setTimeout(done, 200));
      return frame === JSON.stringify([inspect().text, inspect().profileControls]);
    }, `${name} never stands still`);
    frame = inspect();
    if (pictures) {
      await writeFile(join(pictures, `${mode}-${name.replace(/\W+/g, "-")}.png`), shot);
    }
    const picture = decodePng(shot);
    const check = (label, rect) => {
      const found = inkOnGround(picture, rect);
      if (found && found.ratio < TEXT) {
        problems.push(
          `${mode} ${name}: "${label}" has ${found.ratio.toFixed(2)} (${hex(found.ink)} on ${hex(found.ground)})`
        );
      }
    };
    if (frame.page !== "profile") {
      for (const text of frame.text.slice(frame.covered)) {
        if (text.label.trim()) {
          check(text.label, text);
        }
      }
      for (const field of frame.fields) {
        const edge = edgeContrast(picture, field);
        if (edge < EDGE) {
          problems.push(`${mode} ${name}: a field has an edge of ${edge.toFixed(2)}`);
        }
      }
      return;
    }
    const area = frame.profileFrame;
    const dialog = frame.profileControls.findLast(({ role }) => role === "dialog");
    // What a scrolling window cuts off at its lower edge is not to be read.
    const bottom = dialog ? dialog.y + dialog.h - 20 : area.h;
    const notices = frame.profileControls.filter(({ role }) =>
      /alert|status/.test(role)
    );
    const covered = (node) =>
      notices.some(
        (notice) =>
          notice.w > 100 &&
          node.y < notice.y + notice.h &&
          node.y + node.h > notice.y &&
          !(
            node.x >= notice.x &&
            node.x + node.w <= notice.x + notice.w &&
            node.y >= notice.y &&
            node.y + node.h <= notice.y + notice.h
          )
      );
    for (const node of frame.profileControls) {
      const rect = { x: area.x + node.x, y: area.y + node.y, w: node.w, h: node.h };
      if (
        node.y < 0 ||
        node.y + node.h > bottom ||
        node.w < 2 ||
        node.h < 2 ||
        covered(node)
      ) {
        continue;
      }
      if (process.env.WEB_DIALOG_LIST) {
        console.log(`${name}: ${node.role} ${node.id} "${node.name}"`);
      }
      const field = /textbox|combobox|searchbox|spinbutton/.test(node.role);
      if (field) {
        const edge = edgeContrast(picture, rect);
        if (edge < EDGE) {
          problems.push(
            `${mode} ${name}: field ${node.id} has an edge of ${edge.toFixed(2)}`
          );
        }
      }
      if (!node.disabled && (field ? node.value : node.name.trim())) {
        check(node.id || node.name, {
          x: rect.x + 3,
          y: rect.y + 3,
          w: rect.w - 6,
          h: rect.h - 6
        });
      }
    }
  };
  const show = async (name) => {
    await evaluate(
      `history.replaceState(null, "", ${JSON.stringify("/?show=" + encodeURIComponent(name))})`
    );
    await until(() => inspect()?.shown === name, `${name} did not open`);
    if (/^\w+$/.test(name) && !["lost"].includes(name)) {
      await until(
        () => inspect()?.page === name,
        `${name} is not the page shown`,
        5000
      );
    }
  };

  await command("Emulation.setEmulatedMedia", {
    features: [{ name: "prefers-color-scheme", value: mode }]
  });
  await load("/");
  for (const name of states) {
    try {
      await show(name);
      await measure(name);
    } catch (error) {
      problems.push(`${mode} ${name}: ${error.message.slice(0, 200)}`);
    }
  }
  for (const windows of [
    () => accountWindows("guest"),
    async () => {
      await close();
      await show("title");
      await show("profile");
      await signUp(browser, "colors" + mode);
      await until(() => profileNode("entity-sign-out"), "Sign-up never confirmed");
      await signedInWindows();
    }
  ]) {
    await windows().catch((error) =>
      problems.push(`${mode} account windows: ${error.message.slice(0, 300)}`)
    );
  }
}

// A browser of its own for each mode, so that each begins as a guest.
for (const mode of ["light", "dark"]) {
  await withGame(root, (browser) => sweep(browser, mode));
}

for (const problem of problems) {
  console.log(problem);
}
assert.equal(problems.length, 0, `${problems.length} colors or dialogs are wrong`);
console.log("Every dialog of the game is readable in light and dark");
