import { native } from "ziran";

export const run: (adapter: unknown, argv: string[]) => number = native("shovey.solve");
