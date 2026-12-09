import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ColorFromPacked } from "kryon/drawing_props";
import { ButtonEmphasis } from "kryon/control_props";
import { ImageFit } from "kryon/image";
import { TextAlign } from "kryon/text_align";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Image } from "kryon/tsx/image";
import { Press } from "kryon/tsx/press";
import { SvgIcon } from "kryon/tsx/svg_icon";
import { Text } from "kryon/tsx/text";
import { ShoveyPalette } from "shovey_theme";
import { ShoveyAction, ShoveyHeaderBar } from "shovey_theme_ui";
import { Vec } from "std/vec";
import {
  ICON_CLOSE,
  ICON_GAMES,
  ICON_HELP,
  ICON_LEVELS,
  ICON_PREVIOUS,
  ICON_RESTART,
  ICON_SOUND_OFF,
  ICON_SOUND_ON,
  SoundMuted
} from "controls";

const SettingsIcon: string =
  "S1.7rr:M19.97 11.30L21.99 12.52L21.46 15.26L19.13 15.63L18.13 17.14L18.69 19.43L16.38 20.99L14.47 19.61L12.70 19.97L11.48 21.99L8.74 21.46L8.37 19.13L6.86 18.13L4.57 18.69L3.01 16.38L4.39 14.47L4.03 12.70L2.01 11.48L2.54 8.74L4.87 8.37L5.87 6.86L5.31 4.57L7.62 3.01L9.53 4.39L11.30 4.03L12.52 2.01L15.26 2.54L15.63 4.87L17.14 5.87L19.43 5.31L20.99 7.62L19.61 9.53ZM16 12C16 17.33 8 17.33 8 12C8 6.67 16 6.67 16 12Z";

export function GameControlArt(icon: string, island: boolean): string {
  if (icon === ICON_RESTART) {
    return island
      ? "assets/shovey-island/controls/restart.png"
      : "assets/shovey/controls/restart.png";
  }
  if (icon === ICON_HELP) {
    return island
      ? "assets/shovey-island/controls/hint.png"
      : "assets/shovey/controls/hint.png";
  }
  if (icon === ICON_LEVELS) {
    return island
      ? "assets/shovey-island/controls/levels.png"
      : "assets/shovey/controls/levels.png";
  }
  if (icon === ICON_PREVIOUS || icon === ICON_GAMES || icon === ICON_CLOSE) {
    return island
      ? "assets/shovey-island/controls/back.png"
      : "assets/shovey/controls/back.png";
  }
  if (icon === ICON_SOUND_ON) {
    return island
      ? "assets/shovey-island/controls/sound-on.png"
      : "assets/shovey/controls/sound-on.png";
  }
  if (icon === ICON_SOUND_OFF) {
    return island
      ? "assets/shovey-island/controls/sound-off.png"
      : "assets/shovey/controls/sound-off.png";
  }
  return island ? "assets/shovey-island/shop/book.png" : "assets/shovey/shop/book.png";
}

export function CampaignHeaderControl(
  session: Session,
  id: s32,
  bounds: Rectangle,
  label: string,
  icon: string,
  island: boolean
): boolean {
  return HeaderControl(
    session,
    id,
    bounds,
    label,
    GameControlArt(icon, island),
    icon === SettingsIcon ? icon : ""
  );
}

export function CampaignToolbar(
  session: Session,
  width: float32,
  top: float32,
  ids: NativeSlice<s32>,
  labels: NativeSlice<string>,
  mini: boolean,
  island: boolean,
  hintCount: string,
  settings: boolean
): s32 {
  const art: [string, string, string, string, string, string] = [
    "",
    "",
    GameControlArt("", island),
    GameControlArt(ICON_RESTART, island),
    GameControlArt(ICON_HELP, island),
    GameControlArt(SoundMuted() ? ICON_SOUND_OFF : ICON_SOUND_ON, island)
  ];
  return Toolbar(
    session,
    width,
    top,
    ids,
    labels,
    nativeSlice(art),
    mini,
    hintCount,
    settings ? SettingsIcon : ""
  );
}

export function CampaignResult(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32,
  title: string,
  starsCount: s32,
  scoreValue: s32,
  movesCount: s32,
  levelsLabel: string,
  scoreLabel: string,
  movesLabel: string,
  continueLabel: string,
  saveLabel: string,
  savingFailed: boolean,
  continueDisabled: boolean,
  island: boolean,
  tapHint: string,
  now: float64,
  key: s32,
  rewardText: string,
  rewardArt: string
): s32 {
  const stars =
    starsCount === s32(3)
      ? "★ ★ ★"
      : starsCount === s32(2)
        ? "★ ★ ☆"
        : starsCount === s32(1)
          ? "★ ☆ ☆"
          : "☆ ☆ ☆";
  let score = nativeInit<Vec<u8>>({});
  BuilderPrint(nativeRef(score), "%: % / 1000", scoreLabel, scoreValue);
  let moves = nativeInit<Vec<u8>>({});
  BuilderPrint(nativeRef(moves), "%: %", movesLabel, movesCount);
  return Result(
    session,
    width,
    top,
    bottom,
    title,
    stars,
    BuilderFinish(score),
    BuilderFinish(moves),
    levelsLabel,
    GameControlArt(ICON_LEVELS, island),
    continueLabel,
    saveLabel,
    savingFailed,
    continueDisabled,
    tapHint !== "",
    now,
    key,
    rewardText,
    rewardArt
  );
}

export function HeaderControl(
  session: Session,
  id: s32,
  bounds: Rectangle,
  label: string,
  art: string,
  settingsIcon: string
): boolean {
  <Box
    session={session}
    props={{
      key: u64(s32(280000) + id),
      bounds: {
        x: bounds.x,
        y: bounds.y + 3.0,
        width: bounds.width,
        height: bounds.height
      },
      fill: ColorFromPacked(u32(0x786c4aaa)),
      radius: 13.0
    }}
  />;
  <Box
    session={session}
    props={{
      key: u64(s32(80000) + id),
      bounds: bounds,
      fill: ColorFromPacked(u32(0xfff7dbff)),
      border: ColorFromPacked(u32(0xab996cff)),
      radius: 13.0
    }}
  />;
  const pressed = Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      icon_only: true,
      square: true,
      emphasis: ButtonEmphasis.ButtonEmphasisGhost
    }
  });
  if (settingsIcon !== "") {
    <SvgIcon
      session={session}
      props={{
        bounds: { x: bounds.x + 10.0, y: bounds.y + 10.0, width: 24.0, height: 24.0 },
        shape: settingsIcon,
        color: ColorFromPacked(u32(0x334c2dff))
      }}
    />;
  } else {
    <Image
      session={session}
      props={{
        key: u64(s32(180000) + id),
        bounds: {
          x: bounds.x + 6.0,
          y: bounds.y + 6.0,
          width: bounds.width - 12.0,
          height: bounds.height - 12.0
        },
        asset_path: art,
        alt_text: label,
        fit: ImageFit.ImageFitContain,
        smooth: true
      }}
    />;
  }
  return pressed;
}

export function Toolbar(
  session: Session,
  width: float32,
  top: float32,
  ids: NativeSlice<s32>,
  labels: NativeSlice<string>,
  art: NativeSlice<string>,
  mini: boolean,
  hintCount: string,
  settingsIcon: string
): s32 {
  if (
    ShoveyHeaderBar(
      session,
      u64(nativeAt(ids, s32(0)) + s32(2)),
      0.0,
      top,
      width,
      52.0,
      nativeAt(ids, s32(0)),
      nativeAt(labels, s32(0)),
      "",
      "",
      "",
      "",
      56.0
    )
  ) {
    return s32(1);
  }
  for (let slot = s32(2); slot <= s32(5); slot += s32(1)) {
    if (mini && slot !== s32(3)) {
      continue;
    }
    let x = width - float32(s32(6) - slot) * 52.0;
    if (slot === s32(2)) {
      x = 56.0;
    }
    if (mini) {
      x = width - 52.0;
    }
    if (
      HeaderControl(
        session,
        nativeAt(ids, slot),
        { x: x, y: top + 4.0, width: 44.0, height: 44.0 },
        nativeAt(labels, slot),
        nativeAt(art, slot),
        slot === s32(5) ? settingsIcon : ""
      )
    ) {
      return slot + s32(1);
    }
    if (slot === s32(4) && hintCount !== "") {
      const badge: Rectangle = {
        x: x + 21.0,
        y: top + 29.0,
        width: 27.0,
        height: 20.0
      };
      <Box
        session={session}
        props={{
          key: u64(20910),
          bounds: badge,
          radius: 8.0,
          fill: ColorFromPacked(u32(0xffdc74ff)),
          border: ColorFromPacked(u32(0x6e4d1eff))
        }}
      />;
      <Text
        session={session}
        props={{
          key: u64(20911),
          bounds: badge,
          text: hintCount,
          size: s32(13),
          align: TextAlign.TextAlignCenter,
          vertical_align: TextAlign.TextAlignCenter
        }}
      />;
    }
  }
  return s32(0);
}

export function Result(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32,
  title: string,
  stars: string,
  score: string,
  moves: string,
  levelsLabel: string,
  levelsArt: string,
  continueLabel: string,
  saveLabel: string,
  savingFailed: boolean,
  continueDisabled: boolean,
  tapPanel: boolean,
  now: float64,
  key: s32,
  rewardText: string = "",
  rewardArt: string = ""
): s32 {
  const middle = (top + bottom) / 2.0;
  const area: Rectangle = { x: 0.0, y: top, width: width, height: bottom - top };
  <Box
    session={session}
    props={{
      key: u64(20900),
      bounds: area,
      fill: ColorFromPacked(ShoveyPalette().background)
    }}
  />;
  let tapped = false;
  if (tapPanel) {
    // Register the panel before the Levels button, which has its own hit target.
    const press = Press({
      session: session,
      props: {
        key: u64(20905),
        id: s32(20905),
        bounds: area,
        label: continueLabel,
        now: now,
        disabled: continueDisabled
      }
    });
    tapped =
      !continueDisabled && (press.clicked || key === s32(257) || key === s32(32));
  }
  if (
    HeaderControl(
      session,
      s32(20907),
      { x: 16.0, y: top + 16.0, width: 48.0, height: 48.0 },
      levelsLabel,
      levelsArt,
      ""
    )
  ) {
    return s32(1);
  }
  <Text
    session={session}
    props={{
      key: u64(20901),
      text: title,
      size: s32(28),
      bounds: { x: 16.0, y: middle - 140.0, width: width - 32.0, height: 64.0 },
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  <Text
    session={session}
    props={{
      key: u64(20902),
      text: stars,
      size: s32(40),
      bounds: { x: 16.0, y: middle - 64.0, width: width - 32.0, height: 56.0 },
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  <Text
    session={session}
    props={{
      key: u64(20903),
      text: score,
      size: s32(22),
      bounds: { x: 16.0, y: middle, width: width - 32.0, height: 32.0 },
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  <Text
    session={session}
    props={{
      key: u64(20904),
      text: moves,
      size: s32(18),
      bounds: { x: 16.0, y: middle + 34.0, width: width - 32.0, height: 28.0 },
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  if (rewardText !== "") {
    // The first-clear reward, next to its amount, above the buttons.
    <Image
      session={session}
      props={{
        key: u64(20912),
        bounds: { x: width / 2.0 - 30.0, y: middle + 64.0, width: 24.0, height: 30.0 },
        asset_path: rewardArt,
        alt_text: rewardText,
        fit: ImageFit.ImageFitContain
      }}
    />;
    <Text
      session={session}
      props={{
        key: u64(20913),
        text: rewardText,
        size: s32(18),
        bounds: { x: width / 2.0 - 2.0, y: middle + 64.0, width: 44.0, height: 30.0 },
        align: TextAlign.TextAlignStart,
        vertical_align: TextAlign.TextAlignCenter
      }}
    />;
  }
  const next: Rectangle = {
    x: width / 2.0 - 100.0,
    y: middle + 100.0,
    width: 200.0,
    height: tapPanel ? float32(52) : float32(48)
  };
  const pressed = tapPanel
    ? ShoveyAction(session, s32(20909), next, continueLabel, true, continueDisabled, "")
    : Button({
        session: session,
        props: {
          key: u64(20905),
          id: s32(20905),
          bounds: next,
          label: continueLabel,
          disabled: continueDisabled
        }
      });
  if (tapped || pressed) {
    return s32(2);
  }
  if (savingFailed) {
    <Text
      session={session}
      props={{
        key: u64(20906),
        text: saveLabel,
        size: s32(14),
        bounds: { x: 16.0, y: bottom - 48.0, width: width - 32.0, height: 40.0 },
        align: TextAlign.TextAlignCenter,
        vertical_align: TextAlign.TextAlignCenter
      }}
    />;
  }
  return s32(0);
}
