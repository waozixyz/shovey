import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ColorFromPacked } from "kryon/drawing_props";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Text } from "kryon/tsx/text";
import { SHOVEY_BACK_ICON, SHOVEY_HEADER_HEIGHT, ShoveyPalette } from "shovey_theme";
import { ShoveyHeaderBar } from "shovey_theme_ui";

export function LevelNavigation(
  session: Session,
  width: float32,
  top: float32,
  back: string,
  title: string,
  publish: string
): s32 {
  ShoveyHeaderBar(
    session,
    u64(290),
    0.0,
    top,
    width,
    SHOVEY_HEADER_HEIGHT,
    s32(0),
    "",
    "",
    "",
    "",
    "",
    56.0
  );
  const y = top + 6.0;
  if (
    Button({
      session: session,
      props: {
        key: u64(200),
        id: s32(200),
        bounds: { x: 12.0, y: y, width: 108.0, height: 44.0 },
        label: back,
        icon_shape: SHOVEY_BACK_ICON,
        fit_content: true,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  ) {
    return s32(200);
  }
  <Text
    session={session}
    props={{
      key: u64(201),
      bounds: { x: 128.0, y: y, width: width - 256.0, height: 44.0 },
      text: title,
      size: s32(20),
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  return Button({
    session: session,
    props: {
      key: u64(202),
      id: s32(202),
      bounds: { x: width - 116.0, y: y, width: 104.0, height: 44.0 },
      label: publish,
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  })
    ? s32(202)
    : s32(0);
}

export function LevelFooter(
  session: Session,
  width: float32,
  y: float32,
  explore: string,
  exportLabel: string
): s32 {
  const half = (width - 40.0) / 2.0;
  if (
    Button({
      session: session,
      props: {
        key: u64(120),
        id: s32(120),
        bounds: { x: 16.0, y: y, width: half, height: 48.0 },
        label: explore,
        fit_content: true,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  ) {
    return s32(120);
  }
  return Button({
    session: session,
    props: {
      key: u64(121),
      id: s32(121),
      bounds: { x: 24.0 + half, y: y, width: half, height: 48.0 },
      label: exportLabel,
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  })
    ? s32(121)
    : s32(0);
}

export function NewLevel(session: Session, bounds: Rectangle, label: string): boolean {
  return Button({
    session: session,
    props: {
      key: u64(205),
      id: s32(205),
      bounds: bounds,
      label: label,
      icon_shape: "S2rr:M12 5V19M5 12H19",
      fit_content: true,
      tone: ButtonTone.ButtonToneAccent,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}

function SectionTitle(
  session: Session,
  key: u64,
  area: Rectangle,
  label: string
): void {
  <Text
    session={session}
    props={{
      key: key,
      bounds: { x: area.x, y: area.y, width: area.width, height: 32.0 },
      text: label,
      size: s32(18),
      wrap: Wrap.TextWrapAuto,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

export function ClassicLevels(session: Session, area: Rectangle, label: string): void {
  SectionTitle(session, u64(204), area, label);
}

export function DraftLevel(
  session: Session,
  bounds: Rectangle,
  index: s32,
  label: string,
  status: string,
  proven: boolean,
  completed: boolean
): boolean {
  const id = s32(240000) + (index + s32(1)) * s32(4);
  return Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      detail: status,
      fit_content: true,
      selected: completed,
      tone: proven ? ButtonTone.ButtonToneSuccess : ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}

export function IslandLevels(
  session: Session,
  area: Rectangle,
  height: float32,
  label: string,
  detail: string,
  unlocked: boolean
): boolean {
  SectionTitle(session, u64(206), area, label);
  return Button({
    session: session,
    props: {
      key: u64(210),
      id: s32(210),
      bounds: { x: area.x, y: area.y + 36.0, width: area.width, height: height },
      label: label,
      detail: detail,
      fit_content: true,
      icon_shape: unlocked
        ? ""
        : "S1.8rr:M6 10H18V21H6ZM8 10V7A4 4 0 0 1 16 7V10M12 14V17",
      tone: unlocked ? ButtonTone.ButtonToneAccent : ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}

export function LevelNotice(session: Session, area: Rectangle, message: string): void {
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{
      key: u64(207),
      bounds: area,
      fill: ColorFromPacked(palette.base),
      border: ColorFromPacked(palette.border),
      radius: 12.0
    }}
  />;
  <Text
    session={session}
    props={{
      key: u64(208),
      bounds: area,
      text: message,
      size: s32(14),
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}
