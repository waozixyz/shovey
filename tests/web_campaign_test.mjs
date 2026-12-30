import assert from "node:assert/strict";
import { saveRecord, temporaryAccount, withGame } from "./web_love_harness.mjs";

const root = process.env.WEB_CAMPAIGN;
const moto = process.env.SHOVEY_MOTO_WEB === "1";
assert(root, "Build tests/campaign_playthrough.lua for web first");
const expected = Array.from({ length: 175 }, (_, i) => String(i + 1));
expected.splice(28, 0, "29a");

await withGame(root, async ({ origin, command, evaluate, until, onEvent, missing }) => {
  const wins = [];
  let failure, started, finished, restored;
  onEvent(({ method, params }) => {
    if (method !== "Runtime.consoleAPICalled") return;
    const line = params.args.map(arg => arg.value).join(" ").trim();
    if (line.startsWith("Failed ")) failure ??= line;
    if (line === "Started offline campaign") started = true;
    if (line === "Completed campaign and returned to title") finished = true;
    if (line === "Restored campaign after reload") restored = true;
    const win = /^Completed level (\d+a?) in (\d+) moves$/.exec(line);
    if (win) {
      wins.push(win[1]);
      if (win[1] === "1" || win[1] === "29a" || Number(win[1]) % 10 === 0) console.log(line);
      if (win[1] !== expected[wins.length - 1]) failure = `Unexpected ${line} at win ${wins.length}`;
    }
  });
  const waitFor = (check, label, timeout) => until(() => {
    if (failure) throw Error(failure);
    return check();
  }, label, timeout);
  // The campaign supplies all inputs from Lua. A physical touch or key on
  // this tab would make the route ambiguous. Record no coordinates or keys.
  if (moto) await command("Page.addScriptToEvaluateOnNewDocument", { source: `
    for (const event of ['pointerdown', 'keydown']) addEventListener(event, ({ type, isTrusted, pointerType }) =>
      console.log('Failed unexpected browser input during campaign', type, isTrusted, pointerType), {capture: true, once: true});
  ` });
  await command("Page.navigate", { url: origin + "/" });
  await waitFor(() => started, "Offline campaign did not start");
  for (const [index, level] of expected.entries()) {
    await waitFor(() => wins.length > index, `Stalled on level ${level}`, 3 * 60 * 1000);
  }
  await waitFor(() => finished, "Campaign did not reach the finale");
  assert.deepEqual(wins, expected);
  const owner = await until(() => evaluate(temporaryAccount), "Missing offline profile");
  const progress = saveRecord(`earned.shovey.classic.account.${owner}.v1`);
  let saved, scoped;
  const complete = async () => {
    saved = await evaluate(saveRecord("local.campaign"));
    scoped = await evaluate(progress);
    return saved?.slice(6, 181) === "1".repeat(175) && scoped &&
      JSON.parse(scoped).earned.completed.slice(0, 175) === "1".repeat(175);
  };
  await until(complete, "Missing Classic wins in browser storage").catch(error => {
    throw Error(`${error.message}; campaign ${saved?.slice(0, 181)}; profile ${scoped}`);
  });
  await command("Page.navigate", { url: origin + "/?verify=1" });
  await waitFor(() => restored, "Campaign did not restore");
  assert.equal(await evaluate(temporaryAccount), owner);
  assert(await complete());
  assert.deepEqual(missing, []);
  console.log("All 175 Classic levels, 29a, finale, title and saved progress after reload passed");
}, { moto });
