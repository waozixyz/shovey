// Opens the direct Dew purchase against a made-up account server and reads the
// QR code from the screen with a reader that shares no code with the game.
// JSQR names the folder of the npm package jsqr; WEB_PURCHASE_PICTURES keeps
// the pictures.
import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { createRequire } from "node:module";
import { join, resolve } from "node:path";
import { decodePng } from "./screen_picture.mjs";
import { answerSignUp, signUp, withGame } from "./web_love_harness.mjs";

const root = process.env.WEB_PLAYER_PROBE;
assert(root, "Run sh tests/run_web_player_probe.sh web_purchase_test");
assert(process.env.JSQR, "Set JSQR to the folder of the npm package jsqr");
const jsQR = createRequire(import.meta.url)(resolve(process.env.JSQR));
const pictures = process.env.WEB_PURCHASE_PICTURES;

// Nobody owns this address: it only has the letters and length of a real one.
const address = "8" + "MadeUpAddressForThisTest".repeat(4).slice(0, 94);
// An uneven rate: 1 Dew costs 0.00081000000737… XMR.
const rate = { xmr_atomic_units: 1000000000000, token_units: 1234567890 };
const minimum = 5000000000n;
const atomic = (dew) =>
  (BigInt(dew) * 1000000n * BigInt(rate.xmr_atomic_units) +
    BigInt(rate.token_units) -
    1n) /
  BigInt(rate.token_units);
const decimal = (value) => {
  const digits = String(value).padStart(13, "0");
  return (digits.slice(0, -12) + "." + digits.slice(-12)).replace(/\.?0+$/, "");
};
const link = (dew) =>
  `monero:${address}?tx_amount=${decimal(atomic(dew))}&tx_description=Dew`;

// The receiving address of the BIP 84 test vectors; never used for payment.
const bitcoinAddress = "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu";
const bitcoinRate = { btc_atomic_units: 35291, token_units: 918734500 };
const bitcoinLink = (dew) => {
  const units = BigInt(bitcoinRate.token_units);
  const satoshi =
    (BigInt(dew) * 1000000n * BigInt(bitcoinRate.btc_atomic_units) + units - 1n) / units;
  const digits = String(satoshi).padStart(9, "0");
  const amount = (digits.slice(0, -8) + "." + digits.slice(-8)).replace(/\.?0+$/, "");
  return `bitcoin:${bitcoinAddress}?amount=${amount}&label=Dew`;
};

const requests = [];
let addresses = 0,
  refuse = false;
function answers({ method, url }, account) {
  const { pathname } = new URL(url);
  requests.push(`${method} ${pathname}`);
  if (pathname.endsWith("/monero/address")) {
    // Nodes answer 60 of these an hour; the whole test is shorter than that.
    if (++addresses > 60 || refuse) {
      return [refuse ? 503 : 429, { error: "refused" }];
    }
    return {
      account_id: account,
      asset_id: "waozi:token",
      network: "mainnet",
      address,
      rate,
      confirmations_required: 10,
      minimum_atomic_amount: Number(minimum)
    };
  }
  if (pathname.endsWith("/bitcoin/address")) {
    return {
      account_id: account,
      asset_id: "waozi:token",
      network: "mainnet",
      address: bitcoinAddress,
      rate: bitcoinRate,
      confirmations_required: 3,
      minimum_atomic_amount: 1
    };
  }
  if (pathname.endsWith("/bitcoin/deposits")) {
    return { deposits: [] };
  }
  if (pathname.endsWith("/monero/deposits")) {
    return {
      deposits: ["credited", "pending", "below_minimum", "reorg_hold", "reversed"].map(
        (status, index) => ({
          status,
          amount_atomic: Number(atomic(10 + index)),
          token_units: (10 + index) * 1000000,
          confirmations: index,
          first_seen_at: "2026-12-0" + (index + 1)
        })
      )
    };
  }
  return undefined;
}

async function purchase(browser) {
  const { origin, command, until, inspect, page, evaluate, key } = browser;
  const { profileNode, profileButton } = browser;
  const accounts = await answerSignUp(browser, (request) =>
    answers(request, accounts[0]?.user_id_hash)
  );
  const settle = () => new Promise((done) => setTimeout(done, 700));
  const picture = async (name) => {
    const { data } = await command("Page.captureScreenshot", { format: "png" });
    const bytes = Buffer.from(data, "base64");
    if (name && pictures) {
      await mkdir(pictures, { recursive: true });
      await writeFile(join(pictures, `${name}.png`), bytes);
    }
    const shot = decodePng(bytes);
    const rgba = new Uint8ClampedArray(shot.width * shot.height * 4);
    for (let y = 0; y < shot.height; y++) {
      for (let x = 0; x < shot.width; x++) {
        const color = shot.at(x, y);
        rgba.set(
          [color >> 16, (color >> 8) & 255, color & 255, 255],
          (y * shot.width + x) * 4
        );
      }
    }
    return { ...shot, rgba, code: jsQR(rgba, shot.width, shot.height) };
  };
  await command("Page.addScriptToEvaluateOnNewDocument", {
    source: `{
      const now = Date.now.bind(Date);
      let ahead = 0;
      Date.now = () => now() + ahead;
      globalThis.clock = {
        run: (minutes) =>
          new Promise((done) => {
            let left = minutes * 60;
            const timer = setInterval(() => {
              ahead += 6000;
              left -= 6;
              if (left <= 0) {
                clearInterval(timer);
                done();
              }
            }, 100);
          })
      };
    }`
  });
  await command("Page.navigate", { url: origin + "/" });
  await until(inspect, "The game did not start", 120000);
  await settle();
  await page("title");
  await evaluate('history.replaceState(null, "", "/?show=profile")');
  await until(() => profileNode("entity-language"), "The profile did not open");
  await signUp(browser, "buyer");
  await until(() => profileNode("entity-sign-out"), "Sign-up never confirmed");
  for (let i = 0; i < 5; i++) {
    const notice = profileNode(({ id }) => /(notice|reminder|error)-close$/.test(id));
    if (!notice) break;
    await profileButton(notice.id).catch(() => {});
    await settle();
  }
  await until(() => profileNode("entity-dew"), "The profile has no Dew");
  await profileButton("entity-dew");
  await until(() => profileNode("entity-buy-dew"), "Dew has no purchase");
  await profileButton("entity-buy-dew");
  await until(() => profileNode("entity-dew-amount"), "Dew shows no amounts");
  const names = inspect().profileControls.map(({ name }) => name);
  assert(names.includes("Bitcoin"), "Bitcoin is not offered");
  assert(names.includes("Monero"), "Monero is not offered");

  const toggleCode = async () => {
    await until(() => profileNode("entity-dew-toggle-qr"), "Missing QR control");
    await profileButton("entity-dew-toggle-qr");
    await settle();
  };
  await until(() => profileNode("entity-dew-toggle-qr"), "No payment options");
  await settle();
  assert.equal((await picture("purchase")).code, null, "QR shown before request");
  await toggleCode();
  assert.equal((await picture()).code?.data, link(500));
  await toggleCode();
  assert.equal((await picture()).code, null, "QR did not close");
  await toggleCode();

  // Each amount: the code on the screen holds this address and this amount.
  const choose = (dew) => profileButton(({ name }) => name === dew + " Dew");
  const seen = {};
  for (const dew of [500, 10, 100, 1000, 5000]) {
    await choose(dew);
    await settle();
    seen[dew] = await picture("" + dew);
    assert.equal(seen[dew].code?.data, link(dew), `The code of ${dew} Dew is wrong`);
  }
  // While the amount changes, a code is either the old or the new choice as a
  // whole: the line with the amount changes in the same picture as the code.
  const { topLeftCorner } = seen[1000].code.location;
  const line = (shot) => {
    const bottom = Math.max(0, Math.floor(topLeftCorner.y) - 24);
    return Buffer.from(
      shot.rgba.subarray(
        shot.width * 4 * Math.max(0, bottom - 150),
        shot.width * 4 * bottom
      )
    );
  };
  await choose(1000);
  await settle();
  const before = await picture();
  let turned = false;
  const change = choose(5000).then(() => (turned = true));
  const mixed = [];
  for (let i = 0; i < 40 && !(turned && i > 12); i++) {
    const shot = await picture();
    const code = shot.code?.data;
    assert([undefined, link(1000), link(5000)].includes(code), `Unknown code ${code}`);
    if (code === link(5000) && line(shot).equals(line(before))) mixed.push(i);
    if (code === link(1000) && !line(shot).equals(line(before))) {
      const { rgba } = seen[5000];
      if (line(shot).equals(line({ ...shot, rgba }))) mixed.push(i);
    }
  }
  await change;
  await settle();
  assert(
    !line(await picture()).equals(line(before)),
    "The amount line was not compared"
  );
  assert.deepEqual(mixed, [], "An old code stood beside a new amount");

  // Half an hour with the window open, on a clock that runs 60 times faster:
  // the receipts keep up and the address stays, within the node's limit.
  const asked = (what) => requests.filter((request) => request.endsWith(what)).length;
  const later = async (minutes) => {
    for (; minutes > 0; minutes -= 10) {
      await evaluate(`clock.run(${Math.min(minutes, 10)})`);
    }
  };
  const receipts = asked("/monero/deposits");
  await later(30);
  await settle();
  assert(asked("/monero/deposits") - receipts >= 60, "Receipts do not refresh");
  assert(addresses <= 8, `The address was asked for ${addresses} times`);
  assert.equal((await picture()).code?.data, link(5000), "The address went away");

  // A renewal that fails leaves the address of this account in place.
  refuse = true;
  const known = addresses;
  await later(11);
  await settle();
  assert(addresses > known, "The address was never renewed");
  assert.equal((await picture()).code?.data, link(5000), "A failed renewal hid it");

  // Below the minimum there is nothing to pay to: neither code nor address.
  await profileButton("entity-dew-amount");
  for (let i = 0; i < 6; i++) {
    await key("End", 35);
    await key("Backspace", 8);
  }
  await command("Input.insertText", { text: "1" });
  await until(
    () => profileNode("entity-dew-amount")?.value === "1",
    "The amount did not become 1"
  );
  await settle();
  const below = await picture("below-minimum");
  assert.equal(below.code, null, "A code is offered below the minimum");
  assert(
    !inspect().profileControls.some(({ name }) => /copy|wallet/i.test(name)),
    "An address is offered below the minimum"
  );
  await picture("receipts");

  // Bitcoin has no minimum: one Dew has its code too, and none is named.
  await profileButton(({ name }) => name === "Bitcoin");
  await until(() => profileNode("entity-dew-toggle-qr"), "Bitcoin quote missing");
  assert.equal((await picture()).code, null, "Changing method must close the QR");
  await toggleCode();
  for (const dew of [1, 500, 10, 5000]) {
    if (dew > 1) await choose(dew);
    await settle();
    await settle();
    const shot = await picture("bitcoin-" + dew);
    assert.equal(shot.code?.data, bitcoinLink(dew), `The code of ${dew} Dew is wrong`);
  }
  assert(
    !inspect().profileControls.some(({ name }) => /minimum/i.test(name)),
    "A minimum is named for Bitcoin"
  );
  // Coming back, Monero shows its own address again.
  refuse = false;
  await profileButton(({ name }) => name === "Monero");
  await settle();
  await settle();
  await toggleCode();
  assert.equal((await picture()).code?.data, link(5000), "Monero lost its address");
}

await withGame(root, purchase, { height: 1500 });
console.log("The purchase shows one exact amount and its code");
