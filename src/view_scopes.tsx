import { Session } from "kryon/session";
import * as ScrollModel from "kryon/scroll";
import { Scroll } from "kryon/tsx/scroll";
import { Scoped } from "std/callable";

export function ScrollViewport(
  session: Session,
  props: ScrollModel.Props,
  offset: NativeRef<s32>,
  draw: Scoped<(view: ScrollModel.ScrollResult) => void>
): void {
  const view = Scroll({
    session: session,
    props: props,
    children: (view: ScrollModel.ScrollResult): void => {
      nativeSet(offset, view.scroll_offset);
      draw(view);
    }
  });
  if (!view.opened) {
    nativeSet(offset, view.scroll_offset);
  }
}
