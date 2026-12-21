// Account setup for tests/island_node_delivery.lua: a new Entity account in
// this run's empty data folder whose preferred node is the private node, and
// the throwaway node's admin credit for dummy Dew. Never a real account.
import { documents } from "ziran/storage/documents";
import type { DocumentWrite } from "ziran/storage/documents";
import { accountStore } from "waozi/entity/local-account";
import { generate, publicKey, sign, verify } from "ziran/mldsa44/keys";
import { poll, start } from "ziran/http/text";

function wait(done: () => boolean, label: string): void {
  const deadline = Date.now() + 20000;
  while (!done()) {
    if (Date.now() > deadline) {
      throw new Error("timed out: " + label);
    }
  }
}

function written(write: DocumentWrite | undefined, label: string): void {
  if (write === undefined) {
    throw new Error("not written: " + label);
  }
  wait(() => {
    if (write.failed() || write.conflict()) {
      throw new Error("write failed: " + label);
    }
    return write.done();
  }, label);
}

/** Creates the account, selects it and makes `origin` its only node. */
export function seedAccount(origin: string): string {
  const storage = documents("entity");
  wait(() => storage.ready() || storage.failed(), "entity storage");
  const store = accountStore(storage, { generate, publicKey, sign, verify });
  wait(() => store.ready() || store.failed(), "account store");
  const operation = store.create("", true);
  let owner = "";
  wait(() => {
    const result = operation.poll();
    if (result === undefined) {
      return false;
    }
    if (!result.ok) {
      throw new Error("account: " + result.error);
    }
    owner = result.owner;
    return true;
  }, "account");
  const profile = store.profile(owner).update((value) => {
    value.nodes = [origin];
    value.preferred = 0;
    return true;
  });
  if (!profile.ok) {
    throw new Error("profile: " + profile.error);
  }
  written(profile.write, "profile nodes");
  return owner;
}

/** Dummy Dew from the throwaway node's admin credit. */
export function creditDew(origin: string, admin: string, owner: string, units: number): boolean {
  const started = start({
    method: "POST",
    url: origin + "/api/v1/admin/tokens/manual-credit",
    headers: [
      { name: "X-Mesh-Admin", value: admin },
      { name: "Content-Type", value: "application/json" }
    ],
    body: JSON.stringify({ account_id: owner, app_id: "inbe", amount: units, source_ref: "shovey-island-node" }),
    timeout: 15000,
    maxBytes: 4096
  });
  if (started.state !== "started") {
    return false;
  }
  const id = started.id;
  let status = 0;
  wait(() => {
    const result = poll(id);
    if (result.state === "pending") {
      return false;
    }
    status = result.state === "done" ? result.status : -1;
    return true;
  }, "credit");
  return status === 200;
}
