# Shovey

## Unreleased
- Removed decorations stay gone when you reload a saved board.

## [0.7.4] - 2026-12-30

- The Windows version builds again and is part of the release.

## [0.7.3] - 2026-12-30

- Shovey sails home in a real sailing boat with a striped sail, a flag and foam in its wake. The tip about the boat lights up the whole boat.
- The shot button shows a clean target.
- Levels with blocks that move on their own no longer freeze for a moment every second. Long slides spread their work over several frames.
- The browser game draws far more smoothly on slow phones: the board waits for nothing inside a frame, a move checks only the cells it can change, and its sound and save follow in the next frames. Slides, doors, keys and gates redraw only the cells around them. The title keeps its buttons as one picture, and records sync in small parts between frames. The board that Play or Next opens gets ready ahead, and a win saves over several frames.
- Starting the browser game shows one steady picture until the title is ready. A finished board fades into its result and the next board fades out of it, without dark or bright flashes in between. Taps no longer tint the screen blue on Android. A tapped page fades out at once and the board opens behind the full cover. Records sync after the stars have landed.
- Starting the game no longer flickers. The title picture and logo fade in together and stay in place until the buttons fade in, in the browser and in the app. The Android start screen is plain night sky, without a small logo that jumped to the title's size.
- The end of a level has a new animation: the card rises in, each star lands with a glint, the score counts up and the coins follow. The browser game no longer stutters there, when a level opens or on Next: the card and the next board get ready ahead, piece by piece.
- The final voyage is new: the boat sails bow first out to the open sea in portrait and landscape, and the sea moves and glitters without a seam. It runs smoothly on slow phones. The credits end by themselves and lead back to the title.
- While you hold to keep moving, swiping another way or sliding to another arm of the pad turns and keeps moving that way.
- Levels redraws only what changed on Linux displays without a graphics card, so the open page runs smoothly there.
- Shop and Missions read the chest once per frame and retry offline skin sync during wallet refreshes.
- Startup loads extra skins and moss artwork on first use. Muted games skip sound loading until you turn sound on. Embedded play skips the title logo.
- The board and toolbar share one canvas and skip unused image regions, including in the embedded game. The result screen opens before background sync, spreads wallet checks across frames, skips blank margins and reuses scores, artwork, buttons and each star as it settles. The guide skips movement setup for earlier boards and reuses lessons after a simple walk to the exit. Guide text and the direction pad reuse their layouts. Scrolling keeps the measurements of visible level numbers. The player reuses unchanged artwork on land and aboard boats. Highlighted hints skip repeated board checks.
- Island crossings reuse the backdrop, toolbar and departing board and skip offscreen columns and empty upper layers. Fish and sensors animate without redrawing the static floors beneath them. Lava tiles animate together in a single draw while reusing their shorelines. Animals skip idle checks between moves.
- Guests can play and save while profile storage opens. Android and web restore guest progress to an existing temporary profile before the first tap. Wins save progress, score and queued route together before background sync. Offline wins reuse the oldest pending receipt and retry local cleanup without resending accepted wins during the same session. Idle reward checks skip unchanged writes. Later guest rewards survive restart and stay separate from the original profile. Temporary profile setup, unavailable profiles and progress sync retry less often. Switching profiles during sync keeps wins and best moves separate. Offline scores sync across board updates and guest transfers. Stars appear only on the matching puzzle. Score checks reuse unchanged board and profile checksums.
- Offline coin saves retry independently for each profile. Short routes save in one proof write. Simple walks into a cleared house or boat skip board copies and save immediately. Ordinary steps skip animation replay, reuse unchanged campaign progress and board cells and retry failed saves even when you stop moving. Sound effects play at the mixer rate to avoid a pause on first use. Push sounds reuse unchanged board state. Moving objects skip empty cells when drawing. Crate pushes reuse unchanged terrain, target markings and closed houses.
- Shooter animations and sounds reuse known positions. Boards without animals or cracked walls skip scanning every tile for ground effects after a move.
- Next works while earned coins are waiting to save. Collectibles and hint pickups survive restart when the main save fails and the retry file saves. Profile imports save the collection in one write. Achievements save together and only format their summary when the profile opens. Stars, journal entries and collection achievements recover after temporary read errors. A stalled offline win no longer blocks later wins. Earlier routes survive failed reads. Wins retry failed receipt writes and recover interrupted scores after restart. Interrupted guest transfers resume without duplicating unchanged coins, chest days or hints.
- Naming a temporary profile or signing in now queues its saved winning routes for sync, including guest wins recovered after an interrupted signup. Rejected routes stay on the device without blocking later wins. Later signed-out wins stay on the device. Pending transfers and interrupted profile imports retry once a second.
- Tapping Play in a mobile browser keeps the keyboard closed and the whole board visible.

## [0.7.2] - 2026-12-28

- Gold frames make title and puzzle icons easier to spot. The hint count leaves more of the bulb visible.
- The board and frame fill their intended area on high-density screens and stay aligned with touch controls.
- Finishing the first puzzle while Android creates a local profile keeps the win and the next level available.
- Shop prices, discounts and the close button are easier to read in light and dark themes.
- Hosted Classic and the editor load the current boards and sprites and draw inside the host window.
- Classic uses less CPU to load boards, walk and push across open floor and draw the frame around a puzzle. Shooters and moving pieces need fewer board scans.
- The browser uses less CPU on the title and Levels screens.
- A twilight frame surrounds each puzzle, with gold-edged controls and a clearer hint counter.
- Levels now shows gold-framed previews, star ratings and illustrated locks in the twilight garden.
- Buy Dew opens in a dismissible window, skips the Shop on close and offers quick amounts, wallet and copy buttons, and a QR code only on request.
- Tap the trophy for Achievements or a balance to buy Coins or Dew. Shop and Missions now show only balances above the board.
- Profile sits at top left and Shop beside your balances at top right. Journal, Profile and Dew have new designs.
- The Shop now has illustrated coin bundles, savings badges and shortcuts to each section.
- Shop, Collections and Missions have new icons. The key-file reminder appears only when you create an account.
- The game keeps level editing in the separate editor.
- Missions shows seven days of rewards on a wooden board, and Dew has a new faceted blue icon.
- The title screen opens in a twilight garden with animated fireflies, a gold play button and a lightweight startup screen that tracks loading progress.
- Restoring a previous draft or collection after an edit on another device now syncs correctly.
