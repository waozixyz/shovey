import { native } from "ziran";

export const controls: () => string = native("tests.profileControls");
export const sha256: (bytes: string) => string = native("tests.sha256");
