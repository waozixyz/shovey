import { openEmbeddedBytes, openEmbeddedFile } from "ziran/embedded-app/embedded";
import type { ExternalApp, LuaImageBytes } from "ziran/embedded-app/embedded";
import { parseJson } from "ziran";
import { isObject } from "ziran/json/json";
import codec from "./editor/codec.lua";

export interface ShoveyFrame {
  width: number;
  height: number;
  dt: number;
  focused: boolean;
  x: number;
  y: number;
  keys: string[];
  events?: Record<string, unknown>[];
}
// Each provider belongs to this opened app. Storage paths are relative to its
// save namespace; assets belong to its verified package. Entity and profile
// calls use the embedding host's selected account and UI surface.
export interface ShoveyHost {
  frame: () => ShoveyFrame;
  platform: () => { os: string; locales: string[] };
  read: (name: string) => string | undefined;
  write: (name: string, text: string) => boolean;
  remove: (name: string) => boolean;
  directory: (name: string) => boolean;
  ready: () => boolean;
  missing: (name: string) => boolean;
  flush: () => boolean;
  migrate: () => boolean;
  entity: (method: string, request: string) => string | undefined;
  pumpAccounts: () => void;
  profile: (request: string) => string | undefined;
  clipboardRead: () => string;
  clipboardWrite: (text: string) => boolean;
  textInput: (on: boolean) => boolean;
  cursor: (name: string) => boolean;
  alarms: (request: string) => string | undefined;
}

const grants = ["lua", "love-draw", "love-audio", "crypto-sha256"];
const entityMethods = [
  "records",
  "levelRecords",
  "dew",
  "gameShop",
  "leaderboard",
  "completions",
  "publications"
];
const profileMethods = [
  "open",
  "close",
  "isOpen",
  "draw",
  "mousepressed",
  "mousereleased",
  "mousemoved",
  "wheelmoved",
  "keypressed",
  "textinput",
  "back"
];

function contains(values: string[], value: string): boolean {
  for (let i = 0; i < values.length; i++) {
    if (values[i] === value) {
      return true;
    }
  }
  return false;
}

function path(value: unknown): value is string {
  if (
    typeof value !== "string" ||
    value.length < 1 ||
    value.length > 192 ||
    value[0] === "/"
  ) {
    return false;
  }
  const parts = value.split("/");
  for (let i = 0; i < parts.length; i++) {
    const part = parts[i];
    if (part === "" || part === "." || part === "..") {
      return false;
    }
    for (let j = 0; j < part.length; j++) {
      if (
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-".indexOf(
          part[j]
        ) < 0
      ) {
        return false;
      }
    }
  }
  return true;
}

function asset(name: string): boolean {
  return (
    name.indexOf("assets/") === 0 ||
    name === "levels/approved.boards" ||
    name === "levels/secret.json"
  );
}

export function openShoveyGuest(
  image: string | LuaImageBytes,
  editor: boolean,
  host: ShoveyHost
): ExternalApp | undefined {
  let viewport: { x: number; y: number; width: number; height: number } | undefined;
  const broker = (name: string, request: string): string | undefined => {
    if (name !== "shovey-host" || request.length > 2097152) {
      return undefined;
    }
    const parsed = parseJson(request);
    if (!parsed.ok || !isObject(parsed.value)) {
      return undefined;
    }
    const v = parsed.value;
    const result = (ok: boolean) => (ok ? "ok" : undefined);
    if (v.op === "viewport") {
      return viewport === undefined ? undefined : JSON.stringify(viewport);
    }
    if (v.op === "frame") {
      return codec.encode(host.frame());
    }
    if (v.op === "platform") {
      return codec.encode(host.platform());
    }
    if (v.op === "ready") {
      return result(host.ready());
    }
    if (v.op === "flush") {
      return result(host.flush());
    }
    if (v.op === "migrate") {
      return result(host.migrate());
    }
    if (v.op === "entity-pump") {
      host.pumpAccounts();
      return "ok";
    }
    if (
      v.op === "entity" &&
      typeof v.method === "string" &&
      contains(entityMethods, v.method) &&
      typeof v.text === "string"
    ) {
      return host.entity(v.method, v.text);
    }
    if (
      v.op === "profile" &&
      typeof v.method === "string" &&
      contains(profileMethods, v.method)
    ) {
      return host.profile(request);
    }
    if (v.op === "clipboard-read") {
      return host.clipboardRead();
    }
    if (
      v.op === "clipboard-write" &&
      typeof v.text === "string" &&
      v.text.length <= 262144
    ) {
      return result(host.clipboardWrite(v.text));
    }
    if (v.op === "text-input" && typeof v.on === "boolean") {
      return result(host.textInput(v.on));
    }
    if (
      v.op === "cursor" &&
      typeof v.name === "string" &&
      (v.name === "hand" || v.name === "default")
    ) {
      return result(host.cursor(v.name));
    }
    if (v.op === "alarms" && typeof v.text === "string" && v.text.length <= 4096) {
      return host.alarms(v.text);
    }
    if (typeof v.name !== "string" || !path(v.name)) {
      return undefined;
    }
    if (v.op === "read") {
      return asset(v.name) || v.name.indexOf("levels/") === 0
        ? undefined
        : host.read(v.name);
    }
    if (asset(v.name) || v.name.indexOf("levels/") === 0) {
      return undefined;
    }
    if (v.op === "write" && typeof v.text === "string" && v.text.length <= 2097152) {
      return result(host.write(v.name, v.text));
    }
    if (v.op === "remove") {
      return result(host.remove(v.name));
    }
    if (v.op === "directory") {
      return result(host.directory(v.name));
    }
    if (v.op === "missing") {
      return result(host.missing(v.name));
    }
    return undefined;
  };
  const app =
    typeof image === "string"
      ? openEmbeddedFile(image, broker, ["shovey-player"], grants)
      : openEmbeddedBytes(image, broker, ["shovey-player"], grants);
  if (app !== undefined && app.identity.id !== (editor ? "shovey-editor" : "shovey")) {
    app.close();
    return undefined;
  }
  if (app === undefined) {
    return undefined;
  }
  return {
    identity: app.identity,
    view: (area) => {
      viewport = { x: area.x, y: area.y, width: area.width, height: area.height };
      return app.view(viewport);
    },
    command: app.command,
    grantImage: app.grantImage,
    close: () => {
      app.command('{"op":"close"}');
      app.close();
    }
  };
}
