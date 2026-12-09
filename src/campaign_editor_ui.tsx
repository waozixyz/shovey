import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { Color } from "kryon/drawing_props";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { ImageFit } from "kryon/image";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Text } from "kryon/tsx/text";

function Control(
  session: Session,
  id: s32,
  x: float32,
  width: float32,
  label: string
): boolean {
  return Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: { x: x, y: 8.0, width: width, height: 40.0 },
      label: label,
      image: { fit: ImageFit.ImageFitContain },
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisFilled
    }
  });
}

export function LevelSelectorButton(session: Session, name: string): boolean {
  return Control(session, s32(1), 8.0, 334.0, name);
}

export function EditingToolbar(
  session: Session,
  playing: boolean,
  landscape: boolean
): s32 {
  let action = s32(0);
  if (Control(session, s32(2), 350.0, 88.0, "Previous")) {
    action = s32(2);
  }
  if (Control(session, s32(3), 446.0, 64.0, "Next")) {
    action = s32(3);
  }
  if (Control(session, s32(4), 518.0, 108.0, playing ? "Edit (Tab)" : "Play (Tab)")) {
    action = s32(4);
  }
  if (Control(session, s32(5), 634.0, 104.0, "Check (C)")) {
    action = s32(5);
  }
  if (Control(session, s32(6), 746.0, 112.0, "Watch route")) {
    action = s32(6);
  }
  if (Control(session, s32(7), 866.0, 92.0, "Undo (Z)")) {
    action = s32(7);
  }
  if (Control(session, s32(8), 966.0, 120.0, "Save (Ctrl+S)")) {
    action = s32(8);
  }
  if (Control(session, s32(13), 1094.0, 136.0, "Next to fix (U)")) {
    action = s32(13);
  }
  if (
    Control(
      session,
      s32(14),
      1238.0,
      168.0,
      landscape ? "Rotate: portrait" : "Rotate: landscape"
    )
  ) {
    action = s32(14);
  }
  return action;
}

function SmallControl(
  session: Session,
  id: s32,
  x: float32,
  width: float32,
  label: string
): boolean {
  return Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: { x: x, y: 51.0, width: width, height: 30.0 },
      label: label,
      image: { fit: ImageFit.ImageFitContain },
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisFilled
    }
  });
}

export interface ReviewState {
  update: boolean;
  approved: boolean;
  canPublish: boolean;
  diff: string;
  diffOpen: boolean;
  canDiff: boolean;
  needsRepair: boolean;
  repairing: boolean;
  canRepair: boolean;
}

export function ReviewToolbar(session: Session, state: ReviewState): s32 {
  let action = s32(0);
  if (SmallControl(session, s32(16), 8.0, 80.0, "Redo (Y)")) {
    action = s32(16);
  }
  if (SmallControl(session, s32(17), 94.0, 80.0, "Reset")) {
    action = s32(17);
  }
  if (
    Button({
      session: session,
      props: {
        key: u64(19),
        id: s32(19),
        bounds: { x: 308.0, y: 51.0, width: 100.0, height: 30.0 },
        label: state.update ? "Update" : "Approve",
        selected: state.approved,
        disabled: !state.canPublish
      }
    })
  ) {
    action = s32(19);
  }
  if (
    Button({
      session: session,
      props: {
        key: u64(20),
        id: s32(20),
        bounds: { x: 414.0, y: 51.0, width: 96.0, height: 30.0 },
        label: state.diff,
        selected: state.diffOpen,
        disabled: !state.canDiff
      }
    })
  ) {
    action = s32(20);
  }
  if (
    state.needsRepair &&
    Button({
      session: session,
      props: {
        key: u64(21),
        id: s32(21),
        bounds: { x: 516.0, y: 51.0, width: 92.0, height: 30.0 },
        label: state.repairing ? "Fixing…" : "Fix it",
        disabled: !state.canRepair
      }
    })
  ) {
    action = s32(21);
  }
  return action;
}

export function UpdateAllButton(
  session: Session,
  selector: boolean,
  allowed: boolean
): boolean {
  const bounds: Rectangle = selector
    ? { x: 350.0, y: 8.0, width: 120.0, height: 40.0 }
    : { x: 614.0, y: 51.0, width: 116.0, height: 30.0 };
  return Button({
    session: session,
    props: {
      key: u64(22),
      id: s32(22),
      bounds: bounds,
      label: "Update all",
      disabled: !allowed
    }
  });
}

export function CancelApprovalButton(session: Session, allowed: boolean): boolean {
  return (
    allowed &&
    Button({
      session: session,
      props: {
        key: u64(25),
        id: s32(25),
        bounds: { x: 742.0, y: 51.0, width: 136.0, height: 30.0 },
        label: "Cancel approval"
      }
    })
  );
}

function Caption(session: Session, key: u64, area: Rectangle, label: string): void {
  <Text
    session={session}
    props={{
      key: key,
      bounds: area,
      text: label,
      size: s32(14),
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignStart,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

export function Solution(session: Session, fill: Color, label: string): void {
  <Box
    session={session}
    props={{
      key: u64(23),
      bounds: { x: 886.0, y: 51.0, width: 220.0, height: 30.0 },
      fill: fill,
      radius: 4.0
    }}
  />;
  Caption(session, u64(24), { x: 894.0, y: 52.0, width: 204.0, height: 28.0 }, label);
}

export function Status(
  session: Session,
  width: float32,
  selector: boolean,
  label: string
): void {
  const area: Rectangle = selector
    ? { x: 482.0, y: 14.0, width: width - 494.0, height: 28.0 }
    : { x: 1118.0, y: 52.0, width: width - 1130.0, height: 28.0 };
  Caption(session, u64(9), area, label);
}
