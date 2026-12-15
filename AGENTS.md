# Shovey

## Google Play purchasing

Owner instruction, 2026-10-27, replacing the 2026-10-26 rule that disabled
Dew buying in Play builds: every app has a normal edition (no suffix), an
`-fdroid` and a `-gplay` edition. The Google Play edition sells the same Dew
through Google Play Billing. Owner instruction, 2026-10-28: the 10 Dew pack
uses a 20% premium above the base price, rounded up to a clean local amount.
Larger packs retain their bulk premiums: 100 Dew at 15%, 500 Dew at 10%,
1,000 Dew at 5%, and 5,000 Dew at the base price. Show whole-percent savings
per Dew against the 10 Dew pack using actual same-currency Play prices,
rounded down. Provisioning the new small pack must preserve existing larger
pack prices. The direct and F-Droid editions buy Dew
with Monero at dew.waozi.xyz. Shovey's player builds the Play bundle and the
`-gplay` APK as Ziran's `gplay` edition, so Entity's Profile Dew page lists the
Play packs and credits them after the node verifies each purchase. Keep Play
Billing in Play builds and offer no other way to buy Dew there. Earning Dew
rewards is separate from buying Dew. Store declarations must describe the
actual Play build.

Owner law, 2026-10-29: only the `-gplay` edition may contain Google libraries.
The normal APK, published again as `-fdroid` (it has no self-update), names
none, in the APK or in the Gradle files its build reads: Play Billing comes
only from Ziran's `android/gplay.sh` and its generated Play Gradle project,
selected by `ZIRAN_ANDROID_EDITION=gplay`. Downloads
and F-Droid check the Gradle files and every APK with Kryon's `google-free`
action and fail on a Google library; the `-gplay` APK must show Play Billing.

Owner instruction, 2026-10-27: GitHub releases everything. Every published
Shovey release goes to Google Play's internal testing track from the Downloads
workflow (`play-bundle.yml`), which also creates or updates the Dew packs. Do
not upload to Google Play from a session or a local machine; fix the workflow
instead.

## F-Droid after each release

After the full release is public on GitHub, check the Shovey merge request in
GitLab’s `fdroid/fdroiddata` and review its discussions. Update our open request
in place and address outstanding reviewer comments. Follow
`packaging/fdroid/README.md` for the signed APK, rebuild verification and
submission when the previous request has already merged.

## Web deployment

Owner instruction, 2026-11-27: the playable web game lives at
https://shovey.xyz on Cloudflare Pages, linked from https://waozi.xyz.
Keep https://shovey.waozi.xyz as a permanent redirect to the same path and query
on the new domain; keep the old subdomain configured.
Do not deploy it to GitHub Pages or use a github.io play link.

Use the existing Cloudflare Pages deployment pattern in
`waozixyz/waozi/.github/workflows/pages.yml`. Shovey's GitHub Actions workflow
builds and tests the approved campaign, then deploys the `shovey` Pages
project from `master`. Keep the website's link in its source
`site/data/waozi.toml` pointing to https://shovey.xyz/.

Verify the deployed revision and playable game at the actual custom domain.
Browser checks use a private headless browser or private display, never the
owner's live windows.

## Editor text

Treat owner feedback as work requests, not UI copy. Do not turn chat
instructions, release policies, approval boundaries or development reminders
into editor labels, banners or help text. Use short control labels and brief,
actionable status. Keep detailed explanations in development logs or
documentation.

## Reloading the developer editor

Owner instruction, 2026-10-22: when the owner asks to reload or reopen Shovey's
developer editor, close and relaunch that editor after backing up its drafts and
preserving the current level. Do not request repeat confirmation. This is the
owner's explicit exception to the parent rule to leave running applications
open. Keep every other application open.

## Pixel development installs

Owner correction, 2026-11-28: after every Shovey update, install the latest
verified current-tree build on the Pixel connected to the desktop by wireless
ADB. Resolve “wireless ADB” with Harmony's `devices` tool and verify the
returned physical identity and host before installing. The ThinkPad phone is
a separate device; never substitute it. Preserve the existing app package,
data and account, check the installed version and signing certificate, and
open the updated app. Do not capture phone screenshots for this task.
Development installation proceeds independently of release publication.
