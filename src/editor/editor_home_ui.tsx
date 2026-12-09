import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ColorFromPacked } from "kryon/drawing_props";
import { ButtonEmphasis, ButtonTone, ControlSize } from "kryon/control_props";
import { ImageFit } from "kryon/image";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { CarouselActionRibbon } from "kryon/carousel";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Image } from "kryon/tsx/image";
import { Text } from "kryon/tsx/text";
import { SHOVEY_BACK_ICON, ShoveyPalette } from "shovey_theme";
import { ShoveyHeaderBar } from "shovey_theme_ui";

export interface Edition {
  name: string;
  wide: string;
  tall: string;
  logo: string;
  locked: string;
  offer: string;
}

function EditionCard(
  session: Session,
  id: s32,
  bounds: Rectangle,
  edition: Edition
): boolean {
  const cardPressed = Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: edition.name,
      detail: edition.locked,
      invisible: true
    }
  });
  <Image
    session={session}
    props={{
      key: u64(id + s32(1)),
      bounds: bounds,
      asset_path: bounds.height > bounds.width ? edition.tall : edition.wide,
      alt_text: edition.name,
      fit: ImageFit.ImageFitCover,
      radius: 18.0,
      smooth: true
    }}
  />;
  <Box
    session={session}
    props={{
      key: u64(id + s32(4)),
      bounds: bounds,
      fill: ColorFromPacked(u32(0)),
      border: ColorFromPacked(ShoveyPalette().border),
      radius: 18.0
    }}
  />;
  let logoWidth = bounds.width * 0.56;
  if (logoWidth > 320.0) {
    logoWidth = 320.0;
  }
  let logoHeight = bounds.height * 0.36;
  if (logoHeight > logoWidth * 0.64) {
    logoHeight = logoWidth * 0.64;
  }
  <Image
    session={session}
    props={{
      key: u64(id + s32(2)),
      asset_path: edition.logo,
      alt_text: edition.name,
      bounds: {
        x: bounds.x + (bounds.width - logoWidth) / 2.0,
        y: bounds.y + bounds.height * 0.06,
        width: logoWidth,
        height: logoHeight
      },
      fit: ImageFit.ImageFitContain,
      smooth: true
    }}
  />;
  if (edition.locked === "") {
    return cardPressed;
  }
  let pill = bounds.width - 48.0;
  if (pill > 260.0) {
    pill = 260.0;
  }
  const tag: Rectangle = {
    x: bounds.x + (bounds.width - pill) / 2.0,
    y: bounds.y + bounds.height - 72.0,
    width: pill,
    height: 52.0
  };
  const unlockPressed = Button({
    session: session,
    props: {
      key: u64(id + s32(3)),
      id: id + s32(3),
      bounds: tag,
      label: edition.locked,
      pill: true,
      size: ControlSize.ControlSizeLarge,
      tone: ButtonTone.ButtonToneSuccess,
      emphasis: ButtonEmphasis.ButtonEmphasisFilled
    }
  });
  CarouselActionRibbon(session, u64(id + s32(7)), tag, edition.offer, 1.0);
  return cardPressed || unlockPressed;
}

// Return the selected control so the native editor can update drafts or ask the host to unlock Island.
export function EditorHomeLayout(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32,
  back: string,
  title: string,
  levels: string,
  classic: Edition,
  island: Edition,
  showIsland: boolean,
  notice: string
): s32 {
  ShoveyHeaderBar(
    session,
    u64(190),
    0.0,
    top,
    width,
    56.0,
    s32(0),
    "",
    "",
    "",
    "",
    "",
    56.0
  );
  if (
    Button({
      session: session,
      props: {
        key: u64(100),
        id: s32(100),
        bounds: { x: 12.0, y: top + 6.0, width: 108.0, height: 44.0 },
        label: back,
        icon_shape: SHOVEY_BACK_ICON,
        fit_content: true,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  ) {
    return s32(100);
  }
  <Text
    session={session}
    props={{
      key: u64(101),
      text: title,
      size: s32(20),
      bounds: { x: 128.0, y: top + 6.0, width: width - 256.0, height: 44.0 },
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  const foot = bottom - 60.0;
  const area: Rectangle = {
    x: 16.0,
    y: top + 64.0,
    width: width - 32.0,
    height: foot - top - 76.0
  };
  const wide = area.width >= area.height;
  const gap = float32(16);
  const count = showIsland ? float32(2) : float32(1);
  const gaps = showIsland ? gap : float32(0);
  let cardWidth = wide ? (area.width - gaps) / count : area.width;
  let cardHeight = wide ? area.height : (area.height - gaps) / count;
  if (cardWidth > 640.0) {
    cardWidth = 640.0;
  }
  if (cardHeight > cardWidth * 1.5) {
    cardHeight = cardWidth * 1.5;
  }
  if (cardWidth > cardHeight * 1.6) {
    cardWidth = cardHeight * 1.6;
  }
  const usedWidth = wide ? cardWidth * count + gaps : cardWidth;
  const usedHeight = wide ? cardHeight : cardHeight * count + gaps;
  const x = area.x + (area.width - usedWidth) / 2.0;
  const y = area.y + (area.height - usedHeight) / 2.0;
  let action = s32(0);
  if (
    EditionCard(
      session,
      s32(110),
      { x: x, y: y, width: cardWidth, height: cardHeight },
      classic
    )
  ) {
    action = s32(110);
  }
  if (showIsland) {
    const card: Rectangle = {
      x: wide ? x + cardWidth + gap : x,
      y: wide ? y : y + cardHeight + gap,
      width: cardWidth,
      height: cardHeight
    };
    if (EditionCard(session, s32(130), card, island)) {
      action = s32(130);
    }
    if (notice !== "") {
      const bounds: Rectangle = {
        x: 16.0,
        y: foot - 60.0,
        width: width - 32.0,
        height: 52.0
      };
      const palette = ShoveyPalette();
      <Box
        session={session}
        props={{
          key: u64(137),
          bounds: bounds,
          radius: 12.0,
          fill: ColorFromPacked(palette.base),
          border: ColorFromPacked(palette.border)
        }}
      />;
      <Text
        session={session}
        props={{
          key: u64(138),
          bounds: bounds,
          text: notice,
          size: s32(14),
          wrap: Wrap.TextWrapAuto,
          align: TextAlign.TextAlignCenter,
          vertical_align: TextAlign.TextAlignCenter
        }}
      />;
    }
  }
  if (
    Button({
      session: session,
      props: {
        key: u64(122),
        id: s32(122),
        label: levels,
        bounds: { x: 16.0, y: foot, width: width - 32.0, height: 48.0 },
        fit_content: true,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  ) {
    return s32(122);
  }
  return action;
}
