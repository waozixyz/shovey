import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { Color, ColorFromPacked } from "kryon/drawing_props";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { Circle } from "kryon/tsx/shape";
import { ImageFit } from "kryon/image";
import { TextAlign } from "kryon/text_align";
import { Wrap } from "kryon/text";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Image } from "kryon/tsx/image";
import { Press } from "kryon/tsx/press";
import { Text } from "kryon/tsx/text";
import { SHOVEY_HEADER_HEIGHT, ShoveyPalette } from "shovey_theme";
import { PipContinue, ShoveyHeaderBar } from "shovey_theme_ui";

function Caption(
  session: Session,
  key: u64,
  bounds: Rectangle,
  label: string,
  size: s32,
  center: boolean
): void {
  <Text
    session={session}
    props={{
      key: key,
      bounds: bounds,
      text: label,
      size: size,
      wrap: Wrap.TextWrapAuto,
      align: center ? TextAlign.TextAlignCenter : TextAlign.TextAlignStart,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

export function SelectorHeader(
  session: Session,
  width: float32,
  top: float32,
  back: string,
  title: string,
  resume: string,
  coins: string,
  coinsLabel: string,
  dew: string,
  dewLabel: string
): s32 {
  if (
    ShoveyHeaderBar(
      session,
      u64(20190),
      0.0,
      top,
      width,
      SHOVEY_HEADER_HEIGHT,
      s32(20022),
      back,
      coins,
      coinsLabel,
      dew,
      dewLabel,
      56.0
    )
  ) {
    return s32(1);
  }
  Caption(
    session,
    u64(20103),
    { x: 128.0, y: top + 6.0, width: width - 256.0, height: 44.0 },
    title,
    s32(20),
    true
  );
  return Button({
    session: session,
    props: {
      key: u64(20104),
      id: s32(20104),
      bounds: { x: width - 120.0, y: top + 6.0, width: 108.0, height: 44.0 },
      label: resume,
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  })
    ? s32(2)
    : s32(0);
}

export function LevelCard(
  session: Session,
  bounds: Rectangle,
  number: s32,
  label: string,
  unlocked: boolean,
  completed: boolean
): boolean {
  const id = s32(33000) + number;
  return Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      icon_only: !unlocked,
      disabled: !unlocked,
      selected: completed,
      fit_content: true,
      tone: completed ? ButtonTone.ButtonToneSuccess : ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}

export function LevelFooter(
  session: Session,
  bounds: Rectangle,
  previewHeight: float32,
  number: s32,
  label: string,
  status: string,
  unlocked: boolean,
  completed: boolean,
  replay: boolean
): void {
  Caption(
    session,
    u64(s32(41000) + number),
    {
      x: bounds.x + 10.0,
      y: bounds.y + previewHeight + 12.0,
      width: bounds.width - 48.0,
      height: 28.0
    },
    label,
    s32(18),
    false
  );
  if (!unlocked || completed) {
    const icon = unlocked
      ? "S2rr:M5 12L10 17L19 7"
      : "S2rr:M6 10H18V21H6ZM8 10V6L10 4H14L16 6V10M12 14V17";
    const target: Rectangle = unlocked
      ? {
          x: bounds.x + bounds.width - 32.0,
          y: bounds.y + previewHeight + 12.0,
          width: 28.0,
          height: 28.0
        }
      : {
          x: bounds.x + bounds.width / 2.0 - 22.0,
          y: bounds.y + previewHeight * 0.5 - 18.0,
          width: 44.0,
          height: 44.0
        };
    <Button
      session={session}
      props={{
        key: u64(s32(37000) + number),
        bounds: target,
        label: status,
        icon_only: true,
        icon_shape: icon,
        disabled: true,
        tone: completed ? ButtonTone.ButtonToneSuccess : ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisGhost
      }}
    />;
  }
  if (replay) {
    <Circle
      session={session}
      props={{
        key: u64(s32(43000) + number),
        center: { x: bounds.x + bounds.width - 13.0, y: bounds.y + 13.0 },
        radius: 4.0,
        fill: ColorFromPacked(u32(0xffe296ff))
      }}
    />;
  }
}

export function EndingOverlay(
  session: Session,
  area: Rectangle,
  veil: Color,
  title: string,
  message: string,
  back: string,
  now: float64,
  key: s32
): boolean {
  <Box session={session} props={{ key: u64(20098), bounds: area, fill: veil }} />;
  const middle = area.y + area.height * 0.42;
  Caption(
    session,
    u64(20025),
    { x: 16.0, y: middle - 44.0, width: area.width - 32.0, height: 72.0 },
    title,
    s32(52),
    true
  );
  Caption(
    session,
    u64(20026),
    { x: 24.0, y: middle + 36.0, width: area.width - 48.0, height: 64.0 },
    message,
    s32(18),
    true
  );
  const press = Press({
    session: session,
    props: { key: u64(20111), id: s32(20111), bounds: area, label: back, now: now }
  });
  return press.clicked || key === s32(257) || key === s32(32) || key === s32(256);
}

export function TutorialCard(
  session: Session,
  area: Rectangle,
  textHeight: float32,
  text: string,
  guideName: string,
  resume: string,
  bob: float32,
  now: float64,
  key: s32
): boolean {
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{
      key: u64(20600),
      bounds: {
        x: area.x + 68.0,
        y: area.y,
        width: area.width - 68.0,
        height: area.height
      },
      radius: 18.0,
      fill: ColorFromPacked(palette.base),
      border: ColorFromPacked(palette.selected)
    }}
  />;
  Caption(
    session,
    u64(20602),
    {
      x: area.x + 108.0,
      y: area.y + 16.0,
      width: area.width - 122.0,
      height: textHeight + 4.0
    },
    text,
    s32(15),
    false
  );
  <Image
    session={session}
    props={{
      key: u64(20603),
      bounds: {
        x: area.x - 4.0,
        y: area.y + area.height - 112.0 + bob,
        width: 110.0,
        height: 116.0
      },
      asset_path: "assets/shovey/pip.png",
      alt_text: guideName,
      fit: ImageFit.ImageFitContain,
      smooth: true
    }}
  />;
  return (
    PipContinue(
      session,
      s32(20604),
      {
        x: area.x + area.width - 112.0,
        y: area.y + area.height - 48.0,
        width: 96.0,
        height: 38.0
      },
      resume,
      now
    ) ||
    key === s32(257) ||
    key === s32(256)
  );
}
