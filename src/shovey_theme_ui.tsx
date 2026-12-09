import { Sin } from "std/math";
import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { Color, ColorFromPacked } from "kryon/drawing_props";
import { ButtonEmphasis, ButtonTone, ControlSize } from "kryon/control_props";
import { ImageFit } from "kryon/image";
import { Range } from "kryon/text";
import { TextWidth } from "kryon/text_measure";
import { TextAlign } from "kryon/text_align";
import { WidgetPaletteRestore, WidgetPaletteUse } from "kryon/widget_palette";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Image } from "kryon/tsx/image";
import { SvgIcon } from "kryon/tsx/svg_icon";
import { Text } from "kryon/tsx/text";
import {
  SHOVEY_BACK_ICON,
  SHOVEY_BALANCE_WIDTH,
  SHOVEY_HEADER_HEIGHT,
  SHOVEY_SLATE,
  ShoveyPalette
} from "shovey_theme";

export function ShoveyDress(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32
): void {
  WidgetPaletteUse(session, ShoveyPalette());
  <Box
    session={session}
    props={{
      key: u64(19990),
      bounds: { x: 0.0, y: top, width: width, height: bottom - top },
      fill: ColorFromPacked(u32(SHOVEY_SLATE))
    }}
  />;
}

function ShoveyHeaderBalance(
  session: Session,
  key: u64,
  bounds: Rectangle,
  path: string,
  label: string,
  value: string
): void {
  <Image
    session={session}
    props={{
      key: key,
      bounds: { x: bounds.x, y: bounds.y + 2.0, width: 18.0, height: 18.0 },
      asset_path: path,
      fit: ImageFit.ImageFitContain,
      smooth: true,
      alt_text: label
    }}
  />;
  <Text
    session={session}
    props={{
      key: key + u64(1),
      bounds: {
        x: bounds.x + 22.0,
        y: bounds.y,
        width: bounds.width - 22.0,
        height: bounds.height
      },
      text: value,
      size: s32(14),
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

// Surface, divider, optional balances and Back share the same retained tree.
export function ShoveyHeaderBar(
  session: Session,
  key: u64,
  x: float32,
  y: float32,
  width: float32,
  height: float32 = SHOVEY_HEADER_HEIGHT,
  back_key: s32 = s32(0),
  back_label: string = "",
  coins: string = "",
  coins_label: string = "",
  dew: string = "",
  dew_label: string = "",
  balance_x: float32 = 56.0
): boolean {
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{
      key: key,
      bounds: { x: x, y: y, width: width, height: height },
      fill: ColorFromPacked(palette.base)
    }}
  />;
  <Box
    session={session}
    props={{
      key: key + u64(1),
      bounds: { x: x, y: y + height - 1.0, width: width, height: 1.0 },
      fill: ColorFromPacked(palette.border)
    }}
  />;
  const row = float32(22);
  const gap =
    (height - row * 2.0) / 3.0 < 2.0 ? float32(2) : (height - row * 2.0) / 3.0;
  if (coins !== "") {
    ShoveyHeaderBalance(
      session,
      key + u64(2),
      { x: x + balance_x, y: y + gap, width: SHOVEY_BALANCE_WIDTH, height: row },
      "assets/shovey/shop/coins.png",
      coins_label,
      coins
    );
  }
  if (dew !== "") {
    ShoveyHeaderBalance(
      session,
      key + u64(4),
      {
        x: x + balance_x,
        y: y + gap * 2.0 + row,
        width: SHOVEY_BALANCE_WIDTH,
        height: row
      },
      "assets/shovey/shop/dew.png",
      dew_label,
      dew
    );
  }
  return (
    back_key !== s32(0) &&
    Button({
      session: session,
      props: {
        key: u64(back_key),
        id: back_key,
        bounds: { x: x + 8.0, y: y + (height - 44.0) * 0.5, width: 44.0, height: 44.0 },
        label: back_label,
        icon_shape: SHOVEY_BACK_ICON,
        icon_only: true,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  );
}

export function ShoveyRewardGlow(
  session: Session,
  key: u64,
  bounds: Rectangle,
  now: float64
): void {
  const pulse = float32(0.5 + 0.5 * Sin(now * 1.8));
  const size = bounds.width < bounds.height ? bounds.width : bounds.height;
  for (let ring = s32(0); ring <= s32(3); ring += s32(1)) {
    const grow = size * (0.05 + float32(s32(3) - ring) * 0.045) * (0.85 + 0.15 * pulse);
    <Box
      session={session}
      props={{
        key: key + u64(ring),
        bounds: {
          x: bounds.x - grow,
          y: bounds.y - grow,
          width: bounds.width + grow * 2.0,
          height: bounds.height + grow * 2.0
        },
        fill: { r: u8(255), g: u8(218), b: u8(126), a: u8(13.0 + 12.0 * pulse) },
        radius: size * 0.3 + grow
      }}
    />;
  }
}

// Four cross-shaped lights stay inside the visible gold, above the chest image.
export function ShoveyGoldSparkles(
  session: Session,
  key: u64,
  bounds: Rectangle,
  now: float64
): void {
  const xs: [float32, float32, float32, float32] = [0.3, 0.58, 0.72, 0.46];
  const ys: [float32, float32, float32, float32] = [0.52, 0.43, 0.58, 0.63];
  for (let point = s32(0); point <= s32(3); point += s32(1)) {
    const pulse = float32(0.5 + 0.5 * Sin(now * 2.4 + float64(point) * 1.7));
    const arm = bounds.width * (0.035 + 0.025 * pulse);
    const line = bounds.width * 0.018 < 1.0 ? float32(1) : bounds.width * 0.018;
    const x = bounds.x + bounds.width * xs[point];
    const y = bounds.y + bounds.height * ys[point];
    const color: Color = {
      r: u8(255),
      g: u8(247),
      b: u8(185),
      a: u8(95.0 + 160.0 * pulse)
    };
    <Box
      session={session}
      props={{
        key: key + u64(point * s32(2)),
        bounds: { x: x - arm, y: y - line * 0.5, width: arm * 2.0, height: line },
        fill: color,
        radius: line * 0.5
      }}
    />;
    <Box
      session={session}
      props={{
        key: key + u64(point * s32(2) + s32(1)),
        bounds: { x: x - line * 0.5, y: y - arm, width: line, height: arm * 2.0 },
        fill: color,
        radius: line * 0.5
      }}
    />;
  }
}

export function PipGlow(
  session: Session,
  key: u64,
  cell: Rectangle,
  now: float64
): void {
  const pulse = float32(0.5 + 0.5 * Sin(now * 4.0));
  <Box
    session={session}
    props={{
      key: key,
      bounds: cell,
      radius: 6.0,
      fill: { r: u8(207), g: u8(242), b: u8(139), a: u8(24.0 + 40.0 * pulse) }
    }}
  />;
  for (let ring = s32(0); ring <= s32(4); ring += s32(1)) {
    const grow = float32(ring) * (1.5 + 1.5 * pulse);
    const alpha = (255.0 - float32(ring) * 50.0) * (0.55 + 0.45 * pulse);
    <Box
      session={session}
      props={{
        key: key + u64(ring + s32(1)),
        radius: 6.0 + grow,
        bounds: {
          x: cell.x - grow,
          y: cell.y - grow,
          width: cell.width + grow * 2.0,
          height: cell.height + grow * 2.0
        },
        border: { r: u8(207), g: u8(242), b: u8(139), a: u8(alpha) }
      }}
    />;
  }
}

export function PipContinue(
  session: Session,
  key: s32,
  bounds: Rectangle,
  label: string,
  now: float64
): boolean {
  const pulse = float32(0.5 + 0.5 * Sin(now * 4.0));
  const glow = 3.0 + 4.0 * pulse;
  <Box
    session={session}
    props={{
      key: u64(key + s32(1)),
      radius: 12.0 + glow,
      bounds: {
        x: bounds.x - glow,
        y: bounds.y - glow,
        width: bounds.width + glow * 2.0,
        height: bounds.height + glow * 2.0
      },
      fill: { r: u8(52), g: u8(185), b: u8(48), a: u8(50.0 + 70.0 * pulse) }
    }}
  />;
  return Button({
    session: session,
    props: {
      key: u64(key),
      id: key,
      bounds: bounds,
      label: label,
      fit_content: true,
      tone: ButtonTone.ButtonToneAccent,
      emphasis: ButtonEmphasis.ButtonEmphasisFilled
    }
  });
}

// Native controls retain their focus, pressed, disabled and accessibility behavior.
export function ShoveyAction(
  session: Session,
  id: s32,
  bounds: Rectangle,
  label: string,
  primary: boolean = true,
  disabled: boolean = false,
  icon: string = ""
): boolean {
  const key = u64(id) * u64(65599) + u64(200);
  <Box
    session={session}
    props={{
      key: key,
      bounds: {
        x: bounds.x - 2.0,
        y: bounds.y + 2.0,
        width: bounds.width + 4.0,
        height: bounds.height + 4.0
      },
      fill: ColorFromPacked(primary ? u32(0x244926ff) : u32(0x776646ff)),
      radius: 17.0
    }}
  />;
  <Box
    session={session}
    props={{
      key: key + u64(1),
      bounds: {
        x: bounds.x - 2.0,
        y: bounds.y - 2.0,
        width: bounds.width + 4.0,
        height: bounds.height + 4.0
      },
      fill: ColorFromPacked(u32(0xfffbe6ff)),
      border: ColorFromPacked(u32(0x415e31ff)),
      radius: 17.0
    }}
  />;
  let palette = ShoveyPalette();
  palette.selected = u32(0x589c3eff);
  palette.selected_text = u32(0xfffbefff);
  palette.base = u32(0xffedc5ff);
  palette.text = primary ? u32(0xfffbefff) : ShoveyPalette().text;
  WidgetPaletteUse(session, palette);
  const pressed = Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      icon_only: true,
      fit_content: true,
      disabled: disabled,
      size: ControlSize.ControlSizeLarge,
      tone: primary ? ButtonTone.ButtonToneAccent : ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisFilled
    }
  });
  let text_area: Rectangle = {
    x: bounds.x + 16.0,
    y: bounds.y,
    width: bounds.width - 32.0,
    height: bounds.height
  };
  if (icon !== "") {
    <SvgIcon
      session={session}
      props={{
        bounds: {
          x: bounds.x + 18.0,
          y: bounds.y + (bounds.height - 24.0) / 2.0,
          width: 24.0,
          height: 24.0
        },
        shape: icon,
        color: ColorFromPacked(palette.text)
      }}
    />;
    text_area.x = text_area.x + 24.0;
    text_area.width = text_area.width - 24.0;
  }
  let font = bounds.height >= 60.0 ? s32(26) : s32(20);
  const bold: [Range] = [{ start: s32(0), end: s32(label.count) }];
  while (
    font > s32(12) &&
    float32(
      TextWidth(session, { text: label, size: font, strong: nativeSlice(bold) })
    ) > text_area.width
  ) {
    font -= s32(1);
  }
  <Text
    session={session}
    props={{
      key: key + u64(3),
      bounds: text_area,
      text: label,
      size: font,
      strong: nativeSlice(bold),
      disabled: disabled,
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  WidgetPaletteRestore(session);
  <Box
    session={session}
    props={{
      key: key + u64(2),
      bounds: {
        x: bounds.x + 17.0,
        y: bounds.y + 6.0,
        width: bounds.width - 34.0,
        height: 2.0
      },
      fill: ColorFromPacked(u32(0xffffeb64)),
      radius: 1.0
    }}
  />;
  return pressed;
}

export function ShoveyAccentIcon(
  session: Session,
  id: s32,
  bounds: Rectangle,
  label: string,
  shape: string
): boolean {
  let palette = ShoveyPalette();
  palette.selected = u32(0x589c3eff);
  palette.selected_text = u32(0xfffbefff);
  palette.base = u32(0xffedc5ff);
  WidgetPaletteUse(session, palette);
  const pressed = Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      icon_only: true,
      fit_content: true,
      icon_shape: shape,
      tone: ButtonTone.ButtonToneAccent,
      emphasis: ButtonEmphasis.ButtonEmphasisFilled
    }
  });
  WidgetPaletteRestore(session);
  return pressed;
}
