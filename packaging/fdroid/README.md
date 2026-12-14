# F-Droid

The recipe builds Shovey from source with `make android-fdroid`: Shovey's player (`scripts/player.py`) on the current Ziran Android runtime, from this repository's exact compiler pin in `packaging/toolchain.json` and package graph in `ziran.lock`. The shared `build.yml` recipe provisions SHA-256-pinned Node.js 22 and OpenJDK 21, and selects those tools explicitly for the source build.

Every release publishes that build, signed, as `shovey-VERSION-fdroid.apk`, on
the GitHub release, once F-Droid's own builder (`.github/workflows/fdroid.yml`)
has reproduced it byte for byte. Gitea's Downloads workflow builds and
publishes Shovey's own edition; GitHub's Downloads workflow builds the F-Droid
and Google Play editions and attaches them to the mirrored GitHub release,
where `Binaries` and `AllowedAPKSigningKeys` point F-Droid.

Use a new fdroiddata update merge request once the previous submission has
merged. Its single build must name the release's full source commit, version
and Android version code. An unreleased candidate can be prepared as a Draft;
keep it in Draft until the release tag and signed APK are public and the
independent rebuild has verified the signed reference. A newer `version.json`
alone does not mean the release is available.

Render the single-build submission for the checked-out release with:

```sh
python3 scripts/fdroid-ci.py --metadata /tmp/xyz.waozi.shovey.yml
```

Historical recipes retain their original commits and build dependencies. The
renderer uses `build.yml` for both the new submission and the independent
rebuild, preserving the binary URL and certificate pin only in the submission.

For a local F-Droid build, provision the recipe's Node.js 22.23.5, OpenJDK 21
and native build packages first. Verify the Node archive against the SHA-256
in `build.yml` before extracting it. Select an SDK root containing only build-tools
36.0.0 and platform android-36, with NDK 28.2.13676358 and CMake 3.22.1. Then,
after committing and pushing the sources, use an explicitly disposable workspace:

```sh
python3 scripts/fdroid-ci.py --local-workspace "$HOME/.cache/shovey-fdroid" --sdk /path/to/selected-sdk --node-home /path/to/verified-node-v22.23.5
```

F-Droid obtains and cleans its own source checkout outside the working project,
then runs its source scanner, recipe and APK scanner. The local build skips the
recipe's root-only provisioning, as fdroidserver normally does. It does not skip
any scanners or substitute the ordinary Downloads build. Its unsigned APK is
`$HOME/.cache/shovey-fdroid/tmp/xyz.waozi.shovey_VERSIONCODE.apk`. A successful
local build is a prerequisite for release; the release workflow also requires
its independent builder image to reproduce the Downloads APK byte for byte.

## Server verification

In [Gitea Actions](https://git.waozi.xyz/waozi/shovey/actions), select
**F-Droid verification** and run it on `master` to check the latest pushed
commit. Re-run an existing job to check its original commit. Every push to
`master` triggers verification; a newer push cancels stale verification runs.
Disposable checkouts and build caches are removed after each job.

One job runs both builds in sequence on `build-native-shovey`. F-Droid fetches
its own disposable checkout from Gitea over loopback. The Git URL rewrite is
limited to this step, so the public recipe stays unchanged. `scripts/fdroid-ci.py`
runs `fdroid build --test --scan-binary` with source scanning enabled. The job
checks both checkout revisions against the event SHA, then independently runs
`make android-fdroid` in the Actions checkout with a separate empty build cache.
The final step prints both SHA-256 hashes, checks the Gradle sources and both
APKs for Google libraries, requires byte equality with `cmp` and rejects a
signed result. This workflow never signs or publishes. GitHub's independent
release verification remains in place.

Build has Debian's `fdroidserver` 2.4.2, OpenJDK 21 and the native packages in
`build.yml`. Under `/usr/local/lib/gitea-native/shovey-fdroid/`, the runner uses
`node-v22.23.5-linux-x64/` extracted after checking the recipe's SHA-256 and
`android-sdk/` containing only `build-tools/36.0.0`, `platforms/android-36`,
`ndk/28.2.13676358` and `cmake/3.22.1`. When changing pins, provision the matching
tools there and update the workflow paths. Jobs run without root access.
