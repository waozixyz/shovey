import { ScrollResult } from "kryon/scroll";
import * as Game from "./shovey_view.zi";
import * as Campaign from "campaign_ui";
import * as Settings from "settings_ui";
import * as Wallet from "shop_state";
import * as Shop from "shop_view";
import * as Rewards from "rewards";
import { DewText, OpenHints } from "./shop_view.zi";
import {
  ShoveyLevelBoard,
  ShoveyLevelCount,
  ShoveyFinaleLevel,
  ShoveySecret
} from "engine";
import { ShoveyHighestUnlocked, ShoveyLevelUnlocked } from "progress";
import { LevelSelectFocus } from "level_select_focus";
import { LevelReplayDot, LevelReplayPump } from "level_replay";
import { BoardDisplayIndex, BoardLandscape } from "orientation";
import {
  GuideBit,
  GuideBoardTopics,
  GuideReplay,
  GuideTextKey,
  GuideNext,
  GuideFocus,
  GUIDE_TOPICS
} from "guide";
import {
  ControlsChosen,
  ControlsPad,
  ControlsSetPad,
  SoundMuted,
  SoundSetMuted,
  ICON_SOUND_ON,
  ICON_SOUND_OFF
} from "controls";
import { GameControlArt, CampaignResult, CampaignToolbar } from "game_controls_ui";
import { PipGlow, ShoveyDress } from "shovey_theme_ui";
import { Sin } from "std/math";
import {
  BookBack,
  BookFrame,
  BookIsOpen,
  BookOpen,
  BookRequest,
  BookToast
} from "collectible_book";
import { BoardSetSkin, board_sail } from "shovey_board";
import { HintToast } from "play_ui";
import { SHOVEY_SLATE } from "shovey_theme";
import { LeaveForGameSelection } from "controls";
import { AppService, AppSupports } from "kryon/app_context";
import { Session } from "kryon/session";
import { Rectangle, RectangleIntersection } from "kryon/geometry";
import { TileMapResult, TileMapCell } from "kryon/tile_map";
import { ColorFromPacked } from "kryon/drawing_props";
import { ButtonTone, ButtonEmphasis } from "kryon/control_props";
import { TextHeight } from "kryon/text_measure";
import { Wrap } from "kryon/text";
import { ActionModalAction, ModalFrameResult } from "kryon/modal";
import { ActionModal } from "kryon/tsx/action_modal";
import { ResolvedModal } from "kryon/tsx/modal";
import { FormatInteger } from "std/number_text";
import { TextUntilNul } from "std/text_buffer";
import { ScrollViewport } from "view_scopes";
import { GameText as Local } from "./shovey_view.zi";

export function Frame(): void {
  const frame = Game.frame;
  const width = float32(frame.width);
  const top = float32(frame.top);
  const bottom = float32(frame.height - frame.bottom);
  const screen: Rectangle = { x: 0.0, y: top, width: width, height: bottom - top };
  ShoveyDress(frame.session, width, top, bottom);
  let key = Game.ShoveyFrameKey();
  const back = key === s32(256) || key === s32(4);
  if (!Game.mini) {
    Shop.Request();
    Shop.Pump(frame.now, Game.ShoveyShopToday);
    BoardSetSkin(Shop.Skin());
    BookRequest();
    if (BookIsOpen()) {
      if (back) {
        BookBack();
      }
      if (BookFrame(frame.session, screen, Game.ShoveyOwner())) {
        return;
      }
    }
    if (Shop.IsOpen()) {
      if (back) {
        Shop.Back();
      }
      if (Shop.IsOpen()) {
        Shop.ShopFrame(frame.session, screen, frame.now, Game.ShoveyShopToday);
      }
      return;
    }
  }
  if (Rewards.reward_card >= s32(0)) {
    if (back) {
      nativeSet(nativeRef(Rewards.reward_card), s32(-1));
    }
    key = s32(0);
  }
  if (Game.selector_open && (key === s32(256) || key === s32(4))) {
    if (!Game.ShoveyBack()) {
      LeaveForGameSelection();
      return;
    }
    key = s32(0);
  }
  if (Game.selector_open) {
    LevelSelector(width, top, bottom);
    return;
  }
  if (Game.LevelResultScreen(width, top, bottom, key)) {
    return;
  }
  Game.EndingPump();
  if (key === s32(72) && !Game.mini && !Game.help_open && ControlsChosen()) {
    Game.HintOpen();
  }
  const hintKey = key;
  if (Game.hint_open || Game.help_open) {
    key = s32(0);
  }
  if (Game.ending_at > 0.0) {
    EndingScreen(width, top, bottom, key);
    return;
  }
  const walking = Game.ShoveyWalkActive();
  const cinematic = walking || board_sail >= 0.0;
  if (!cinematic && ClassicPlayToolbar(width, top, Game.mini)) {
    return;
  }
  const statusY = top + 52.0;
  const board: Rectangle = {
    x: 8.0,
    y: statusY,
    width: width - 16.0,
    height: bottom - statusY - 8.0
  };
  Game.ShoveyPlay(
    width,
    top,
    bottom,
    statusY,
    board,
    screen,
    walking,
    cinematic,
    key,
    hintKey
  );
}

export function PlayOverlays(
  width: float32,
  top: float32,
  bottom: float32,
  statusY: float32,
  cinematic: boolean,
  key: s32
): void {
  const frame = Game.frame;
  const hintAge = frame.now - Game.hint_toast_at;
  if (hintAge >= 0.0 && hintAge < 2.6) {
    HintToast(frame.session, width, top, Game.HintToastText());
  }
  BookToast(
    frame.session,
    { x: 0.0, y: statusY, width: width, height: bottom - statusY },
    Game.collectible_toast,
    frame.now - Game.collectible_toast_at
  );
  if (!cinematic) {
    Game.RewardCard();
  }
  if (Game.hint_open) {
    Game.HintPanel(width, top, bottom, key);
  }
  if (Game.help_open) {
    SettingsPanel(width, top, bottom, key);
  }
}

export function LevelSelector(width: float32, top: float32, bottom: float32): void {
  const session = Game.frame.session;
  const landscape = BoardLandscape(width, bottom - top);
  Game.ResetLevelPreviews(landscape);
  let digits = nativeInit<Game.ViewDigits>({});
  const action = Campaign.SelectorHeader(
    session,
    width,
    top,
    Local("shovey_back"),
    Local("shovey_levels"),
    Local("shovey_continue"),
    FormatInteger(s64(Wallet.ShopCoins()), nativeSlice(digits.bytes)),
    Local("shovey_shop_coins"),
    DewText(),
    Local("shovey_shop_dew")
  );
  if (action === s32(1)) {
    if (!Game.ShoveyBack()) {
      LeaveForGameSelection();
    }
    return;
  }
  if (action === s32(2)) {
    Game.ContinueGame();
  }
  const listTop = top + 64.0;
  const listed = ShoveyLevelCount();
  let columns = s32((width - 24.0) / 112.0);
  if (columns < s32(2)) {
    columns = s32(2);
  }
  const rows = (listed + columns - s32(1)) / columns;
  const cell = (width - 32.0 - float32(columns - s32(1)) * 8.0) / float32(columns);
  const previewHeight =
    (cell - 12.0) * (landscape ? float32(3.0 / 5.0) : float32(5.0 / 3.0));
  const rowHeight = s32(previewHeight + 52.0 + 8.0);
  if (Game.levels_focus_pending) {
    const latest = LevelSelectFocus(
      Game.levels_played_level,
      ShoveyHighestUnlocked(nativeRef(Game.progress)),
      listed
    );
    nativeSet(nativeRef(Game.levels_scroll), ((latest - s32(1)) / columns) * rowHeight);
    nativeSet(nativeRef(Game.levels_focus_pending), false);
  }
  ScrollViewport(
    session,
    {
      key: u64(20105),
      bounds: {
        x: 16.0,
        y: listTop,
        width: width - 32.0,
        height: bottom - listTop - 16.0
      },
      content_height: rows * rowHeight,
      scroll_offset: Game.levels_scroll
    },
    nativeRef(Game.levels_scroll),
    (scroll: ScrollResult): void => {
      Game.SpriteNames();
      for (let number = s32(1); number <= listed; number += s32(1)) {
        const at = number - s32(1);
        const bounds: Rectangle = {
          x: scroll.content.x + float32(at % columns) * (cell + 8.0),
          y: scroll.content.y + float32(at / columns) * float32(rowHeight),
          width: cell,
          height: previewHeight + 52.0
        };
        if (
          bounds.y + bounds.height < scroll.viewport.y ||
          bounds.y > scroll.viewport.y + scroll.viewport.height
        ) {
          continue;
        }
        const unlocked = ShoveyLevelUnlocked(nativeRef(Game.progress), number);
        const completed = nativeAt(Game.progress.completed, at);
        let digits = nativeInit<Game.ViewDigits>({});
        const label = FormatInteger(s64(number), nativeSlice(digits.bytes));
        const status = Local(
          !unlocked
            ? "shovey_locked"
            : completed
              ? "shovey_completed"
              : "shovey_available"
        );
        if (Campaign.LevelCard(session, bounds, number, label, unlocked, completed)) {
          Game.ChangeLevel(number, true);
        }
        if (unlocked) {
          Game.LevelPicture(
            number,
            {
              x: bounds.x + 6.0,
              y: bounds.y + 6.0,
              width: bounds.width - 12.0,
              height: previewHeight
            },
            u64(s32(35000) + number),
            u64(s32(52000) + number),
            landscape
          );
        }
        const replay =
          unlocked &&
          LevelReplayDot(
            number,
            ShoveyLevelBoard(number),
            completed,
            TextUntilNul(nativeSlice(Game.shared_progress.owner))
          );
        Campaign.LevelFooter(
          session,
          bounds,
          previewHeight,
          number,
          label,
          status,
          unlocked,
          completed,
          replay
        );
      }
    }
  );
  LevelReplayPump(s32(24));
  Game.RewardCard();
}

export function EndingScreen(
  width: float32,
  top: float32,
  bottom: float32,
  key: s32
): void {
  const session = Game.frame.session;
  const area: Rectangle = { x: 0.0, y: top, width: width, height: bottom - top };
  const landscape = BoardLandscape(width, bottom - top);
  Game.PrepareEndingBoards(landscape);
  const columns = landscape ? s32(4) : s32(3);
  const gap: float32 = 12.0;
  const cardWidth = (width - gap * float32(columns + s32(1))) / float32(columns);
  const cardHeight = cardWidth * (landscape ? float32(3.0 / 5.0) : float32(5.0 / 3.0));
  const rowHeight = cardHeight + gap;
  const count = ShoveyLevelCount();
  const rows = (count + columns - s32(1)) / columns;
  const elapsed = Game.frame.now - Game.ending_at;
  const rolled = float32(elapsed / Game.ENDING_ROW_SECONDS) * rowHeight;
  const first = s32(rolled / rowHeight);
  const shown = s32(area.height / rowHeight) + s32(2);
  let clipOffset = s32(0);
  ScrollViewport(
    session,
    { key: u64(20110), bounds: area, content_height: s32(area.height) },
    nativeRef(clipOffset),
    (clip: ScrollResult): void => {
      for (let slot = s32(0); slot < shown; slot += s32(1)) {
        const row = first + slot;
        const y = clip.content.y + gap + float32(row) * rowHeight - rolled;
        for (let column = s32(0); column < columns; column += s32(1)) {
          const number = (row % rows) * columns + column + s32(1);
          if (number > count) {
            continue;
          }
          const part = slot * columns + column;
          Game.LevelPicture(
            number,
            {
              x: clip.content.x + gap + float32(column) * (cardWidth + gap),
              y: y,
              width: cardWidth,
              height: cardHeight
            },
            u64(s32(60000) + part),
            u64(s32(61000) + part * s32(8)),
            landscape
          );
        }
      }
    }
  );
  let veil = ColorFromPacked(u32(SHOVEY_SLATE));
  const rise = float32(elapsed / Game.ENDING_FADE_SECONDS);
  veil.a = u8(rise >= 1.0 ? 170.0 : 255.0 - 85.0 * rise);
  if (
    Campaign.EndingOverlay(
      session,
      area,
      veil,
      Local("shovey_the_end"),
      Local("shovey_finale"),
      Local("shovey_back"),
      Game.frame.now,
      key
    )
  ) {
    Game.OpenLevels();
    LeaveForGameSelection();
  }
  Game.RewardCard();
}

function GuideCards(session: Session, area: Rectangle): void {
  const topics = Game.guide_all
    ? u64(8589934591n)
    : GuideBoardTopics(nativeRef(Game.game));
  const width = area.width - 16.0;
  let heights = nativeInit<Game.GuideHeights>({});
  let total: float32 = 60.0;
  for (let topic = s32(0); topic < GUIDE_TOPICS; topic += s32(1)) {
    if ((topics & GuideBit(topic)) === u64(0)) {
      continue;
    }
    const height =
      float32(
        TextHeight(session, {
          text: Local(GuideTextKey(topic)),
          bounds: { x: 0.0, y: 0.0, width: width - 24.0, height: 0.0 },
          size: s32(14),
          wrap: Wrap.TextWrapAuto
        })
      ) + 70.0;
    nativeSet(heights.rows, topic, height);
    total += height + 10.0;
  }
  ScrollViewport(
    session,
    {
      key: u64(20005),
      bounds: { x: area.x, y: area.y, width: area.width, height: area.height - 66.0 },
      content_height: s32(total),
      scroll_offset: Game.help_scroll
    },
    nativeRef(Game.help_scroll),
    (scroll: ScrollResult): void => {
      const tab = Settings.GuideTabs(
        session,
        scroll.content,
        width,
        Local("shovey_guide_level"),
        Local("shovey_guide_all"),
        Game.guide_all
      );
      if (tab >= s32(0)) {
        nativeSet(nativeRef(Game.guide_all), tab === s32(1));
        nativeSet(nativeRef(Game.help_scroll), s32(0));
      }
      let y = scroll.content.y + 60.0;
      for (let topic = s32(0); topic < GUIDE_TOPICS; topic += s32(1)) {
        if ((topics & GuideBit(topic)) === u64(0)) {
          continue;
        }
        const height = nativeAt(heights.rows, topic);
        Settings.GuideCard(
          session,
          u64(s32(46000) + topic * s32(64)),
          { x: scroll.content.x, y: y, width: width, height: height },
          Game.GuidePictureKind(topic, false),
          Game.GuidePictureKind(topic, true),
          Local(GuideTextKey(topic)),
          Game.Tile
        );
        y += height + 10.0;
      }
    }
  );
}

function SettingsOptions(session: Session, area: Rectangle): void {
  const updates = Game.ShoveyAsksUpdates() && AppSupports("arcade.updates");
  const friend =
    !ShoveySecret(Game.game.level) && Game.game.level < ShoveyFinaleLevel();
  const height = s32(220) + (updates ? s32(90) : s32(0)) + (friend ? s32(52) : s32(0));
  ScrollViewport(
    session,
    {
      key: u64(20005),
      bounds: { x: area.x, y: area.y, width: area.width, height: area.height - 66.0 },
      content_height: height,
      scroll_offset: Game.help_scroll
    },
    nativeRef(Game.help_scroll),
    (scroll: ScrollResult): void => {
      const muted = SoundMuted();
      const labels: Settings.SettingsLabels = {
        sound: Local("shovey_sound"),
        soundAction: Local(muted ? "shovey_unmute" : "shovey_mute"),
        controls: Local("shovey_controls_setting"),
        swipe: Local("shovey_controls_swipe"),
        pad: Local("shovey_controls_pad"),
        updates: Local("shovey_updates_setting"),
        updatesNo: Local("shovey_updates_no"),
        updatesYes: Local("shovey_updates_yes"),
        replay: Local("shovey_friend_replay"),
        guide: Local("shovey_guide")
      };
      const action = Settings.SettingsOptions(
        session,
        scroll.content,
        labels,
        GameControlArt(muted ? ICON_SOUND_OFF : ICON_SOUND_ON, false),
        ControlsPad(),
        updates,
        updates && Game.LevelUpdates() === s32(1),
        friend
      );
      if (action === s32(20702)) {
        SoundSetMuted(!muted);
      }
      if (action === s32(20031) || action === s32(20032)) {
        ControlsSetPad(action === s32(20032));
      }
      if (action === s32(20034) || action === s32(20035)) {
        Game.LevelUpdatesSet(action === s32(20035));
      }
      if (action === s32(20606)) {
        GuideReplay(nativeRef(Game.friend_guide), nativeRef(Game.game));
        nativeSet(nativeRef(Game.help_open), false);
      }
      if (action === s32(20703)) {
        nativeSet(nativeRef(Game.settings_guide), true);
        nativeSet(nativeRef(Game.guide_all), false);
        nativeSet(nativeRef(Game.help_scroll), s32(0));
      }
    }
  );
  if (Settings.SettingsFooter(session, area, Local("shovey_continue"), true)) {
    nativeSet(nativeRef(Game.help_open), false);
  }
}

export function SettingsPanel(
  width: float32,
  top: float32,
  bottom: float32,
  key: s32
): void {
  if (key === s32(256) || key === s32(4)) {
    nativeSet(nativeRef(Game.help_open), false);
    return;
  }
  const session = Game.frame.session;
  const panelWidth = width - 24.0 < 440.0 ? width - 24.0 : 440.0;
  const panelHeight = bottom - top - 24.0 < 490.0 ? bottom - top - 24.0 : 490.0;
  const modal = ResolvedModal({
    session: session,
    props: {
      key: u64(20700),
      id: s32(20700),
      title: Local(Game.settings_guide ? "shovey_guide" : "shovey_settings"),
      strong_title: true,
      bounds: {
        x: (width - panelWidth) / 2.0,
        y: top + (bottom - top - panelHeight) / 2.0,
        width: panelWidth,
        height: panelHeight
      },
      has_right_action: true,
      right_label: Local("shovey_close")
    },
    children: (view: ModalFrameResult): void => {
      if (view.dismissed || view.right_clicked) {
        nativeSet(nativeRef(Game.help_open), false);
      }
      const area = view.layout.content;
      if (Game.settings_guide) {
        GuideCards(session, area);
        if (Settings.SettingsFooter(session, area, Local("shovey_settings"), false)) {
          nativeSet(nativeRef(Game.settings_guide), false);
          nativeSet(nativeRef(Game.help_scroll), s32(0));
        }
      } else {
        SettingsOptions(session, area);
      }
    }
  });
  if (!modal.opened && (modal.dismissed || modal.right_clicked)) {
    nativeSet(nativeRef(Game.help_open), false);
  }
}

export function RewardDialog(
  session: Session,
  title: string,
  message: string,
  claim: string,
  canRetry: boolean,
  signIn: boolean
): void {
  const primary: ActionModalAction = {
    label: claim,
    tone: ButtonTone.ButtonToneAccent,
    emphasis: ButtonEmphasis.ButtonEmphasisFilled
  };
  const close: ActionModalAction = {
    label: Local("shovey_close"),
    tone: ButtonTone.ButtonToneNeutral,
    emphasis: ButtonEmphasis.ButtonEmphasisSoft
  };
  const options: [ActionModalAction, ActionModalAction] = [
    canRetry ? primary : close,
    close
  ];
  const result = ActionModal({
    session: session,
    props: {
      key: u64(20120),
      id: s32(20120),
      title: title,
      message: message,
      max_width: s32(440),
      show_close: true,
      close_label: close.label
    },
    actions: nativeSlice(options, s32(0), canRetry ? s32(2) : s32(1))
  });
  if (canRetry && result.action === s32(1)) {
    if (signIn) {
      AppService("entity.profile", "open");
    } else {
      Game.RetryCurrentReward();
    }
  } else if (result.action !== s32(0)) {
    nativeSet(nativeRef(Rewards.reward_card), s32(-1));
  }
}

export function HintDialog(session: Session, message: string, empty: boolean): void {
  const shop: ActionModalAction = {
    key: u64(20904),
    label: Local("shovey_shop_shop"),
    tone: ButtonTone.ButtonToneAccent,
    emphasis: ButtonEmphasis.ButtonEmphasisFilled
  };
  const close: ActionModalAction = {
    key: u64(20905),
    label: Local("shovey_close"),
    tone: ButtonTone.ButtonToneNeutral,
    emphasis: ButtonEmphasis.ButtonEmphasisSoft
  };
  const options: [ActionModalAction, ActionModalAction] = [empty ? shop : close, close];
  const result = ActionModal({
    session: session,
    props: {
      key: u64(20900),
      id: s32(20900),
      title: Local("shovey_hint"),
      message: message,
      max_width: s32(360),
      show_close: true,
      close_label: close.label
    },
    actions: nativeSlice(options, s32(0), empty ? s32(2) : s32(1))
  });
  if (empty && result.action === s32(1)) {
    nativeSet(nativeRef(Game.hint_open), false);
    OpenHints();
  } else if (result.action !== s32(0)) {
    nativeSet(nativeRef(Game.hint_open), false);
  }
}

export function ClassicPlayToolbar(
  width: float32,
  top: float32,
  mini: boolean
): boolean {
  const ids: [s32, s32, s32, s32, s32, s32] = [
    s32(20022),
    s32(20005),
    s32(20820),
    s32(20016),
    s32(20017),
    s32(20907)
  ];
  Wallet.ShopOwner();
  const available = Wallet.ShopHintFree(Game.game.level) + Wallet.ShopHintBank();
  let digits = nativeInit<Game.ViewDigits>({});
  const count =
    available > s32(99)
      ? "99+"
      : FormatInteger(s64(available), nativeSlice(digits.bytes));
  const labels: [string, string, string, string, string, string] = [
    Local("shovey_back"),
    Local("shovey_levels"),
    Local("shovey_book"),
    Local("shovey_restart"),
    Game.HintToolbarLabel(available),
    Local("shovey_settings")
  ];
  const action = CampaignToolbar(
    Game.frame.session,
    width,
    top,
    nativeSlice(ids),
    nativeSlice(labels),
    mini,
    false,
    count,
    true
  );
  if (action === s32(1)) {
    Game.ShoveyBackFromPlay();
    return true;
  }
  if (action === s32(3)) {
    BookOpen();
  }
  if (action === s32(4)) {
    Game.ChangeLevel(Game.game.level, false);
  }
  if (action === s32(5) && ControlsChosen()) {
    Game.HintOpen();
  }
  if (action === s32(6) && !Game.hint_open) {
    nativeSet(nativeRef(Game.help_open), true);
    nativeSet(nativeRef(Game.settings_guide), false);
    nativeSet(nativeRef(Game.guide_all), false);
    nativeSet(nativeRef(Game.help_scroll), s32(0));
  }
  return false;
}

export function ClassicLevelResult(
  width: float32,
  top: float32,
  bottom: float32,
  key: s32,
  title: string,
  stars: s32,
  score: s32
): void {
  const level = Game.game.level;
  const action = CampaignResult(
    Game.frame.session,
    width,
    top,
    bottom,
    title,
    stars,
    score,
    Game.game.moves,
    Local("shovey_levels"),
    Local("shovey_result_score"),
    Local("shovey_result_moves"),
    Local("shovey_next"),
    Local("shovey_save_failed"),
    Game.save_failed,
    Game.coin_pending.active,
    false,
    Local("shovey_result_tap"),
    Game.frame.now,
    key,
    Game.coin_reward_level === level ? Local("shovey_completion_coins") : "",
    "assets/shovey/shop/coins.png"
  );
  if (action === s32(1)) {
    Game.OpenLevels();
  }
  if (action === s32(2)) {
    nativeSet(nativeRef(Game.result_dismissed), level);
    if (level < ShoveyLevelCount()) {
      Game.ContinueGame();
    }
  }
}

function FriendCovers(
  x: float32,
  y: float32,
  width: float32,
  height: float32,
  cell: Rectangle
): boolean {
  const covered = RectangleIntersection(
    { x: x - 8.0, y: y - 4.0, width: width + 12.0, height: height + 14.0 },
    cell
  );
  return covered.width > 0.0 && covered.height > 0.0;
}

export function FriendCard(
  width: float32,
  top: float32,
  bottom: float32,
  key: s32,
  grid: TileMapResult,
  landscape: boolean,
  hasStatus: boolean
): void {
  const topic = GuideNext(nativeRef(Game.friend_guide));
  if (topic < s32(0)) {
    return;
  }
  const session = Game.frame.session;
  const now = Game.frame.now;
  const text = Local(GuideTextKey(topic));
  const cardWidth: float32 = width > 504.0 ? 480.0 : width - 24.0;
  const textHeight = float32(
    TextHeight(session, {
      text: text,
      bounds: { x: 0.0, y: 0.0, width: cardWidth - 122.0, height: 0.0 },
      size: s32(15),
      wrap: Wrap.TextWrapAuto
    })
  );
  const height: float32 = textHeight + 78.0 < 124.0 ? 124.0 : textHeight + 78.0;
  const x = width - cardWidth - 12.0;
  const clear: float32 = hasStatus ? top + 52.0 + 40.0 : top + 56.0;
  let y = bottom - height - 12.0;
  if (y < clear) {
    y = clear;
  }
  const focus = GuideFocus(nativeRef(Game.game), topic);
  if (focus >= s32(0)) {
    const cell = TileMapCell(grid, BoardDisplayIndex(focus, landscape));
    if (
      FriendCovers(x, y, cardWidth, height, cell) &&
      !FriendCovers(x, clear, cardWidth, height, cell)
    ) {
      y = clear;
    }
    PipGlow(session, u64(20610), cell, now);
  }
  const bob = float32(Sin(now * 2.0)) * 2.5;
  if (
    Campaign.TutorialCard(
      session,
      { x: x, y: y, width: cardWidth, height: height },
      textHeight,
      text,
      Local("shovey_friend_name"),
      Local("shovey_friend_continue"),
      bob,
      now,
      key
    )
  ) {
    Game.FriendAcknowledge();
  }
}
