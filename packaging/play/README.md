# Google Play testing

Shovey's Android ID is `xyz.waozi.shovey`. The player uses Ziran's LÖVE
host. Build the Google Play edition with `make player-bundle`. Profile sells
Dew through Google Play Billing in five packs (`dew_10`, `dew_100`, `dew_500`,
`dew_1000`, `dew_5000`). Sign and verify the result with the release script.

```sh
python3 scripts/android-release.py sign build/fdroid/shovey-gplay.aab \
  --version VERSION --output build/android/shovey-vVERSION-gplay.aab \
  --bundletool /path/to/bundletool.jar
```

The existing private Shovey release key is used by default. The verifier checks
Google's bundle format, package/version, both ARM architectures, target API 36,
the preserved release certificate, 16 KB native-library alignment, Play Billing
and the embedded Shovey player. The script never uploads.

GitHub releases to Google Play. After Downloads publishes a release it calls
the Google Play workflow (`play-bundle.yml`), which builds, signs and verifies
the Google Play edition, uploads it to the **internal testing** track with the
`GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` secret and invokes `tools/play_dew_products.py`.
By default the workflow provisions only the 10 Dew pack, preserving existing
larger pack prices. Use `product_pack=all` to update all five. Premiums over
the node price are 20%, 15%, 10%, 5% and 0% respectively, rounded up to a
clean amount in each local currency.

Dew product setup retries temporary API failures up to three times and checks
that each selected pack is active. If the bundle upload succeeded but product
setup failed, confirm the release on Play, then dispatch the workflow with the
same full Shovey `revision` and `products_only=true`. Use `bundle_only=true`
for a bundle upload that leaves product prices unchanged. These options are
mutually exclusive.

Use `listing.json` and `fastlane/metadata/android` for the Console entry. Begin
with **Internal testing**; the owner selects the tester emails or Google Group.
Record the actual Play Console and opt-in URLs after creation. No production
rollout is configured. Preserve the existing signing key when enrolling in Play
App Signing so users can update across distribution channels.

Owner instruction, 2026-10-27: GitHub releases everything, so each published
release reaches internal testers without a separate upload step. No production
rollout is configured. Internal testing can begin before the full production listing is
complete; internal-only releases are exempt from the Data safety section.
Before closed/open testing or production, publish and verify the privacy-policy
URL and complete the listing, ads, target audience, content rating, Data safety
and account-deletion requirements. Local puzzles need no account;
optional Profile/account services contact the selected node and must be
represented accurately. Do not claim the whole app is network-free. Accept
Play terms only with owner authorization.

References: [create an app](https://support.google.com/googleplay/android-developer/answer/9859152),
[testing tracks](https://support.google.com/googleplay/android-developer/answer/9845334),
[target API](https://support.google.com/googleplay/android-developer/answer/11926878).

For a release upload, use the full Shovey commit recorded by the release
workflow. The revision pins both the player and its toolchain. Leave release
tag creation to that workflow.
