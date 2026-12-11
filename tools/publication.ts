// Native signed publication client used by campaign publication and recovery.
import { print } from "ziran";
import { argv, exit, readText, sleep, writeError, writeNewText } from "ziran/process";
import { createKeys, readKeys, writeKeys, accountSigner } from "ziran/mesh/keys";
import { generate, publicKey, sign, verify } from "ziran/mldsa44/keys";
import { startAccountRequest } from "ziran/mesh/account-request";
import { start, poll, cancel } from "ziran/http/text";
import type { Result, Request } from "ziran/http/text";
import { now } from "ziran/time/time";

const provider = {generate, publicKey, sign, verify};
function fail(message: string): number {
  writeError("publication: " + message + "\n");
  return 1;
}
function compact(document: string): string | undefined {
  try {
    const value = JSON.parse(document);
    if (value === null || typeof value !== "object" || Array.isArray(value)) return undefined;
  } catch { return undefined; }
  // Preserve the validated JSON's exact numbers and escapes, including u64s.
  let result = "", quoted = false, escaped = false;
  for (let i = 0; i < document.length; i++) {
    const c = document[i];
    if (quoted) {
      result += c;
      if (escaped) escaped = false;
      else if (c === "\\") escaped = true;
      else if (c === '"') quoted = false;
    } else if (c === '"') { quoted = true; result += c; }
    else if (c !== " " && c !== "\t" && c !== "\n" && c !== "\r") result += c;
  }
  return result;
}
function main(): number {
  const words = argv();
  if (words.length === 3 && words[1] === "create") {
    const created = createKeys(provider);
    if (!created.ok) return fail("could not create an account key");
    const text = writeKeys(created.keys);
    if (text === undefined || !writeNewText(words[2], text)) return fail("could not write the new key file");
    print(created.keys.accountId);
    return 0;
  }
  if ((words.length !== 7 && words.length !== 8) || words[1] !== "publish") {
    writeError("usage: publication create KEY\n       publication publish KEY SERVER FORMAT TITLE DOCUMENT [ID]\n");
    return 2;
  }
  const text = readText(words[2], 16384), document = readText(words[6], 16777216);
  if (text === null || text === undefined || document === null || document === undefined)
    return fail("cannot read the key or the document");
  const decoded = readKeys(text, provider);
  if (!decoded.ok) return fail("the key file is not an account key");
  const payload = compact(document);
  if (payload === undefined) return fail("the document must contain one JSON object");
  const origin = words[3], keys = decoded.keys, clientId = "publication";
  const header: Record<string, string> = {format:words[4], title:words[5], visibility:"public"};
  if (words.length === 8 && words[7] !== "") header.id = words[7];
  const prefix = JSON.stringify(header);
  const body = prefix.substring(0, prefix.length - 1) + ',"document":' + payload + "}";
  let publicationId = -1, answer = "";
  function remember(result: Result): Result {
    if (result.state === "done") answer = result.body;
    return result;
  }
  const transport = {
    start: (request: Request): Result => {
      const result = start(request);
      if (request.url.endsWith("/api/v1/publications")) {
        if (result.state === "started") publicationId = result.id;
        return remember(result);
      }
      return result;
    },
    poll: (id: number): Result => id === publicationId ? remember(poll(id)) : poll(id),
    cancel
  };
  const operation = startAccountRequest({origin,
    identity:{accountId:keys.accountId, publicKey:keys.publicKey, clientId, restore:false},
    session:{origin, accountId:keys.accountId, clientId,
      value:{token:"", alias:"", aliasKnown:false, picture:0, pictureKnown:false,
        expiresIn:0, serverTime:0, loginTime:0, expiresAt:0}},
    sign:accountSigner(keys, provider), now, timeout:30000, maxBytes:262144
  }, {method:"POST", path:"/api/v1/publications", body}, transport);
  while (true) {
    const result = operation.poll();
    if (result.state === "ready") {
      if (result.status < 200 || result.status >= 300) return fail("the node refused the publication: " + result.body);
      print(result.body); return 0;
    }
    if (result.state !== "pending") return fail("the node refused the publication" + (answer === "" ? "" : ": " + answer));
    if (!sleep(20)) { operation.cancel(); return fail("could not wait for the request"); }
  }
}
exit(main());
