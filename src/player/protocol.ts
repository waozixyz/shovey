import { parseJson } from "ziran";
import { isObject } from "ziran/json/json";
import run from "./guest.lua";

export function command(
  request: string,
  editor: boolean,
  identity: string
): string | undefined {
  const parsed = parseJson(request);
  if (!parsed.ok || !isObject(parsed.value)) {
    return undefined;
  }
  const v = parsed.value;
  if (v.mode === undefined) {
    return run(request, editor);
  }
  if (v.mode === 1) {
    return identity;
  }
  if (typeof v.language === "string") {
    run(JSON.stringify({ op: "locale", text: v.language }), editor);
  }
  let reply: string | undefined;
  if (v.mode === 2) {
    reply = run('{"op":"frame-host"}', editor);
  } else if (v.mode === 3 && typeof v.command === "string") {
    reply = run(v.command, editor);
  } else if (v.mode === 4) {
    reply = run('{"op":"save"}', editor) === "ok" ? "saved" : "failed";
  } else if (v.mode === 5) {
    reply = run('{"op":"back"}', editor) === "ok" ? "handled" : "unhandled";
  }
  return JSON.stringify({ code: 0, reply });
}
