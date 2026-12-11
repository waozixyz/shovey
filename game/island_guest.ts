import { openEmbeddedBytes, openEmbeddedFile, type ExternalApp, type LuaImageBytes } from "ziran/embedded-app/embedded";

// The Island guest has a Lua runtime, drawing and audio. It carries its own
// translation catalogs. The opener passes the verified image and its record
// callbacks; taken and grants stay here so a caller cannot widen them.
const TAKEN = ["arcade.shovey-player"];
const GRANTS = ["lua", "love-draw", "love-audio"];

interface RecordsRequest {
  op: string;
  name?: string;
  text?: string;
  muted?: boolean;
  on?: boolean;
}

export function openIslandGuest(
  image: string | LuaImageBytes,
  read: (name: string) => string,
  write: (name: string, text: string) => boolean,
  sound: (muted: boolean) => boolean,
  textInput: (on: boolean) => boolean,
  legacyNames: () => string,
  legacyRead: (name: string) => string,
  fromBytes?: boolean
): ExternalApp | undefined {
  const broker = (name: string, request: string): string | undefined => {
    if (name !== "island-records" || request.length < 1 || request[0] !== "{") {
      return undefined;
    }
    let op: RecordsRequest;
    try {
      op = JSON.parse(request) as RecordsRequest;
    } catch {
      return undefined;
    }
    const record = op.name ?? "";
    if (op.op === "read") return read(record);
    if (op.op === "write") return write(record, op.text ?? "") ? "ok" : undefined;
    if (op.op === "sound") return sound(op.muted === true) ? "ok" : undefined;
    if (op.op === "text-input") return textInput(op.on === true) ? "ok" : undefined;
    if (op.op === "legacy") return legacyNames();
    if (op.op === "legacy-read") return legacyRead(record);
    return undefined;
  };
  const app = fromBytes
    ? openEmbeddedBytes(image as LuaImageBytes, broker, TAKEN, GRANTS)
    : openEmbeddedFile(image as string, broker, TAKEN, GRANTS);
  if (app !== undefined && app.identity.id !== "shovey-island") {
    app.close();
    return undefined;
  }
  return app;
}
