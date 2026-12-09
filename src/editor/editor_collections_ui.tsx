import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { Props as TextAreaProps, Result as TextAreaResult } from "kryon/text_area";
import { Button } from "kryon/tsx/button";
import { Text } from "kryon/tsx/text";
import { TextArea } from "kryon/tsx/text_area";
import { SHOVEY_BACK_ICON } from "shovey_theme";

function Action(
  session: Session,
  id: s32,
  bounds: Rectangle,
  label: string,
  disabled: boolean,
  selected: boolean
): boolean {
  return Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      disabled: disabled,
      selected: selected,
      fit_content: true,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}

export function PageHeader(
  session: Session,
  id: s32,
  width: float32,
  top: float32,
  back: string,
  title: string
): boolean {
  const y = top + 6.0;
  if (
    Action(session, id, { x: 8.0, y: y, width: 96.0, height: 40.0 }, back, false, false)
  ) {
    return true;
  }
  <Text
    session={session}
    props={{
      key: u64(id + s32(1)),
      text: title,
      size: s32(20),
      bounds: {
        x: 112.0,
        y: y,
        width: width - (id === s32(500) ? float32(232) : float32(224)),
        height: 40.0
      },
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  return false;
}

export function PageStatus(
  session: Session,
  id: u64,
  width: float32,
  top: float32,
  message: string
): void {
  <Text
    session={session}
    props={{
      key: id,
      text: message,
      size: s32(14),
      wrap: Wrap.TextWrapAuto,
      bounds: { x: 16.0, y: top + 52.0, width: width - 32.0, height: 44.0 },
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

export function ExportCopy(
  session: Session,
  width: float32,
  top: float32,
  label: string,
  ready: boolean
): boolean {
  return Action(
    session,
    s32(502),
    { x: width - 112.0, y: top + 6.0, width: 104.0, height: 40.0 },
    label,
    !ready,
    false
  );
}

export function ExportText(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32,
  props: TextAreaProps
): TextAreaResult {
  props.key = u64(504);
  props.bounds = {
    x: 16.0,
    y: top + 100.0,
    width: width - 32.0,
    height: bottom - top - 108.0
  };
  props.read_only = true;
  props.wrap = true;
  return TextArea({ session: session, props: props });
}

export function CollectionTitle(
  width: float32,
  y: float32,
  account: boolean
): Rectangle {
  return account
    ? { x: 68.0, y: y, width: width - 136.0, height: 40.0 }
    : { x: 16.0, y: y, width: width - 32.0, height: 40.0 };
}

export function CollectionArrows(
  session: Session,
  width: float32,
  y: float32,
  canBack: boolean,
  canNext: boolean
): s32 {
  if (
    Button({
      session: session,
      props: {
        key: u64(614),
        id: s32(614),
        bounds: { x: 16.0, y: y, width: 44.0, height: 40.0 },
        icon_shape: SHOVEY_BACK_ICON,
        disabled: !canBack,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  ) {
    return s32(-1);
  }
  return Button({
    session: session,
    props: {
      key: u64(615),
      id: s32(615),
      bounds: { x: width - 60.0, y: y, width: 44.0, height: 40.0 },
      icon_shape: "S2rr:M9 5L16 12L9 19",
      disabled: !canNext,
      tone: ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  })
    ? s32(1)
    : s32(0);
}

export function Visibility(
  session: Session,
  width: float32,
  y: float32,
  labels: NativeSlice<string>,
  active: s32,
  busy: boolean
): s32 {
  const third = (width - 48.0) / 3.0;
  let selected = active;
  for (let option = s32(0); option < s32(3); option += s32(1)) {
    if (
      Action(
        session,
        s32(604) + option,
        { x: 16.0 + float32(option) * (third + 8.0), y: y, width: third, height: 40.0 },
        nativeAt(labels, option),
        busy,
        selected === option
      )
    ) {
      selected = option;
    }
  }
  return selected;
}

export interface PublicationLabels {
  publish: string;
  unpublish: string;
  newCollection: string;
  deleteCollection: string;
  levels: string;
}

export interface PublicationInput {
  publish: boolean;
  unpublish: boolean;
  create: boolean;
  remove: boolean;
  list: Rectangle;
}

export function PublicationActions(
  session: Session,
  width: float32,
  y: float32,
  bottom: float32,
  labels: PublicationLabels,
  published: boolean,
  canPublish: boolean,
  account: boolean,
  busy: boolean,
  canDelete: boolean
): PublicationInput {
  const pair = (width - 40.0) / 2.0;
  const half = published ? pair : width - 32.0;
  const publish = Action(
    session,
    s32(610),
    { x: 16.0, y: y, width: half, height: 44.0 },
    labels.publish,
    !canPublish,
    false
  );
  const unpublish =
    published &&
    Action(
      session,
      s32(611),
      { x: 24.0 + half, y: y, width: half, height: 44.0 },
      labels.unpublish,
      !canPublish,
      false
    );
  y += 52.0;
  let create = false;
  let remove = false;
  if (account) {
    create = Action(
      session,
      s32(616),
      { x: 16.0, y: y, width: pair, height: 44.0 },
      labels.newCollection,
      busy,
      false
    );
    remove = Action(
      session,
      s32(617),
      { x: 24.0 + pair, y: y, width: pair, height: 44.0 },
      labels.deleteCollection,
      !canDelete,
      false
    );
    y += 52.0;
  }
  <Text
    session={session}
    props={{
      key: u64(612),
      text: labels.levels,
      size: s32(16),
      wrap: Wrap.TextWrapAuto,
      bounds: { x: 16.0, y: y, width: width - 32.0, height: 28.0 },
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
  y += 32.0;
  return {
    publish: publish,
    unpublish: unpublish,
    create: create,
    remove: remove,
    list: { x: 16.0, y: y, width: width - 32.0, height: bottom - y - 8.0 }
  };
}

export function PublicationLevel(
  session: Session,
  index: s32,
  bounds: Rectangle,
  label: string,
  member: boolean,
  busy: boolean
): boolean {
  const id = s32(620000) + index * s32(2);
  return Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      selected: member,
      disabled: busy,
      icon_shape: member ? "S2rr:M5 12L10 17L19 7" : "S2rr:M5 5H19V19H5Z",
      fit_content: true,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}

export function SearchField(width: float32, y: float32): Rectangle {
  return { x: 16.0, y: y, width: width - 136.0, height: 40.0 };
}

export function Search(
  session: Session,
  width: float32,
  y: float32,
  label: string,
  enabled: boolean
): boolean {
  return Action(
    session,
    s32(704),
    { x: width - 112.0, y: y, width: 96.0, height: 40.0 },
    label,
    !enabled,
    false
  );
}

export function ExploreResult(
  session: Session,
  index: s32,
  bounds: Rectangle,
  label: string,
  detail: string,
  busy: boolean
): boolean {
  const id = s32(700000) + index * s32(2);
  return Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      detail: detail,
      disabled: busy,
      fit_content: true,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}
