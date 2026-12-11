import { service } from "ziran";

const host = service("shovey-host");

export function request(text: string): string | undefined {
  return host(text);
}
