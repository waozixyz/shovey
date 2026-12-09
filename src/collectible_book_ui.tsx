import * as Book from "./collectible_book.zi";
import * as Collectibles from "collectibles";
import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ScrollResult } from "kryon/scroll";
import { WidgetPaletteUse, WidgetPaletteRestore } from "kryon/widget_palette";
import { ScrollViewport } from "view_scopes";
import { ColorFromPacked } from "kryon/drawing_props";
import { ImageFit } from "kryon/image";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Image } from "kryon/tsx/image";
import { Text } from "kryon/tsx/text";
import { SHOVEY_HEADER_HEIGHT, ShoveyPalette } from "shovey_theme";
import { ShoveyHeaderBar } from "shovey_theme_ui";

const BOOK: string = "assets/shovey/shop/book.png";

function Caption(
  session: Session,
  key: u64,
  bounds: Rectangle,
  text: string,
  size: s32,
  center: boolean
): void {
  <Text
    session={session}
    props={{
      key: key,
      bounds: bounds,
      text: text,
      size: size,
      wrap: Wrap.TextWrapAuto,
      align: center ? TextAlign.TextAlignCenter : TextAlign.TextAlignStart,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

export function CoverButton(
  session: Session,
  key: u64,
  bounds: Rectangle,
  label: string
): boolean {
  <Image
    session={session}
    props={{
      key: key + u64(1),
      bounds: bounds,
      asset_path: BOOK,
      alt_text: label,
      fit: ImageFit.ImageFitContain,
      smooth: true
    }}
  />;
  return Button({
    session: session,
    props: { key: key, id: s32(key), bounds: bounds, label: label, invisible: true }
  });
}

export function Header(
  session: Session,
  bounds: Rectangle,
  back: string,
  title: string
): boolean {
  <Box
    session={session}
    props={{
      key: u64(64000),
      bounds: bounds,
      fill: ColorFromPacked(ShoveyPalette().background)
    }}
  />;
  if (
    ShoveyHeaderBar(
      session,
      u64(64090),
      bounds.x,
      bounds.y,
      bounds.width,
      SHOVEY_HEADER_HEIGHT,
      s32(64001),
      back,
      "",
      "",
      "",
      "",
      56.0
    )
  ) {
    return true;
  }
  Caption(
    session,
    u64(64002),
    {
      x: bounds.x + 128.0,
      y: bounds.y + 6.0,
      width: bounds.width - 256.0,
      height: 44.0
    },
    title,
    s32(20),
    true
  );
  return false;
}

export function Summary(
  session: Session,
  area: Rectangle,
  label: string,
  count: string,
  hint: string
): void {
  <Image
    session={session}
    props={{
      key: u64(64003),
      asset_path: BOOK,
      alt_text: label,
      bounds: { x: area.x, y: area.y, width: 64.0, height: 64.0 },
      fit: ImageFit.ImageFitContain,
      smooth: true
    }}
  />;
  Caption(
    session,
    u64(64004),
    { x: area.x + 76.0, y: area.y, width: area.width - 76.0, height: 30.0 },
    count,
    s32(20),
    false
  );
  Caption(
    session,
    u64(64005),
    { x: area.x + 76.0, y: area.y + 32.0, width: area.width - 76.0, height: 32.0 },
    hint,
    s32(14),
    false
  );
}

export interface Grid {
  columns: s32;
  width: float32;
  height: float32;
  picture: float32;
  gap: float32;
}

export function GridLayout(panelWidth: float32): Grid {
  const width = panelWidth - 16.0;
  const columns = width >= 740.0 ? s32(4) : width >= 490.0 ? s32(3) : s32(2);
  const gap: float32 = 12.0;
  const cell = (width - gap * float32(columns - s32(1))) / float32(columns);
  const picture = cell - 24.0 < 96.0 ? cell - 24.0 : 96.0;
  return {
    columns: columns,
    width: cell,
    height: picture + 104.0,
    picture: picture,
    gap: gap
  };
}

export function Card(
  session: Session,
  panel: Rectangle,
  grid: Grid,
  index: s32,
  earned: boolean,
  icon: string,
  name: string,
  description: string
): void {
  const x = panel.x + float32(index % grid.columns) * (grid.width + grid.gap);
  const y = panel.y + float32(index / grid.columns) * (grid.height + grid.gap);
  const key = u64(s32(64100) + index * s32(10));
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{
      key: key,
      bounds: { x: x, y: y, width: grid.width, height: grid.height },
      radius: 12.0,
      fill: ColorFromPacked(earned ? palette.base : u32(0xebe0c9ff)),
      border: ColorFromPacked(earned ? u32(0xc7921cff) : palette.border)
    }}
  />;
  <Image
    session={session}
    props={{
      key: key + u64(1),
      asset_path: icon,
      alt_text: name,
      bounds: {
        x: x + (grid.width - grid.picture) / 2.0,
        y: y + 8.0,
        width: grid.picture,
        height: grid.picture
      },
      fit: ImageFit.ImageFitContain,
      smooth: true,
      tint: earned ? u32(0) : u32(0x1c2230ff)
    }}
  />;
  if (earned) {
    Caption(
      session,
      key + u64(2),
      {
        x: x + 8.0,
        y: y + grid.picture + 10.0,
        width: grid.width - 16.0,
        height: 28.0
      },
      name,
      s32(15),
      true
    );
    Caption(
      session,
      key + u64(3),
      {
        x: x + 8.0,
        y: y + grid.picture + 38.0,
        width: grid.width - 16.0,
        height: 60.0
      },
      description,
      s32(13),
      true
    );
  }
}

export function Toast(
  session: Session,
  area: Rectangle,
  age: float64,
  name: string,
  line: string,
  art: string
): void {
  const width = area.width - 32.0 < 380.0 ? area.width - 32.0 : 380.0;
  const rise = age < 0.25 ? float32(0.25 - age) * 48.0 : float32(0);
  const x = area.x + (area.width - width) / 2.0;
  const y = area.y + 8.0 - rise;
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{
      key: u64(64400),
      bounds: { x: x, y: y, width: width, height: 60.0 },
      fill: ColorFromPacked(palette.base),
      border: ColorFromPacked(palette.selected),
      radius: 14.0
    }}
  />;
  <Image
    session={session}
    props={{
      key: u64(64401),
      bounds: { x: x + 8.0, y: y + 6.0, width: 48.0, height: 48.0 },
      asset_path: art,
      alt_text: name,
      fit: ImageFit.ImageFitContain,
      smooth: true
    }}
  />;
  Caption(
    session,
    u64(64402),
    { x: x + 64.0, y: y, width: width - 72.0, height: 60.0 },
    line,
    s32(15),
    false
  );
}

export function Frame(
  session: Session,
  bounds: Rectangle,
  fallbackOwner: string
): boolean {
  if (!Book.BookIsOpen()) {
    return false;
  }
  const owner = Book.BookOwner(fallbackOwner);
  WidgetPaletteUse(session, ShoveyPalette());
  const title = Book.BookText("shovey_book");
  if (Header(session, bounds, Book.BookText("shovey_shop_back"), title)) {
    Book.BookBack();
    WidgetPaletteRestore(session);
    return true;
  }
  const width = bounds.width - 24.0 < 900.0 ? bounds.width - 24.0 : 900.0;
  const x = bounds.x + (bounds.width - width) / 2.0;
  const found = Collectibles.CollectibleFoundCount(owner);
  const total = Collectibles.COLLECTIBLE_COUNT;
  Summary(
    session,
    { x: x, y: bounds.y + 62.0, width: width, height: 64.0 },
    title,
    Book.BookCountText(found),
    Book.BookText(found === total ? "shovey_book_complete" : "shovey_book_hint")
  );
  const top = bounds.y + 138.0;
  const grid = GridLayout(width);
  const rows = (total + grid.columns - s32(1)) / grid.columns;
  const height = bounds.y + bounds.height - top - 8.0;
  if (height >= 1.0) {
    ScrollViewport(
      session,
      {
        key: u64(64006),
        bounds: { x: x, y: top, width: width, height: height },
        content_height: s32(float32(rows) * (grid.height + grid.gap)),
        scroll_offset: Book.book_scroll
      },
      nativeRef(Book.book_scroll),
      (panel: ScrollResult): void => {
        for (let index = s32(0); index < total; index += s32(1)) {
          const earned = Collectibles.CollectibleFound(owner, index);
          const name = earned
            ? Book.BookText(Collectibles.CollectibleNameKey(index))
            : "";
          const line = earned
            ? Book.BookText(Collectibles.CollectibleLineKey(index))
            : "";
          Card(
            session,
            panel.content,
            grid,
            index,
            earned,
            Collectibles.CollectibleIcon(index),
            name,
            line
          );
        }
      }
    );
  }
  WidgetPaletteRestore(session);
  return true;
}
