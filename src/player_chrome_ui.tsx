import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ColorFromPacked } from "kryon/drawing_props";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { TextAlign } from "kryon/text_align";
import { WidgetPaletteUse, WidgetPaletteRestore } from "kryon/widget_palette";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { ModalFrameResult } from "kryon/modal";
import { ResolvedModal } from "kryon/tsx/modal";
import { LoadingIndicator } from "kryon/tsx/loading_indicator";
import { Text } from "kryon/tsx/text";
import { SHOVEY_BACK_ICON, ShoveyPalette } from "shovey_theme";
import { ShoveyHeaderBar } from "shovey_theme_ui";

export function CollectionBlank(session: Session, viewport: Rectangle): void {
  <Box
    session={session}
    props={{
      key: u64(49400),
      bounds: viewport,
      fill: ColorFromPacked(ShoveyPalette().background)
    }}
  />;
}

export function CollectionLoading(
  session: Session,
  viewport: Rectangle,
  now: float64
): void {
  CollectionBlank(session, viewport);
  <Button
    session={session}
    props={{ key: u64(49401), id: s32(49401), bounds: viewport, invisible: true }}
  />;
  <LoadingIndicator
    session={session}
    props={{ key: u64(49402), bounds: viewport, now: now, scale: 1.5 }}
  />;
}

export function CollectionNavigation(
  session: Session,
  viewport: Rectangle,
  title: string,
  back: () => void
): void {
  WidgetPaletteUse(session, ShoveyPalette());
  ShoveyHeaderBar(session, u64(6), viewport.x, viewport.y, viewport.width);
  if (
    Button({
      session: session,
      props: {
        key: u64(7),
        id: s32(7),
        label: "Back",
        bounds: {
          x: viewport.x + 12.0,
          y: viewport.y + 6.0,
          width: 108.0,
          height: 44.0
        },
        icon_shape: SHOVEY_BACK_ICON,
        fit_content: true,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  ) {
    back();
  }
  <Text
    session={session}
    props={{
      key: u64(8),
      text: title,
      size: s32(20),
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter,
      bounds: {
        x: viewport.x + 128.0,
        y: viewport.y + 6.0,
        width: viewport.width - 256.0,
        height: 44.0
      }
    }}
  />;
  WidgetPaletteRestore(session);
}

export function AndroidBackdrop(
  session: Session,
  window: Rectangle,
  viewport: Rectangle
): void {
  <Box
    session={session}
    props={{ key: u64(49510), bounds: window, fill: ColorFromPacked(u32(0x000000ff)) }}
  />;
  <Box
    session={session}
    props={{
      key: u64(49511),
      bounds: viewport,
      fill: ColorFromPacked(ShoveyPalette().background)
    }}
  />;
}

export function ProfileModal(
  session: Session,
  viewport: Rectangle,
  title: string,
  backLabel: string,
  key: s32,
  modifiers: s32,
  back: () => boolean,
  render: (session: Session, content: Rectangle, key: s32, modifiers: s32) => boolean
): boolean {
  WidgetPaletteUse(session, ShoveyPalette());
  const width = viewport.width - 32.0 < 560.0 ? viewport.width - 32.0 : 560.0;
  const height = viewport.height - 32.0 < 720.0 ? viewport.height - 32.0 : 720.0;
  let ok = true;
  const modal = ResolvedModal({
    session: session,
    props: {
      key: u64(49000),
      id: s32(49000),
      title: title,
      width: s32(width),
      height: s32(height),
      scale: 1.0,
      has_right_action: true,
      right_label: backLabel
    },
    children: (view: ModalFrameResult): void => {
      if (view.dismissed || view.right_clicked) {
        back();
      }
      ok = render(session, view.layout.content, key, modifiers);
    }
  });
  if (!modal.opened && (modal.dismissed || modal.right_clicked)) {
    back();
  }
  WidgetPaletteRestore(session);
  return ok;
}
