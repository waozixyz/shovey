import { native } from "ziran";

const spawnProcess = native("process.spawn") as (path: string, args: string[]) => number;

// Lua tables are not JS argument arrays. Keep that conversion at this boundary.
export function spawn(command: string): number {
  return spawnProcess("/bin/sh", ["-c", command]);
}
export const poll = native("process.poll") as (pid: number) => number;
export const wait = native("process.wait") as (pid: number) => number;
export const exePath = native("process.exePath") as () => string | null;
export const env = native("process.envValue") as (name: string) => string | null;
