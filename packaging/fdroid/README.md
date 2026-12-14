# F-Droid

The recipe builds Shovey from source with `make android-fdroid`: Shovey's player (`scripts/player.py`) on the current Ziran Android runtime, from this repository's exact compiler pin in `packaging/toolchain.json` and package graph in `ziran.lock`. The shared `build.yml` recipe provisions SHA-256-pinned Node.js 22 and OpenJDK 21, and selects those tools explicitly for the source build.

Every release publishes that build, signed, as `shovey-VERSION-fdroid.apk`, on
the GitHub release, once F-Droid's own builder (`.github/workflows/fdroid.yml`)
has reproduced it byte for byte. Gitea's Downloads workflow builds and
publishes Shovey's own edition; GitHub's Downloads workflow builds the F-Droid
and Google Play editions and attaches them to the mirrored GitHub release,
where `Binaries` and `AllowedAPKSigningKeys` point F-Droid.

Update the existing fdroiddata merge request only after the release tag and signed APK are public. Its single build must name that release's full source commit, version and Android version code. A newer `version.json` alone does not mean the release is available.

Keep the merge request in Draft until the inclusion review is complete.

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
