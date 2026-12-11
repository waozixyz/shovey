// Disposable, valid offline account for the existing editor access regression.
import { print } from "ziran";
import { generate, publicKey, sign, verify } from "ziran/mldsa44/keys";
import { createKeys, writeKeys } from "ziran/mesh/keys";

export function main() {
  const created = createKeys({ generate, publicKey, sign, verify });
  if (created.ok) {
    const owner = created.keys.accountId;
    const profile = {
      version: 1,
      owner_id: owner,
      name: "",
      intention: "",
      picture: 0,
      app_picture_default: true,
      theme: 0,
      accent: 0,
      material: 1,
      controls: 33,
      preferred: 0,
      nodes: ["https://127.0.0.1:1"],
      extensions: []
    };
    print(
      JSON.stringify({
        owner,
        key: writeKeys(created.keys),
        profile: JSON.stringify(profile)
      })
    );
  }
}
