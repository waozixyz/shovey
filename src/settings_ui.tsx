import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ColorFromPacked } from "kryon/drawing_props";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Text } from "kryon/tsx/text";
import { HeaderControl } from "game_controls_ui";
import { ShoveyAction } from "shovey_theme_ui";

export interface SettingsLabels {
  sound: string;
  soundAction: string;
  controls: string;
  swipe: string;
  pad: string;
  updates: string;
  updatesNo: string;
  updatesYes: string;
  replay: string;
  guide: string;
}

function Caption(
  session: Session,
  key: u64,
  bounds: Rectangle,
  text: string,
  size: s32,
  align: TextAlign
): void {
  <Text
    session={session}
    props={{
      key: key,
      bounds: bounds,
      text: text,
      size: size,
      wrap: Wrap.TextWrapAuto,
      align: align,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

function SelectChoice(
  session: Session,
  id: s32,
  bounds: Rectangle,
  label: string,
  selected: boolean
): boolean {
  return Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      selected: selected,
      tone: selected ? ButtonTone.ButtonToneAccent : ButtonTone.ButtonToneNeutral,
      emphasis: selected
        ? ButtonEmphasis.ButtonEmphasisFilled
        : ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}

function Choices(
  session: Session,
  id: s32,
  x: float32,
  y: float32,
  width: float32,
  first: string,
  second: string,
  selected: boolean
): s32 {
  const half = (width - 8.0) / 2.0;
  const left = SelectChoice(
    session,
    id,
    { x: x, y: y, width: half, height: 44.0 },
    first,
    !selected
  );
  const right = SelectChoice(
    session,
    id + s32(1),
    { x: x + half + 8.0, y: y, width: half, height: 44.0 },
    second,
    selected
  );
  return right ? s32(1) : left ? s32(0) : s32(-1);
}

export function SettingsOptions(
  session: Session,
  content: Rectangle,
  labels: SettingsLabels,
  soundArt: string,
  usePad: boolean,
  showUpdates: boolean,
  autoUpdates: boolean,
  showReplay: boolean
): s32 {
  const x = content.x;
  let y = content.y;
  const width = content.width - 16.0;
  Caption(
    session,
    u64(20701),
    { x: x, y: y, width: width * 0.5, height: 44.0 },
    labels.sound,
    s32(18),
    TextAlign.TextAlignStart
  );
  let action = s32(0);
  if (
    HeaderControl(
      session,
      s32(20702),
      { x: x + width - 48.0, y: y, width: 44.0, height: 44.0 },
      labels.soundAction,
      soundArt,
      ""
    )
  ) {
    action = s32(20702);
  }
  y += 60.0;
  Caption(
    session,
    u64(20030),
    { x: x, y: y, width: width, height: 28.0 },
    labels.controls,
    s32(16),
    TextAlign.TextAlignStart
  );
  const controls = Choices(
    session,
    s32(20031),
    x,
    y + 34.0,
    width,
    labels.swipe,
    labels.pad,
    usePad
  );
  if (controls >= s32(0)) {
    action = s32(20031) + controls;
  }
  y += 90.0;
  if (showUpdates) {
    Caption(
      session,
      u64(20033),
      { x: x, y: y, width: width, height: 28.0 },
      labels.updates,
      s32(16),
      TextAlign.TextAlignStart
    );
    const updates = Choices(
      session,
      s32(20034),
      x,
      y + 34.0,
      width,
      labels.updatesNo,
      labels.updatesYes,
      autoUpdates
    );
    if (updates >= s32(0)) {
      action = s32(20034) + updates;
    }
    y += 90.0;
  }
  if (showReplay) {
    if (
      ShoveyAction(
        session,
        s32(20606),
        { x: x, y: y, width: width, height: 44.0 },
        labels.replay,
        false,
        false,
        ""
      )
    ) {
      action = s32(20606);
    }
    y += 52.0;
  }
  if (
    ShoveyAction(
      session,
      s32(20703),
      { x: x, y: y, width: width, height: 44.0 },
      labels.guide,
      false,
      false,
      ""
    )
  ) {
    action = s32(20703);
  }
  return action;
}

export function GuideTabs(
  session: Session,
  content: Rectangle,
  width: float32,
  level: string,
  all: string,
  allSelected: boolean
): s32 {
  return Choices(
    session,
    s32(20705),
    content.x,
    content.y,
    width,
    level,
    all,
    allSelected
  );
}

export function GuideCard(
  session: Session,
  key: u64,
  area: Rectangle,
  first: s32,
  second: s32,
  copy: string,
  tile: (key: u64, kind: s32, area: Rectangle) => void
): void {
  const x = area.x;
  const y = area.y;
  <Box
    session={session}
    props={{
      key: key,
      bounds: area,
      radius: 12.0,
      fill: ColorFromPacked(u32(0xfffae7ff)),
      border: ColorFromPacked(u32(0xcfc7a4ff))
    }}
  />;
  tile(key + u64(1), first, { x: x + 12.0, y: y + 8.0, width: 40.0, height: 40.0 });
  Caption(
    session,
    key + u64(17),
    { x: x + 56.0, y: y + 10.0, width: 28.0, height: 36.0 },
    "→",
    s32(20),
    TextAlign.TextAlignCenter
  );
  tile(key + u64(18), second, { x: x + 88.0, y: y + 8.0, width: 40.0, height: 40.0 });
  Caption(
    session,
    key + u64(35),
    { x: x + 12.0, y: y + 54.0, width: area.width - 24.0, height: area.height - 62.0 },
    copy,
    s32(14),
    TextAlign.TextAlignStart
  );
}

export function SettingsFooter(
  session: Session,
  area: Rectangle,
  caption: string,
  primary: boolean
): boolean {
  return ShoveyAction(
    session,
    s32(20704),
    { x: area.x, y: area.y + area.height - 52.0, width: area.width, height: 48.0 },
    caption,
    primary,
    false,
    ""
  );
}
