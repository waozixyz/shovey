// Run under the Moto reservation. Only the new loopback test tab is driven.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { setTimeout as delay } from "node:timers/promises";

const serial = "ZE2223BQZT";
function adb(...args) {
  return execFileSync("adb", ["-s", serial, ...args], {
    timeout: 30000, encoding: "utf8"
  }).trim();
}

export async function openMoto(startURL) {
  if (process.env.ANDROID_SERIAL) assert.equal(process.env.ANDROID_SERIAL, serial);
  assert.equal(adb("shell", "getprop", "ro.serialno"), serial);
  const port = `tcp:${new URL(startURL).port}`;
  const chrome = "localabstract:chrome_devtools_remote";
  const local = adb("forward", "tcp:0", chrome);
  assert.match(local, /^\d+$/);
  const debug = `http://127.0.0.1:${local}`;
  let reversed, page;
  async function close() {
    try {
      if (page) {
        const reply = await fetch(`${debug}/json/close/${page.id}`);
        assert(reply.ok, "Chrome failed to close the Moto test tab");
      }
    } finally {
      try {
        if (reversed) adb("reverse", "--remove", port);
      } finally {
        adb("forward", "--remove", `tcp:${local}`);
      }
    }
  }
  try {
    adb("reverse", "--no-rebind", port, port);
    reversed = true;
    adb("shell", "input", "keyevent", "KEYCODE_WAKEUP");
    adb("shell", "wm", "dismiss-keyguard");
    adb("shell", "am", "start", "-W", "-a", "android.intent.action.VIEW", "-d", startURL,
      "--ez", "create_new_tab", "true", "-p", "com.android.chrome");
    for (let i = 0; i < 100 && !page; i++) {
      // The ADB socket can come up after Android reports the activity ready.
      const response = await fetch(`${debug}/json/list`).catch(() => null);
      const targets = response ? await response.json() : [];
      page = targets.find(t => t.type === "page" && t.url === startURL);
      if (!page) await delay(100);
    }
    assert(page, "Moto Chrome did not open the test tab");
    const version = await fetch(`${debug}/json/version`).then(r => r.json());
    console.log("Moto e6 play", version.Browser, adb("shell", "getprop", "ro.product.cpu.abi"));
    return { url: `ws://127.0.0.1:${local}${new URL(page.webSocketDebuggerUrl).pathname}`, close };
  } catch (error) {
    await close();
    throw error;
  }
}
