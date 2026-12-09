import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { Color, ColorFromPacked } from "kryon/drawing_props";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { TileMapResult, TileMapCell, TileMapCellAt } from "kryon/tile_map";
import { DirectionPadBounds } from "kryon/direction_pad";
import { ImageFit } from "kryon/image";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { DirectionPad } from "kryon/tsx/direction_pad";
import { Press } from "kryon/tsx/press";
import { SvgIcon } from "kryon/tsx/svg_icon";
import { SwipeArea, SwipeFeedback } from "kryon/tsx/joystick";
import { Text } from "kryon/tsx/text";
import { Shape as FingerSwipe } from "mingcute/mingcute_filled_finger_swipe";
import { Sin } from "std/math";
import { ShoveyPalette } from "shovey_theme";
import { ControlsSetPad } from "controls";
import { TouchDirection } from "kryon/joystick";
import {
  BoardDisplayIndex,
  BoardEngineDirection,
  BoardLogicalIndex
} from "orientation";
import {
  BoardFloorSprite,
  SPRITE_PLAYER,
  SPRITE_SHOT,
  SpriteFile,
  sprite_files
} from "shovey_board";
import { SHOVEY_WIDTH } from "rules";
import { ModernImage } from "sprite_atlas";

function Caption(
  session: Session,
  key: u64,
  bounds: Rectangle,
  text: string,
  size: s32
): void {
  <Text
    session={session}
    props={{
      key: key,
      bounds: bounds,
      text: text,
      size: size,
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

function Sprite(
  session: Session,
  key: u64,
  index: s32,
  bounds: Rectangle,
  label: string
): void {
  ModernImage(session, {
    key: key,
    asset_path: SpriteFile(index),
    alt_text: label,
    bounds: bounds,
    fit: ImageFit.ImageFitContain,
    smooth: true
  });
}

function ChoiceTile(
  session: Session,
  id: s32,
  bounds: Rectangle,
  pad: boolean,
  now: float64,
  label: string,
  hint: string
): boolean {
  const press = Press({
    session: session,
    props: { key: u64(id), id: id, bounds: bounds, label: label, now: now }
  });
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{
      key: u64(id + s32(1)),
      bounds: bounds,
      fill: ColorFromPacked(palette.base),
      border: ColorFromPacked(press.down ? palette.selected : palette.border),
      radius: 14.0
    }}
  />;
  const art: Rectangle = {
    x: bounds.x + 12.0,
    y: bounds.y + 12.0,
    width: bounds.width - 24.0,
    height: bounds.height - 86.0
  };
  const side = art.width < art.height ? art.width : art.height;
  const square: Rectangle = {
    x: art.x + (art.width - side) / 2.0,
    y: art.y + (art.height - side) / 2.0,
    width: side,
    height: side
  };
  let chosen = press.clicked;
  if (!pad) {
    const cell = side / 3.0;
    for (let row = s32(0); row < s32(3); row += s32(1)) {
      for (let column = s32(0); column < s32(3); column += s32(1)) {
        Sprite(
          session,
          u64(id + s32(2) + row * s32(3) + column),
          BoardFloorSprite(s32(77), row * SHOVEY_WIDTH + column),
          {
            x: square.x + float32(column) * cell,
            y: square.y + float32(row) * cell,
            width: cell,
            height: cell
          },
          ""
        );
      }
    }
    Sprite(
      session,
      u64(id + s32(11)),
      SPRITE_PLAYER + s32(2),
      { x: square.x + cell, y: square.y + cell, width: cell, height: cell },
      "Shovey"
    );
    <SvgIcon
      session={session}
      props={{
        bounds: {
          x: square.x + side * 0.56,
          y: square.y + side * 0.46,
          width: side * 0.44,
          height: side * 0.44
        },
        shape: FingerSwipe,
        color: ColorFromPacked(u32(0xfffffff0))
      }}
    />;
    <SvgIcon
      session={session}
      props={{
        bounds: {
          x: square.x + side * 0.08,
          y: square.y + side * 0.02,
          width: side * 0.6,
          height: side * 0.3
        },
        shape: "S2.5rr:M3 12H19M14 7L19 12L14 17",
        color: ColorFromPacked(u32(0xffecaaeb))
      }}
    />;
  } else {
    const tried = DirectionPad({
      session: session,
      props: {
        key: u64(id + s32(2)),
        id: id + s32(2),
        bounds: square,
        label: label,
        now: now,
        repeat_seconds: 0.16
      }
    });
    chosen = chosen || tried.step;
  }
  Caption(
    session,
    u64(id + s32(12)),
    {
      x: bounds.x + 8.0,
      y: bounds.y + bounds.height - 72.0,
      width: bounds.width - 16.0,
      height: 26.0
    },
    label,
    s32(17)
  );
  Caption(
    session,
    u64(id + s32(13)),
    {
      x: bounds.x + 8.0,
      y: bounds.y + bounds.height - 44.0,
      width: bounds.width - 16.0,
      height: 38.0
    },
    hint,
    s32(12)
  );
  return chosen;
}

export function ControlsChoice(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32,
  now: float64,
  local: (key: string) => string
): void {
  const title = local("shovey_controls_choose");
  const full: Rectangle = { x: 0.0, y: top, width: width, height: bottom - top };
  <Box
    session={session}
    props={{ key: u64(20050), bounds: full, fill: ColorFromPacked(u32(0x000000a0)) }}
  />;
  <Press
    session={session}
    props={{
      key: u64(20051),
      id: s32(20051),
      bounds: full,
      label: title,
      now: now,
      capture: true
    }}
  />;
  const cardWidth = width - 24.0 < 640.0 ? width - 24.0 : 640.0;
  const tileWidth = (cardWidth - 48.0 - 14.0) / 2.0;
  let tileHeight = tileWidth * 1.25 + 70.0;
  if (tileHeight > bottom - top - 150.0) {
    tileHeight = bottom - top - 150.0;
  }
  const cardHeight = tileHeight + 104.0;
  const x = (width - cardWidth) / 2.0;
  let y = top + (bottom - top - cardHeight) / 2.0;
  if (y < top + 8.0) {
    y = top + 8.0;
  }
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{
      key: u64(20052),
      bounds: { x: x, y: y, width: cardWidth, height: cardHeight },
      fill: ColorFromPacked(palette.background),
      border: ColorFromPacked(palette.border),
      radius: 18.0
    }}
  />;
  Caption(
    session,
    u64(20053),
    { x: x + 16.0, y: y + 16.0, width: cardWidth - 32.0, height: 34.0 },
    title,
    s32(22)
  );
  if (
    ChoiceTile(
      session,
      s32(20055),
      { x: x + 24.0, y: y + 64.0, width: tileWidth, height: tileHeight },
      false,
      now,
      local("shovey_controls_swipe"),
      local("shovey_controls_swipe_hint")
    )
  ) {
    ControlsSetPad(false);
  }
  if (
    ChoiceTile(
      session,
      s32(20080),
      {
        x: x + 24.0 + tileWidth + 14.0,
        y: y + 64.0,
        width: tileWidth,
        height: tileHeight
      },
      true,
      now,
      local("shovey_controls_pad"),
      local("shovey_controls_pad_hint")
    )
  ) {
    ControlsSetPad(true);
  }
}

function ThrowButton(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32,
  now: float64,
  ammo: string,
  fire: string
): boolean {
  const short = width < bottom - top ? width : bottom - top;
  let size = short * 0.17;
  if (size < 64.0) {
    size = 64.0;
  }
  if (size > 104.0) {
    size = 104.0;
  }
  const bounds: Rectangle = {
    x: width - size - 16.0,
    y: bottom - size - 16.0,
    width: size,
    height: size
  };
  const pulse = float32(0.5 + 0.5 * Sin(now * 4.0));
  const glow = size * (0.08 + 0.06 * pulse);
  const glowColor: Color = {
    r: u8(255),
    g: u8(226),
    b: u8(150),
    a: u8(40.0 + 50.0 * pulse)
  };
  <Box
    session={session}
    props={{
      key: u64(20060),
      radius: (size + glow * 2.0) / 2.0,
      bounds: {
        x: bounds.x - glow,
        y: bounds.y - glow,
        width: size + glow * 2.0,
        height: size + glow * 2.0
      },
      fill: glowColor
    }}
  />;
  <Box
    session={session}
    props={{
      key: u64(20061),
      bounds: bounds,
      radius: size / 2.0,
      fill: ColorFromPacked(u32(0x282e2dc8)),
      border: ColorFromPacked(u32(0xffe296ff))
    }}
  />;
  const shot = size * 1.25;
  ModernImage(session, {
    key: u64(20062),
    asset_path: nativeAt(sprite_files, SPRITE_SHOT),
    alt_text: ammo,
    fit: ImageFit.ImageFitContain,
    smooth: true,
    bounds: {
      x: bounds.x + (size - shot) / 2.0 - shot * 0.047,
      y: bounds.y + (size - shot) / 2.0 - shot * 0.078,
      width: shot,
      height: shot
    }
  });
  return Press({
    session: session,
    props: { key: u64(20063), id: s32(20063), bounds: bounds, label: fire, now: now }
  }).clicked;
}

export interface PlayInput {
  step: s32;
  changed: boolean;
  guideRelease: boolean;
}

export function PlayControls(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32,
  now: float64,
  grid: TileMapResult,
  player: s32,
  padMode: boolean,
  landscape: boolean,
  disabled: boolean,
  guiding: boolean,
  hasAmmo: () => boolean,
  local: (key: string) => string,
  fire: () => boolean
): PlayInput {
  const bounds: Rectangle = {
    x: 0.0,
    y: top + 52.0,
    width: width,
    height: bottom - top - 52.0
  };
  let step = s32(-1);
  let changed = false;
  if (!padMode) {
    const gesture = SwipeArea({
      session: session,
      props: {
        key: u64(31000),
        id: s32(31000),
        bounds: bounds,
        label: local("shovey_controls"),
        now: now,
        min_distance: grid.cell * 0.6,
        repeat_seconds: 0.16,
        secondary_tap: true,
        disabled: disabled
      }
    });
    step = BoardEngineDirection(gesture.swiped, landscape);
    if (gesture.down && !disabled) {
      let size = grid.cell * 1.1;
      if (size < 44.0) {
        size = 44.0;
      }
      if (size > 72.0) {
        size = 72.0;
      }
      <SwipeFeedback
        session={session}
        props={{ key: u64(20070), gesture: gesture, size: size }}
      />;
    }
    if (gesture.tapped || gesture.held) {
      const cell = BoardLogicalIndex(
        TileMapCellAt(grid, gesture.x, gesture.y),
        landscape
      );
      if (
        gesture.tapped &&
        cell >= s32(0) &&
        cell === player &&
        hasAmmo() &&
        !guiding
      ) {
        changed = fire();
      } else if (cell >= s32(0)) {
        step = TouchDirection(
          float32((cell % SHOVEY_WIDTH) - (player % SHOVEY_WIDTH)),
          float32(cell / SHOVEY_WIDTH - player / SHOVEY_WIDTH),
          1.0
        );
      } else {
        const at = TileMapCell(grid, BoardDisplayIndex(player, landscape));
        step = BoardEngineDirection(
          TouchDirection(
            gesture.x - at.x - at.width / 2.0,
            gesture.y - at.y - at.height / 2.0,
            grid.cell / 2.0
          ),
          landscape
        );
      }
    }
  } else {
    const pad = DirectionPad({
      session: session,
      props: {
        key: u64(20040),
        id: s32(20040),
        bounds: DirectionPadBounds(bounds),
        label: local("shovey_controls_pad"),
        now: now,
        repeat_seconds: 0.16,
        disabled: disabled,
        floating: true
      }
    });
    if (pad.step) {
      step = BoardEngineDirection(pad.direction, landscape);
    }
  }
  if (
    hasAmmo() &&
    !disabled &&
    ThrowButton(
      session,
      width,
      top,
      bottom,
      now,
      local("shovey_ammo"),
      local("shovey_fire")
    ) &&
    !guiding
  ) {
    changed = fire() || changed;
  }
  let guideRelease = false;
  if (guiding) {
    guideRelease = Press({
      session: session,
      props: {
        key: u64(20617),
        id: s32(20617),
        bounds: bounds,
        label: local("shovey_friend_tap"),
        now: now,
        capture: true
      }
    }).released;
  }
  return { step: step, changed: changed, guideRelease: guideRelease };
}

export function LossCard(
  session: Session,
  area: Rectangle,
  lost: string,
  restart: string
): boolean {
  const width = area.width < 332.0 ? area.width - 24.0 : 308.0;
  const card: Rectangle = {
    x: area.x + (area.width - width) * 0.5,
    y: area.y + (area.height - 120.0) * 0.5,
    width: width,
    height: 120.0
  };
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{ key: u64(20091), bounds: area, fill: ColorFromPacked(u32(0x0c181984)) }}
  />;
  <Box
    session={session}
    props={{
      key: u64(20092),
      bounds: card,
      radius: 15.0,
      fill: ColorFromPacked(palette.background),
      border: ColorFromPacked(palette.border)
    }}
  />;
  Caption(
    session,
    u64(20093),
    { x: card.x + 12.0, y: card.y + 9.0, width: card.width - 24.0, height: 49.0 },
    lost,
    s32(20)
  );
  return Button({
    session: session,
    props: {
      key: u64(20094),
      id: s32(20094),
      bounds: {
        x: card.x + 16.0,
        y: card.y + 62.0,
        width: card.width - 32.0,
        height: 43.0
      },
      label: restart,
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}

export function Status(
  session: Session,
  width: float32,
  statusY: float32,
  status: string,
  icon: string
): void {
  <Button
    session={session}
    props={{
      key: u64(20021),
      id: s32(20021),
      bounds: { x: width / 2.0 - 20.0, y: statusY - 8.0, width: 40.0, height: 40.0 },
      label: status,
      icon_shape: icon,
      icon_only: true,
      disabled: true,
      fit_content: true,
      emphasis: ButtonEmphasis.ButtonEmphasisGhost
    }}
  />;
}

export function SaveNotice(
  session: Session,
  width: float32,
  bottom: float32,
  text: string
): void {
  Caption(
    session,
    u64(20019),
    { x: 16.0, y: bottom - 28.0, width: width - 32.0, height: 24.0 },
    text,
    s32(14)
  );
}

export function Hud(
  session: Session,
  width: float32,
  statusY: float32,
  bottom: float32,
  hasNoPieces: boolean,
  won: boolean,
  finale: boolean,
  cinematic: boolean,
  saveFailed: boolean,
  local: (key: string) => string
): boolean {
  let text = "";
  let icon = "";
  if (hasNoPieces) {
    text = local("shovey_ready");
    icon = "S2rr:M6 10H18V21H6ZM8 10V6L10 4H14L16 6V10";
  }
  if (won) {
    text = local("shovey_won");
    icon = "S2rr:M5 12L10 17L19 7";
  }
  if (finale) {
    text = local("shovey_finale");
    icon = "S2rr:M12 4L14 10H20L15 14L17 20L12 16L7 20L9 14L4 10H10Z";
  }
  if (icon !== "" && !cinematic) {
    Status(session, width, statusY, text, icon);
  }
  if (saveFailed) {
    SaveNotice(session, width, bottom, local("shovey_save_failed"));
  }
  return icon !== "";
}

export function HintToast(
  session: Session,
  width: float32,
  top: float32,
  text: string
): void {
  Caption(
    session,
    u64(20822),
    { x: 16.0, y: top + 104.0, width: width - 32.0, height: 40.0 },
    text,
    s32(20)
  );
}

export function BoardFade(session: Session, bounds: Rectangle, color: Color): void {
  <Box session={session} props={{ key: u64(20097), bounds: bounds, fill: color }} />;
}

export function ChestPressed(
  session: Session,
  bounds: Rectangle,
  now: float64,
  label: string,
  disabled: boolean
): boolean {
  return Press({
    session: session,
    props: {
      key: u64(20126),
      id: s32(20126),
      bounds: bounds,
      label: label,
      now: now,
      disabled: disabled
    }
  }).clicked;
}

export function FloorHint(session: Session, bounds: Rectangle, shape: string): void {
  <SvgIcon
    session={session}
    props={{ bounds: bounds, shape: shape, color: ColorFromPacked(u32(0xffca0cff)) }}
  />;
}
