import type { Element } from "ziran";
import { command } from "./protocol";

const identity = JSON.stringify({
  code: 0x41505031,
  minimumApi: 1,
  identity: { id: "shovey", name: "Shovey", icon: "" }
});

export function hostedView(): Element {
  return <div />;
}

export function hostedCommand(request: string): string | undefined {
  return command(request, false, identity);
}
