# Shovey changelog

## [Unreleased]

- Start faster: read the campaign from a prebuilt level file and look sprites up when first drawn.

- Build, play and attach the Windows download in the GitHub workflow for each published release, so Windows never builds on the self-hosted Gitea machines; Gitea publishes the APK and the Linux download.

- Encode the accessibility test probe with the shared JSON host codec and use the neutral counted-byte string API.

- Check Island grants, package addresses and ZX01 package bytes with the shared Grants checks (waozi/grants) instead of Shovey's own Lua copies, download the package from the node that issued the grant, and accept the ZX01 revisions the Ziran reader accepts.

- Refresh the README with a concise product introduction and links to technical documentation.

- Package current player and hosted images as ZX04 and require revision 4 with zero flags when checking payloads.

- Show the level number above the puzzle, make crate targets clearer on wood, and light up the house with a soft glow when all tasks are done.

- Run smoothly on slower phones: floors, walls and plants are drawn in one go.

## [0.6.180] - 2026-12-15

- Tap or swipe once to move one tile. Hold on the board or pause at the end of a swipe to keep moving. Release to stop.
- Keep movement smooth by pausing account, reward and reminder checks during puzzles and redrawing only the tiles that change.
- Update moving pieces and nearby wall edges when a pressure plate switches on or off. Load sound effects before play.
- Prevent a slow frame from turning a single swipe into several moves.

## [0.6.179] - 2026-12-14

- Show each level's saved star rating on the level map.

- Web players can claim login rewards before signing in. Creating an account
  keeps your progress. Signing in to an existing account combines progress
  and counts each reward once.
- Show coin packs as cards with bulk savings and a Dew price button.
- Walkable plants form small patches that leave paths clear. Moss blends into
  matching stonework around wall edges and corners.

- Open Missions to see the coins and hints for each day of the seven-day
  Log-in streak. Claim day seven to unlock Meadow, then complete another
  streak for Starlight. Both skins appear in the shop only after you earn them.
- Buy 1, 5 or 10 hints for 12, 50 or 90 coins. Larger packs cost less per hint.
- Earn three stars at 900 points and two at 600, based on the displayed score.
- Browse treasures in the Journal. Select a discovery to read its story.
- Refresh the title wallet when the account loads and save level results when
  playing immediately after a browser reload.
- Back from the level list opens the title instead of the completed level's
  result screen.

- Complete guide lessons automatically when you perform their actions, such as
  opening a lever gate or placing a crate on its mark.
- Show zero Dew while its balance loads.
- Include fonts for every web language, including Profile, and keep a single
  Profile header with its Back button.
- Keep surrounding pages still when embedded games load and start.

- Refresh level completion with gold stars, a clearer score and reward, and a
  single Next button. Hide the moves count on the completion screen.
- Highlight the whole abyss in the guide and draw reliable direction icons in hints.
- Focus the public start screen on the game, removing the carousel and editor
  entry. Show Dew beneath coins.

- Keep coins, skins and hints with your account on every device. A level and
  a day's chest count once. Your account node keeps a readable history of
  balance changes, including changes made while offline.
- Google Play and direct Android downloads save progress to a temporary
  account. Signing in combines unique rewards from both accounts. F-Droid
  waits for you to sign in and then uses your online wallet.
- Show only your Dew balance on the Dew page.

- Track nine achievements for Classic wins, three-star scores, collectibles and
  the secret chest. Count earlier wins and keep progress separate by player.
- Add icons and hand cursors to the Profile actions.

- Keep Shovey and the editor in proportion when resizing or returning to a browser tab.
- Fix a crash when opening Profile.

- Explore the new Shovey homepage with a full-screen garden, a one-click Play button
  and a look inside Classic.

- Show hints promptly on moving boards and editor test levels, and keep downloaded
  solutions available after restarting the game.

- Publish approved campaigns with the current native signed Mesh client.

- Keep browser game data in verified bounded packages for Pages hosting.
- Build the production Classic player and editor from the Lua entry using the
  current Ziran compiler and LÖVE implementation.
- Load the protected Island guest after ownership verification, keeping private
  boards out of public assets and preserving published package hashes.
- Retain the original save identity and Android package when building the new player.
- Remove superseded Ziran build scripts and package CrazyGames builds without
  the legacy compiler.

- Explain optional Dew purchases and referral rewards in the F-Droid listing.

- Show the completion coin reward inside the level-complete modal.
- Steer with the physical WASD keys on every keyboard layout.
- Right-size the cover art and cap oversized decoded pictures to cut resident memory.
- Use current portable player and editor guests with embedded assets and the
  original save identity inside compatible hosts.
- Save Classic before the first move and retry failed checkpoint writes when
  the host asks to save, so play can resume from the last saved move.
- Build Linux, Windows, browser and Android editions from the same Lua entry;
  retain Play Billing only in the Google Play edition.
- Browse Classic in a faster level grid with a compact header and advance in numerical order.
- Manage the account, invite codes and Dew from the full-screen Profile.
- Port the developer editor, account profile, shop and solver to the current
  runtime and replace their old-language build and test entry points.

## [0.6.178] - 2026-11-28

- Show the current level on the play button, with the level selector to its left.
- Give useful hints from the current puzzle position, highlight the next target, and recover after walking detours.
- Show the hint allowance in the game toolbar and reveal hints in one tap over the board.
- Put Settings at the top right, keep settings over the visible board, and show a compact illustrated guide.
- Refresh the home actions and game controls with raised buttons.
- Make portal colours distinct, enlarge the spinning red marker, and make available treasure glow and sparkle.

## [0.6.177] - 2026-11-28

- Show the crate-goal tutorial only on boards with crate goals, highlighting an empty goal instead of an arbitrary crate.

- Give grass, water and wooden floors continuous patterns, with quieter grass and steady water colour.
- Make Android gameplay smoother and reduce drawing overhead.

- Handle Android Back once so Continue and Levels remain usable after returning to the title.

- Align the guest profile at the top right and keep the title controls together when the leaderboard is hidden.

- Keep bundled levels playable before choosing whether to download updates; downloads remain opt-in through Help.
- Hide the unreleased Island campaign from the player.

## [0.6.176] - 2026-11-27

- Simplify daily chests to artwork, the coin reward and a Claim action; keep streak details in Help.
- Reduce tutorial cards to the mechanic tip and Got it, with shorter labels across all twelve languages.
- Replace the results instruction with a clear Next button while keeping tap-anywhere continuation.

## [0.6.175] - 2026-11-27

- Keep the game visible behind Profile dialogs, hide leaderboard actions when signed out, and let Escape close web dialogs without stopping the game.
- Replace blurry Classic, Editor and Island title scenes with clearer artwork at higher resolution, including the startup screens.

- Restore the original-style open sensor rings and paint splats, and give timber walls raised wooden braces.
- Inset crate-goal markings and add outlined amber corners for contrast across floor materials.
- Join every wall material using 47 neighbor-aware edge and corner sprites; use plain timber without metal bands.
- Draw ball pits over their floor and mirror lasers as steady connected beams.
- Simplify the daily chest by removing the numbered weekly grid.
- Redesign Classic tiles, scenery and characters with modern shaded artwork.
- Share a deduplicated sprite atlas across the player, editor, skins and board orientations.
- Distinguish shooter warnings from live bolts and show a Restart button after the defeat animation.
- Restore Shovey’s round overhead silhouette across all Classic skins.
- Give masonry walls raised caps and visible sides in their original material colors.
- Let players tap anywhere on the Classic level results to continue.

## [0.6.174] - 2026-11-26

- Group profile pictures by app in expandable collections, with shared unlocks and visible locked choices.
- Redesign Classic 89–93 with timed enemy fire, crate cover, switch gates, collapsing floors and decoy portals into sealed traps.
- Show enemy charge and firing lanes; preserve their timing in saved attempts and hints.
- Hide Dew and token balances during gameplay.
- Make crate destination markings thin and clear on dark tiled floors; preserve the original wooden box appearance.
- Show available reward chests open with a gentle golden glow.
- Show the equipped Shovey skin as the title-bar profile picture, so a wardrobe choice appears at once instead of a separate static portrait.

## [0.6.173] - 2026-11-21

- Give Map its own title-screen action; Play and Continue resume the saved attempt or enter the next available puzzle.
- Unify game controls and Profile with warm parchment surfaces and forest-green actions.
- Keep the Profile avatar separate from the game character and refresh account picture changes while Profile is open.
- Avoid showing the password-backup prompt before the account's backup check finishes.
- Keep Android camera and navigation insets black, remove extra space above controls, and eliminate gaps between map tiles.

## [0.6.172] - 2026-11-21

- Restore Android title pictures, maps, and game artwork.
- Fix Android startup failing before the game opens.
- Keep Classic and the Editor available in the installed game without another download.

- Build the Editor with the game's code inside its own download, as Ziran's one-format bundles require, instead of linking the game at run time.

## [0.6.171] - 2026-11-14

- Unlock Shovey Island with one press on its Unlock button, at the price the button shows, with no separate panel or confirmation.
- Show Play on Island straight away for an account that already unlocked it, instead of Unlock and a price check.
- Show Classic and Shovey Island as their title banners when starting a new level in the Editor.

## [0.6.170] - 2026-11-13

- Reduce Android download size by optimizing release code and removing unused resources.
- Share Classic and Island controls, layout and score results, using game artwork.
- Open Island on its focused map, with the first 30 levels climbing upward from the port.
- Unlock Island on the current screen while preserving purchases and saved progress.
- Require ordinary fruit before finishing Island levels; allow house entry from below and clear forward star throws.
- Rebuild Island level 13 with a safe start and a fruit-and-star puzzle.
- Replace gameplay Help with saved level hints, extra hint packs and one-time treasure/floor rewards; keep movement settings accessible.
- Open the collectibles book during play, hide undiscovered entry text and remove hiding-location spoilers and the gameplay level counter.
- Recover from missing or stalled level pictures instead of leaving the loading cover locked.

## [0.6.169] - 2026-11-07

- Runs in the latest Inner Breeze and Arcade.

## [0.6.168] - 2026-11-04

- Play the first 30 Island levels with working downloads and a working Play button.
- Start Classic or Island levels of your own from the Editor.
- Follow Shovey in his map circle, with more water along the landscape coast and a secret on the beach.

## [0.6.167] - 2026-11-03

- The level result, book, shop and item texts show again in every language.
- Your account's progress arrives quietly and quickly; the map no longer says it is loading.

## [0.6.166] - 2026-11-03

- The Editor opens Shovey Island levels of your own once Island is unlocked; until then its Island row unlocks Island.
- On the F-Droid and direct Android APK, Island downloads after you unlock it.

## [0.6.165] - 2026-11-03

- Explore Classic on one painted map in portrait and landscape, full screen from first play, with a garden beside the first level. Scroll the whole map from edge to edge.
- Forks use branch names such as A1 and B1 until they rejoin; secret levels use an S suffix away from the main route. Secret rooms stay hidden on the map until you find them.
- See larger, evenly spaced level circles that fill with colour when completed, with progress based on stars.
- Fewer moves earn more stars in regular levels, best scores are saved, and finishing a regular level shows its stars and score. Secret rooms return to the map without ratings or scores.
- Move Shovey between circles with keyboard or on-screen controls, and press Escape in a level to return to the map.
- Play rebuilt versions of levels 94 and 97–99.
- The Editor works whether or not you are signed in. Start a new level or open one of your own.
- Island's cover and unlock page show its price on the Unlock button, and the locked Island button opens that page.
- Open Shovey on the same full title in Arcade and standalone, with swipeable covers, the shop, daily chest, wallet and Profile.
- Invite friends with a referral code: receive 20 Dew immediately after accepting a valid code, without a purchase. Earn 5% Dew when invited friends buy Dew, and see everyone who accepted with their acceptance dates.

## [0.6.164] - 2026-11-02

- Password fields start empty and show one star for each character you type.
- Explore Classic on a painted map with two-axis navigation, six branching routes and discovered secret islands. Browse only a few locked levels ahead.
- Browse the same map in the Editor and preview a board before opening it for editing.
- Open local Classic with downloads turned off, without a rejected network request.

- Match the Profile portrait to the selected Shovey skin immediately, preserving its stone frame.
- Find bundled Shovey Island between Classic and the Editor and buy access with a confirmed Dew quote, without a separate download.
- The Editor's level previews work again, and any level you have unlocked opens for editing.
- Paint barrels in the Editor as pushable pieces, like crates.
- Discover 16 one-time treasures across Classic and find Collectibles to the left of your Profile portrait.
- Sign in across Waozi apps with the shared Profile, and restore password-protected backups named after your username.
- Classic 125 now needs its crate and both movable barrels on marks after their shared button work, keeping the puzzle active without adding walls.
- Push barrels like wooden crates, including onto marks and into water, while keeping their barrel appearance and existing saved progress.
- Rebuild Classic 93 with hive crossings and Classic 97–99 as brick buildings with pressure plates, star relays and painted-ball puzzles. Preserve old campaign downloads, custom boards and earned progress.
- Return to the level last selected or played, including after reopening the game, while keeping later unlocked progress.
- See while signed-in account progress is still loading, without delaying local play.
- Pip does not repeat introductions already covered by synced account progress.
- Back from a host-opened shop or chest returns to the screen that opened it.
- Visit Shovey's shop, claim the daily chest, and open Profile and Leaderboard with painted icons.
- Sharing collections cancels safely when accounts change and keeps drafts when requests fail.
- Pip's tips now stay visible without blocking movement or pausing the board.
- Pip's tips glow on what they point at, and a tap anywhere continues them without moving Shovey.
- A self-contained browser package is available for CrazyGames submission, with local guest play and saved progress.

## [0.6.163] - 2026-10-29

- Keep named collections in the Editor, share them with friends or everyone, and add new private collections from Explore.
- Mirror and laser names and the level heading display correctly in every language.

## [0.6.162] - 2026-10-29

- Coloured pits have new artwork.
- On a computer, play starts without asking how to move.

## [0.6.161] - 2026-10-29

- Lava in the caves: step in and you fall, and nothing can be pushed there.
- New and harder levels: a frozen pond, a forest lake, reversed dens and a lava ring at 118.

## [0.6.160] - 2026-10-29

- Push mirrors to turn laser beams onto their receivers.
- New forest scenery: pines, fallen logs, mossy boulders, ferns and forest floor.
- Runs in Breeze 2.1.61's smaller app format.
- The Google Play edition is also an APK download.

## [0.6.159] - 2026-10-28

- Buy a small 10 Dew pack in the Google Play edition and see each larger pack’s savings per Dew.

## [0.6.158] - 2026-10-27

- In the Google Play version, buy Dew in Profile through Google Play.
- Pip explains wooden doors when Shovey walks up to one, rather than when the level starts.

## [0.6.157] - 2026-10-27

- Pip's tips keep what he points at in view: his card moves under the top bar when it would cover it, such as the home in level 1.

## [0.6.156] - 2026-10-27

- Finishing all 175 levels opens a reward window: press Claim to get your Dew. The first 10 players to finish get 100 Dew, the next 20 get 50, players up to the 100th get 20, and everyone after gets 5.

## [0.6.155] - 2026-10-27

- Set an account alias with capitals, an @ or spaces; a taken alias now says so.

## [0.6.154] - 2026-10-26

- Keep opened chests open across restarts and account sync; show the blue Dew diamond only while their reward is unclaimed.
- Show an empty open chest after its Dew is claimed.
- Use corrected campaign boards after an update, including level 29 when an older campaign was cached offline.

## [0.6.153] - 2026-10-26

- Recover rewards automatically for older synced saves.

## [0.6.152] - 2026-10-26

- Keep earned unlocks and let older synced saves claim their Dew rewards after the security upgrade.

## [0.6.151] - 2026-10-26

- Show title screens in their original full colours, with a quick preview before the full artwork appears.
- Keep title logos coloured during fades.
- Use Claim reward and explain when a connection or synced completion history is needed.
- Solve a new gate-and-paint workshop in Classic 73 and a colour-cycle ice pavilion in Classic 74.
- Play a revised Classic 75; star blocks start separated and animate when pushed together.
- Open level selection at your furthest unlocked level, including after replaying earlier puzzles.
- Meet Pip for brief explanations when a new puzzle mechanic appears.
- Use a larger movement pad with more edge padding in portrait and landscape.

## [0.6.150] - 2026-10-26

- Play the current approved Classic campaign from the private editor.
- Solve puzzles that use wooden crates as bridges across water.
- Move by right-clicking the board.

## [0.6.149] - 2026-10-26

- Reopen a secret chest until its Dew is claimed, and show an empty chest after a confirmed claim.
- Keep the whole board visible while its tile images and animations load.

## [0.6.148] - 2026-10-25

- Play the approved Classic campaign through level 175.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.147] - 2026-10-25

- Keep movement and unfinished puzzles offline; sync earned unlocks only after completing a level.
- Preserve your active board when account progress arrives or changes.
- Play more varied Classic puzzles, including the redesigned beach and ice challenges.
- Discover a hidden treasure cove through the beach, with secret rooms kept out of the level selector.
- Keep local completion routes and map versions for optional account evidence.

## [0.6.146] - 2026-10-25

- Play the approved Classic campaign through level 175.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.145] - 2026-10-25

- Play the approved Classic campaign through level 175.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.144] - 2026-10-25

- Play the approved Classic campaign through level 175.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.143] - 2026-10-25

- Play the approved Classic campaign through level 175.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.142] - 2026-10-25

- Keep every move and unfinished puzzle on this device.
- Share earned level unlocks after completing puzzles; account updates never rewind an active game.
- Keep account progress separate when switching accounts.

## [0.6.141] - 2026-10-24

- Play the approved Classic campaign through level 175.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.140] - 2026-10-24

- Play the approved Classic campaign through level 144.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.139] - 2026-10-24

- Play the approved Classic campaign through level 143.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.138] - 2026-10-24

- Play the approved Classic campaign through level 143.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.137] - 2026-10-24

- Play the approved Classic campaign through level 143.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.136] - 2026-10-24

- Play the approved Classic campaign through level 143.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.135] - 2026-10-24

- Play the approved Classic campaign through level 143.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.134] - 2026-10-24

- Play the approved Classic campaign through level 133.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.133] - 2026-10-24

- Play the approved Classic campaign through level 133.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.132] - 2026-10-24

- Play the approved Classic campaign through level 133.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.131] - 2026-10-24

- Play the approved Classic campaign through level 131.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.130] - 2026-10-24

- Play the approved Classic campaign through level 130.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.129] - 2026-10-24

- Play the approved Classic campaign through level 130.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.128] - 2026-10-24

- Play the approved Classic campaign through level 127.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.127] - 2026-10-24

- Play the approved Classic campaign through level 126.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.126] - 2026-10-24

- Play the approved Classic campaign through level 122.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.125] - 2026-10-24

- Play the approved Classic campaign through level 121.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.124] - 2026-10-24

- Play the approved Classic campaign through level 118.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.123] - 2026-10-24

- Play the approved Classic campaign through level 117.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.122] - 2026-10-24

- Play the approved Classic campaign through level 117.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.121] - 2026-10-24

- Play the approved Classic campaign through level 117.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.120] - 2026-10-24

- Play the approved Classic campaign through level 111.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.119] - 2026-10-24

- Play the approved Classic campaign through level 111.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.118] - 2026-10-24

- Play the approved Classic campaign through level 111.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.117] - 2026-10-23

- Play the approved Classic campaign through level 110.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.116] - 2026-10-23

- Play the approved Classic campaign through level 105.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.115] - 2026-10-23

- Play the approved Classic campaign through level 105.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.114] - 2026-10-23

- Play the approved Classic campaign through level 105.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.113] - 2026-10-23

- Play the approved Classic campaign through level 103.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.112] - 2026-10-23

- Play the approved Classic campaign through level 100.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.111] - 2026-10-23

- The profile has one simple account card: create an account, import your key or link another device.
- Import a key file or a copied key on Android, and back your key up to a file.
- Account pages scroll, and the connection code only appears when you link a device.
- Nodes have their own screen showing what you are connected to.
- Text shows clearly on Android 9 and older.
## [0.6.110] - 2026-10-23

- The first lightning touch shows a glow and sparks as Shovey gains a charge.
- Includes the approved Classic campaign through level 100.

## [0.6.109] - 2026-10-23

- Play the approved Classic campaign through level 100.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.108] - 2026-10-23

- Play the approved Classic campaign through level 91.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.107] - 2026-10-23

- Play the approved Classic campaign through level 90.
- Choose swipe or a movement pad before the first level.
- The first levels show a short tip above the board.
- Throws, bombs, pits and the open house now animate; idle pieces glow softly.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.

## [0.6.105] - 2026-10-23

- Play the approved Classic campaign through level 88.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.104] - 2026-10-23

- Play the approved Classic campaign through level 85.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.103] - 2026-10-23

- Play the approved Classic campaign through level 81.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.102] - 2026-10-23

- Play the approved Classic campaign through level 80.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.101] - 2026-10-23

- Play the approved Classic campaign through level 78.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.100] - 2026-10-23

- Play the approved Classic campaign through level 75.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.99] - 2026-10-23

- Play the approved Classic campaign through level 71.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.98] - 2026-10-23

- Play the approved Classic campaign through level 70.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.97] - 2026-10-23

- Play the approved Classic campaign through level 61.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.96] - 2026-10-23

- Play the approved Classic campaign through level 60.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.95] - 2026-10-23

- Play the approved Classic campaign through level 59.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.94] - 2026-10-23

- Play the approved Classic campaign through level 58.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.93] - 2026-10-23

- Play the approved Classic campaign through level 57.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.92] - 2026-10-23

- Play the approved Classic campaign through level 56.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.91] - 2026-10-23

- Play the approved Classic campaign through level 55.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.90] - 2026-10-23

- Play the approved Classic campaign through level 51.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.89] - 2026-10-23

- Play the approved Classic campaign through level 50.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.88] - 2026-10-23

- Play the approved Classic campaign through level 50.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.87] - 2026-10-23

- Play the approved Classic campaign through level 48.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.86] - 2026-10-23

- Play the approved Classic campaign through level 47.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.85] - 2026-10-23

- Play the approved Classic campaign through level 46.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.84] - 2026-10-23

- Play the approved Classic campaign through level 45.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.83] - 2026-10-23

- Play the approved Classic campaign through level 39.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.82] - 2026-10-23

- Play the approved Classic campaign through level 38.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.81] - 2026-10-22

- Play the approved Classic campaign through level 37.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.80] - 2026-10-22

- Play the approved Classic campaign through level 36.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.79] - 2026-10-22

- Play the approved Classic campaign through level 36.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.78] - 2026-10-22

- Play the approved Classic campaign through level 35.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.77] - 2026-10-22

- Use the shared Profile on the web and keep accounts saved in this browser.
- Show Dew balance directly in Profile and identify players by username or public ID.
- Restore node requests for connected standalone accounts and remove the separate Dew shortcut.

## [0.6.76] - 2026-10-22

- Keep Levels, Help and sound at the top of the title artwork.
- Replace the title header when opening Help and include every Classic object and terrain tile.

## [0.6.75] - 2026-10-22

- Open Classic directly when entering from Arcade’s game carousel.
- Share the smooth cover navigation between Arcade and standalone Shovey.

## [0.6.74] - 2026-10-22

- Play the approved Classic campaign through level 34.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.73] - 2026-10-22

- Play the approved Classic campaign through level 33.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.72] - 2026-10-22

- Play the approved Classic campaign through level 33.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.71] - 2026-10-22

- Play the approved Classic campaign through level 33.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.70] - 2026-10-22

- Play the approved Classic campaign through level 33.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.69] - 2026-10-22

- Play the approved Classic campaign through level 32.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.68] - 2026-10-22

- Play the approved Classic campaign through level 32.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.67] - 2026-10-22

- Play the approved Classic campaign through level 31.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.66] - 2026-10-22

- Play the approved Classic campaign through level 31.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.65] - 2026-10-22

- Play the approved Classic campaign through level 31.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.64] - 2026-10-22

- Play the approved Classic campaign through level 31.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.63] - 2026-10-22

- Play the approved Classic campaign through level 31.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.62] - 2026-10-22

- Play the approved Classic campaign through level 31.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.61] - 2026-10-22

- Play the approved Classic campaign through level 31.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.60] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.59] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.58] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.57] - 2026-10-22

- Play online, see lowered button walls clearly, and keep browser animation running reliably.

## [0.6.56] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.55] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.54] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.53] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.52] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.51] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.50] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.49] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.48] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.47] - 2026-10-22

- Play the approved Classic campaign through level 30.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.46] - 2026-10-22

- Play the approved Classic campaign through level 29.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.45] - 2026-10-22

- Play the approved Classic campaign through level 29.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.44] - 2026-10-22

- Play the approved Classic campaign through level 29.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.43] - 2026-10-22

- Play the approved Classic campaign through level 29.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.42] - 2026-10-22

- Play the approved Classic campaign through level 29.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.41] - 2026-10-22

- Play the approved Classic campaign through level 28.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.40] - 2026-10-22

- Connected abyss openings stay dark without pale tile seams at mobile display scales.
- Play updated Classic puzzles with checked winning routes.

## [0.6.39] - 2026-10-22

- The integrated editor follows screen orientation while painting and testing levels.
- Keep controls aligned with the board when rotating.
## [0.6.38] - 2026-10-22

- Play the approved Classic campaign through level 28.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.37] - 2026-10-22

- Play the approved Classic campaign through level 28.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.36] - 2026-10-22

- Play the approved Classic campaign through level 27.
- All objects stop at the abyss and leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.35] - 2026-10-22

- Play the approved Classic campaign through level 27.
- Balls stop at the abyss; falling objects leave it open.
- Keep your progress and use the integrated level editor.
## [0.6.34] - 2026-10-22

- Play the approved Classic campaign through level 27.
- Animals and fish choose their own directions from their first step and wander through open spaces.
- Keep your progress and use the integrated level editor.
## [0.6.33] - 2026-10-22

- Play the approved Classic campaign through level 27.
- Animals and fish choose their own directions from their first step and wander through open spaces.
- Keep your progress and use the integrated level editor.
## [0.6.32] - 2026-10-22

- Play the approved Classic campaign through level 27.
- Animals and fish choose their own directions from their first step and wander through open spaces.
- Keep your progress and use the integrated level editor.
## [0.6.31] - 2026-10-22

- Play the approved Classic campaign through level 27.
- Animals and fish choose their own directions from their first step and wander through open spaces.
- Keep your progress and use the integrated level editor.
## [0.6.30] - 2026-10-22

- Play the approved Classic campaign through level 26.
- Animals and fish choose their own directions from their first step and wander through open spaces.
- Keep your progress and use the integrated level editor.
## [0.6.29] - 2026-10-22

- Play the approved Classic campaign through level 26.
- Place doors directly in any wall; opening them reveals the matching floor.
- Use mossy walls for every material with matching colored pressure buttons.
- Use any matching lever to switch every gate of its color.
- Keep your progress and use the integrated level editor.
## [0.6.28] - 2026-10-22

- Play the approved Classic campaign through level 25.
- Place doors directly in any wall; opening them reveals the matching floor.
- Use mossy walls for every material with matching colored pressure buttons.
- Use any matching lever to switch every gate of its color.
- Keep your progress and use the integrated level editor.
## [0.6.27] - 2026-10-22

- Play the approved Classic campaign through level 24.
- Place doors directly in any wall; opening them reveals the matching floor.
- Use mossy walls for every material with matching colored pressure buttons.
- Use any matching lever to switch every gate of its color.
- Keep your progress and use the integrated level editor.
## [0.6.26] - 2026-10-22

- Play the approved Classic campaign through level 23.
- Place doors directly in any wall; opening them reveals the matching floor.
- Use mossy walls for every material with matching colored pressure buttons.
- Use any matching lever to switch every gate of its color.
- Keep your progress and use the integrated level editor.
## [0.6.25] - 2026-10-22

- Play the approved Classic campaign through level 23.
- Place doors directly in any wall; opening them reveals the matching floor.
- Use mossy walls for every material with matching colored pressure buttons.
- Use any matching lever to switch every gate of its color.
- Keep your progress and use the integrated level editor.
## [0.6.24] - 2026-10-22

- Play the approved Classic campaign through level 20.
- Use any matching lever to open or close every gate of its color.
- Larger doors share the stone walls’ frame and texture.
- Orange levers and gates keep their color in both states.
- Keep your progress and use the integrated level editor.
## [0.6.23] - 2026-10-22

- Play the approved Classic campaign through level 20.
- Keep your progress while later levels are being edited.
- Use opposite-state colored gates and a straight lilac trail marker.
- Replace the chicken with an upright garden duck in four views.
## [0.6.22] - 2026-10-22

- Add initially open gates that close when their matching lever is switched on.
- Replace the chicken with a garden duck drawn separately in four directions.
- Restore the trail marker to a lilac ring with a horizontal bar.
- Play the approved Classic campaign through level 20.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.21] - 2026-10-22

- Play the approved Classic campaign through level 20.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.20] - 2026-10-22

- Play the approved Classic campaign through level 19.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.19] - 2026-10-22

- Add solid boulders in place of the pebble brush.
- Saved wins remain valid when later input was recorded after completion.
- Play the approved Classic campaign through level 19.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.18] - 2026-10-22

- Play the approved Classic campaign through level 19.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.17] - 2026-10-22

- Play the approved Classic campaign through level 19.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.16] - 2026-10-22

- Restore neutral grey, textured stone walls with strong recessed bevels.
- Fish swim between water tiles without sprite animation.
- Match red, blue and green levers to independent gate groups and choose matching door colours.
- Add a door that opens when walked through and a floor lantern that blocks movement.
## [0.6.15] - 2026-10-22

- Stone walls have cleaner bevels and a recessed center matching the other walls.
- Add walkable moss, slate, brick, sandstone and timber floors to match every wall material.
## [0.6.14] - 2026-10-22

- Play the approved Classic campaign through level 19.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.13] - 2026-10-22

- Play the approved Classic campaign through level 19.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.12] - 2026-10-22

- Play the approved Classic campaign through level 19.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.11] - 2026-10-21

- Use the Back button to return from play or level selection.
- Older Inner Breeze versions keep their existing Back button.
- The approved Classic campaign ends at level 19.
## [0.6.10] - 2026-10-21

- Return to the Shovey chooser with a clearly labelled Back button from the board or level selector.
- Play the approved Classic campaign through level 19 while later levels remain in the editor.
## [0.6.8] - 2026-10-21

- Play the approved Classic campaign through level 19.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.7] - 2026-10-21

- Play the approved Classic campaign through level 19.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
- Trees have a fuller leafy crown and a clearly visible brown trunk.

## [0.6.6] - 2026-10-21

- Play the approved Classic campaign through level 18.
- Keep your progress while later levels are being edited.
- Clearer animal directions, recessed green pressure buttons and quick portal travel.
## [0.6.5] - 2026-10-20

- Friends can compare how many levels you have solved on Inner Breeze's Leaderboard.

## [0.6.4] - 2026-10-20

- Hold a press or touch on the board to keep walking.

## [0.6.3] - 2026-10-20

- Keep Inner Breeze's bottom navigation visible while playing.

## [0.6.2] - 2026-10-20

- Every screen keeps Shovey's own slate, stone and green look, whatever app it runs in.

## [0.6.1] - 2026-10-20

- Swipe anywhere on the game screen to move, not only on the board.
- The top bar shows Levels, Restart and Help as icons, so the level's name fits.

## [0.6.0] - 2026-10-19

- Shovey is the game's new name everywhere, with a new public hero image and screenshots.
- The checker proves story levels with replayed routes, including level 154's ten-crate puzzle.
- Play the same Shovey bundle in the browser and on itch.io.
- The board tiles touch without seams inside Arcade and the desktop app.
- A new story puzzle joins the courtyard, and the later levels keep their places.

## [0.5.1] - 2026-10-19

- No lines between the board's tiles when Shovey runs inside another app.
- New layouts for levels 2, 4 and 5.
- The gate a button opens is a mossy stone block again.
- Star blocks are stone blocks with a bright star; pits fill their whole tile; a little more colour.

## [0.5.0] - 2026-10-19

- Soft sound effects for pushes, pits, goals, pickups, doors and wins on desktop.
- New pixel art with grey stone walls, a plain floor and coloured pits for the balls.
- No move or piece counters under the board.
- Restart always restarts the puzzle you see, also in games saved before the new puzzles.

## [0.4.0] - 2026-10-18

- New artwork for every board piece, for Shovey and for the game card.
- 154 puzzles with new layouts and a new finale; more come in later updates.
- Opening the game goes straight to your newest unlocked level; Levels
  still lets you replay any unlocked puzzle.
- The board fills the screen in portrait and landscape, under one compact bar.
- Play by touch: swipe or tap on the board, or hold the on-screen joystick,
  which steps out of the way while you use a keyboard.
- Follows the light or dark look of the app it runs in.

## [0.3.0] - 2026-10-18

- See the whole starting board on each unlocked level card.
- Recognize locked and completed puzzles by lock and check icons.
- Keep future puzzles locked and replay available puzzles from their first boards.

## [0.2.1] - 2026-10-18

- Completing a puzzle automatically starts the next one.
- Choosing a level starts it from the beginning.
- Play the shadow puzzles, with corrected portals, projectile obstruction and moving paths.

## [0.2.0] - 2026-10-18

- Finish a puzzle to unlock the next one; future puzzles stay locked.
- Choose available puzzles from the level selector and see completed ones.
- Preserve existing saved positions when adding campaign progress.

## [0.1.0] - 2026-10-18

- Play 174 Classic puzzles and a finale in Arcade.
- Move with arrow keys or the on-screen arrows, restart a puzzle, and read
  the illustrated object guide.
- Continue the same position after returning to the library or restarting.
