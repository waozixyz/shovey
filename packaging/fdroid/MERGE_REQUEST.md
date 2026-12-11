# New app: Shovey

Shovey is a free puzzle adventure with a campaign and level editor. Listing text and screenshots are maintained upstream in Fastlane.

## Abstract for new app inclusion

### Please introduce the functions and usage of your app in summary, and also attach some screenshots.

Shovey is a local puzzle game: push colored balls into matching pits, move crates, collect items and find a path home. It includes a campaign, swipe/pad/keyboard controls, saved progress and an integrated level editor.

![Campaign](https://raw.githubusercontent.com/waozixyz/shovey/master/docs/screenshots/classic.png)
![Game](https://raw.githubusercontent.com/waozixyz/shovey/master/docs/screenshots/hero.png)
![Editor](https://raw.githubusercontent.com/waozixyz/shovey/master/docs/screenshots/editor.png)

### Please elaborate why you wrote this app. Please highlight the unique functions it provides over other similar apps in F-Droid.

The author is building a free puzzle adventure with interacting terrain, objects, animals and an editor that tests boards with the game’s own rules. It uses Lua and the open-source Ziran compiler’s LÖVE implementation, sharing portable game bundles across standalone and hosted versions.

## Optional paid currency and referrals

The Classic campaign and level editor are playable without payment or an
account. Optional Profile services include Dew, an account-based virtual
currency for optional shop purchases such as skins and coin packs. The F-Droid
edition offers Dew purchases with Monero at https://dew.waozi.xyz.

The app displays no ads and includes no advertising or analytics SDK. The
Profile's optional referral page describes our own referral program: referrers
receive 5% in Dew on referred users' paid purchases. Buying Dew and participating
in referrals are optional. Both are disclosed in the upstream Fastlane listing.
Charging for Dew does not change Shovey's BSD-3-Clause license.

The optional service's source is public too: the [Dew payment
page](https://github.com/waozixyz/dew) and [Mesh account and payment
backend](https://github.com/ziranlang/mesh). Profile supports choosing a node;
the default is https://api.waozi.xyz. Payment alone is not a reason to label a
service proprietary.

## Checklist

### Policy

* [ ] The app complies with the [inclusion criteria](https://f-droid.org/docs/Inclusion_Policy).
* [x] The original app author has been notified (and does not oppose the inclusion). If you are not the author, please paste the link of the reply from the author.
* [x] The upstream app source code repo contains the app metadata in a [Fastlane](https://gitlab.com/snippets/1895688) or [Triple-T](https://gitlab.com/snippets/1901490) folder structure. The summary and description must be included and images, icon, and changelog should also be provided for better user experience. The `en-US` locale must be included.

### Docs

* [x] Please read [the guide](https://gitlab.com/fdroid/fdroiddata/-/blob/master/CONTRIBUTING.md) first if this is your first contribution.
* [x] Please make sure your metadata follows the best practice in [our templates](https://gitlab.com/fdroid/fdroiddata/tree/master/templates).
* [x] Please read the [Build Metadata Reference](https://f-droid.org/docs/Build_Metadata_Reference/) and make sure your metadata is valid.
* [x] Please read the [Quick Start Guide](https://f-droid.org/en/docs/Submitting_to_F-Droid_Quick_Start_Guide/).

### Merge Request Setup

* [x] The title of this merge request should follow "New app: app name" format.
* [x] Please make sure your fdroiddata fork is public and your branch is not protected. See <https://docs.gitlab.com/user/project/repository/branches/protected/>.
* [ ] Please read [our Git guide](https://gitlab.com/fdroid/wiki/-/wikis/Tips-for-fdroiddata-contributors/Git-Usage) if you don't know how to rebase your branch. Don't rebase your branch if there is no conflict.
* [ ] All related [fdroiddata](https://gitlab.com/fdroid/fdroiddata/issues) and [RFP issues](https://gitlab.com/fdroid/rfp/issues) have been referenced in this merge request
* [x] Please only submit one app in one MR.

### Metadata

* [x] Metadata must be put in `metadata/<applicationId>.yml`.
* [x] Metadata must be a valid YAML file.
* [x] Metadata must use LF as line ending.
* [x] Don't add summary/description/changelog/images or anything that should be provided in upstream repo. Please check the Changes tab to make sure there is no other unrelated files added in the MR.
* [x] Releases are tagged and auto update is enabled unless there is a special reason.
* [x] There is an issue tracker and contact info of the author so that we can report bugs and contact the author.
* [x] An AuthorName must be added. It doesn't need to be the real name.
* [ ] External repos are added as git submodules instead of srclibs. Locked source dependencies are handled by the upstream build.
* [x] Enable [Reproducible Builds](https://f-droid.org/docs/Reproducible_Builds). We'll use your signature for improved security/reliability, also allowing users to switch between different channels. Do note that if you don't enable reproducible build then the apk will be signed with our key so you can't enable it later. If you can't enable this, please add the reasons here.
* [ ] Setup abi split if the APK is large and the splitted ones can be much smaller.
* [x] Only the latest versions should be kept in the metadata before it's merged. If you update the metadata, please replace the old versions with the new ones.
* [x] Don't add any disabled versions in the metadata.
* [x] The `commit` field should be the full hash. Please don't use tag or branch in commit.

### Pipeline

* [ ] All pipelines should pass.
* [ ] All warnings and errors in the Reports tab should be fixed or explained.
* [ ] F-Droid CI runners are under GitLab's FOSS program, so there's no need for you to pay for any CI time. If Gitlab starts asking for phone numbers or credit cards don't submit anything, just leave a note in the MR so we know we need to trigger the CI.

---------------------
