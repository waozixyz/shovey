import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { Button } from "kryon/tsx/button";
import { Text } from "kryon/tsx/text";
import { SHOVEY_BACK_ICON } from "shovey_theme";

export interface EditToolbarLabels {
  back: string;
  levels: string;
  title: string;
  undo: string;
  play: string;
}

export interface EditToolbarInput {
  navigation: s32;
  undo: boolean;
  play: boolean;
}

export function EditToolbar(
  session: Session,
  width: float32,
  top: float32,
  labels: EditToolbarLabels,
  undoAvailable: boolean
): EditToolbarInput {
  const y = top + 6.0;
  if (
    Button({
      session: session,
      props: {
        key: u64(299),
        id: s32(299),
        bounds: { x: 8.0, y: y, width: 44.0, height: 40.0 },
        label: labels.back,
        icon_shape: SHOVEY_BACK_ICON,
        icon_only: true,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  ) {
    return { navigation: s32(299), undo: false, play: false };
  }
  if (
    Button({
      session: session,
      props: {
        key: u64(300),
        id: s32(300),
        bounds: { x: 60.0, y: y, width: 44.0, height: 40.0 },
        label: labels.levels,
        icon_shape: "S2rr:M4 4H9V9H4ZM15 4H20V9H15ZM4 15H9V20H4ZM15 15H20V20H15Z",
        icon_only: true,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  ) {
    return { navigation: s32(300), undo: false, play: false };
  }
  <Text
    session={session}
    props={{
      key: u64(301),
      bounds: { x: 112.0, y: y, width: width - 312.0, height: 40.0 },
      text: labels.title,
      size: s32(17),
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  const undo = Button({
    session: session,
    props: {
      key: u64(302),
      id: s32(302),
      bounds: { x: width - 196.0, y: y, width: 88.0, height: 40.0 },
      label: labels.undo,
      disabled: !undoAvailable,
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
  const play = Button({
    session: session,
    props: {
      key: u64(303),
      id: s32(303),
      bounds: { x: width - 104.0, y: y, width: 96.0, height: 40.0 },
      label: labels.play,
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
  return { navigation: s32(0), undo: undo, play: play };
}

export interface EditAreas {
  board: Rectangle;
  palette: Rectangle;
}

export function EditLayout(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32,
  landscape: boolean,
  status: string
): EditAreas {
  <Text
    session={session}
    props={{
      key: u64(304),
      bounds: { x: 16.0, y: top + 50.0, width: width - 32.0, height: 24.0 },
      text: status,
      size: s32(14),
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  const y = top + 78.0;
  const boardWidth = width - 16.0;
  const areaHeight = bottom - top - 86.0;
  const naturalHeight = landscape ? (boardWidth * 3.0) / 5.0 : (boardWidth * 5.0) / 3.0;
  const limit = areaHeight * (landscape ? float32(0.68) : float32(0.62));
  const height = naturalHeight < limit ? naturalHeight : limit;
  return {
    board: { x: 8.0, y: y, width: boardWidth, height: height },
    palette: {
      x: 8.0,
      y: y + height + 8.0,
      width: boardWidth,
      height: areaHeight - height - 8.0
    }
  };
}

export interface PlayToolbarLabels {
  edit: string;
  title: string;
  undo: string;
  restart: string;
}

export interface PlayToolbarInput {
  edit: boolean;
  undo: boolean;
  restart: boolean;
}

export function PlayToolbar(
  session: Session,
  width: float32,
  top: float32,
  labels: PlayToolbarLabels,
  undoAvailable: boolean
): PlayToolbarInput {
  const y = top + 6.0;
  if (
    Button({
      session: session,
      props: {
        key: u64(400),
        id: s32(400),
        bounds: { x: 8.0, y: y, width: 96.0, height: 40.0 },
        label: labels.edit,
        fit_content: true,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  ) {
    return { edit: true, undo: false, restart: false };
  }
  <Text
    session={session}
    props={{
      key: u64(401),
      text: labels.title,
      size: s32(17),
      bounds: { x: 112.0, y: y, width: width - 312.0, height: 40.0 },
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  const undo = Button({
    session: session,
    props: {
      key: u64(402),
      id: s32(402),
      bounds: { x: width - 196.0, y: y, width: 88.0, height: 40.0 },
      label: labels.undo,
      disabled: !undoAvailable,
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
  const restart = Button({
    session: session,
    props: {
      key: u64(403),
      id: s32(403),
      bounds: { x: width - 104.0, y: y, width: 96.0, height: 40.0 },
      label: labels.restart,
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
  return { edit: false, undo: undo, restart: restart };
}

export function PlayLayout(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32,
  status: string,
  won: boolean,
  lost: boolean
): Rectangle {
  if (status !== "") {
    const icon = won
      ? "S2rr:M5 12L10 17L19 7"
      : lost
        ? "S2rr:M6 6L18 18M18 6L6 18"
        : "S2rr:M6 10H18V21H6ZM8 10V6L10 4H14L16 6V10";
    <Button
      session={session}
      props={{
        key: u64(420),
        id: s32(420),
        bounds: { x: width / 2.0 - 20.0, y: top + 44.0, width: 40.0, height: 40.0 },
        label: status,
        icon_shape: icon,
        icon_only: true,
        disabled: true,
        fit_content: true,
        emphasis: ButtonEmphasis.ButtonEmphasisGhost
      }}
    />;
  }
  return { x: 8.0, y: top + 80.0, width: width - 16.0, height: bottom - top - 88.0 };
}

export function PlayThrow(
  session: Session,
  width: float32,
  bottom: float32,
  label: string
): boolean {
  return Button({
    session: session,
    props: {
      key: u64(407),
      id: s32(407),
      bounds: { x: width - 124.0, y: bottom - 64.0, width: 110.0, height: 48.0 },
      label: label,
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}
