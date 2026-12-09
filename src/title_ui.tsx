import { Session, WidgetPartKey } from "kryon/session";
import {
  CarouselActionRibbon,
  CarouselItem,
  CarouselState,
  CarouselSelect,
  CarouselTitle,
  CarouselWheel
} from "kryon/carousel";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { ColorFromPacked } from "kryon/drawing_props";
import { Rectangle } from "kryon/geometry";
import { ImageFit } from "kryon/image";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Carousel } from "kryon/tsx/carousel";
import { Image } from "kryon/tsx/image";
import { SwipeArea } from "kryon/tsx/joystick";
import { Text } from "kryon/tsx/text";
import { SHOVEY_BACK_ICON, ShoveyPalette } from "shovey_theme";
import {
  ShoveyAccentIcon,
  ShoveyAction,
  ShoveyGoldSparkles,
  ShoveyRewardGlow
} from "shovey_theme_ui";

export function CarouselArtwork(
  session: Session,
  area: Rectangle,
  items: NativeSlice<CarouselItem>,
  count: s32,
  position: float32
): void {
  for (let index = s32(0); index < count; index += s32(1)) {
    const offset = (float32(index) - position) * area.width;
    if (offset < -area.width || offset > area.width) {
      continue;
    }
    const item = nativeAt(items, index);
    <Image
      session={session}
      props={{
        key: u64(s32(50100) + index),
        bounds: {
          x: area.x + offset,
          y: area.y,
          width: area.width,
          height: area.height
        },
        asset_path:
          area.height > area.width || item.landscape === ""
            ? item.portrait
            : item.landscape,
        alt_text: item.label,
        fit: ImageFit.ImageFitCover,
        smooth: true
      }}
    />;
  }
}

export interface CarouselInput {
  activated: s32;
  selected: s32;
  map: boolean;
}

export function TitleCarousel(
  session: Session,
  bounds: Rectangle,
  now: float64,
  key: s32,
  items: NativeSlice<CarouselItem>,
  state: NativeRef<CarouselState>,
  levels: string,
  previous: string,
  next: string
): CarouselInput {
  const count = s32(items.count);
  const gesture = SwipeArea({
    session: session,
    props: {
      key: u64(50000),
      bounds: bounds,
      label: "Shovey",
      now: now,
      min_distance: 48.0
    }
  });
  let delta = s32(0);
  if (gesture.swiped === s32(0) || key === s32(262)) {
    delta = s32(1);
  }
  if (gesture.swiped === s32(2) || key === s32(263)) {
    delta = s32(-1);
  }
  const wheel = CarouselWheel(session, bounds);
  if (wheel !== 0.0 && now - state.wheel_time > 0.18) {
    delta = wheel < 0.0 ? s32(1) : s32(-1);
    state.wheel_time = now;
  }
  CarouselSelect(state, count, delta, now);
  CarouselArtwork(session, bounds, items, count, state.position);
  CarouselTitle(
    session,
    {
      key: u64(50000),
      bounds: bounds,
      logo_max_width: bounds.width < 600.0 ? bounds.width * 0.58 : 360.0,
      logo_top: 120.0
    },
    items,
    state,
    1.0
  );
  const input = CarouselActions(
    session,
    bounds,
    nativeAt(items, state.selected),
    count,
    state.selected,
    levels,
    previous,
    next
  );
  state.selected = input.selected;
  return input;
}

function ActionTop(area: Rectangle): float32 {
  const middle = area.y + area.height * 0.5;
  const bottom = area.y + area.height - 196.0;
  return bottom < middle ? middle : bottom;
}

export function CarouselActions(
  session: Session,
  area: Rectangle,
  item: CarouselItem,
  count: s32,
  selected: s32,
  levels: string,
  previous: string,
  next: string
): CarouselInput {
  const y = ActionTop(area);
  const rowWidth = area.width - 48.0 < 348.0 ? area.width - 48.0 : 348.0;
  const singleWidth = area.width - 64.0 < 280.0 ? area.width - 64.0 : 280.0;
  const width = selected === s32(0) ? rowWidth - 72.0 : singleWidth;
  const x =
    selected === s32(0)
      ? area.x + (area.width - rowWidth) / 2.0 + 72.0
      : area.x + (area.width - width) / 2.0;
  const action: Rectangle = { x: x, y: y, width: width, height: 64.0 };
  const activated = ShoveyAction(
    session,
    s32(49222),
    action,
    item.action,
    true,
    item.disabled,
    ""
  )
    ? selected
    : s32(-1);
  const map =
    selected === s32(0) &&
    ShoveyAccentIcon(
      session,
      s32(49224),
      { x: x - 72.0, y: y, width: 64.0, height: 64.0 },
      levels,
      "S2rr:M3 3H9V9H3ZM15 3H21V9H15ZM3 15H9V21H3ZM15 15H21V21H15Z"
    );
  CarouselActionRibbon(session, u64(50250), action, item.action_ribbon, 1.0);
  const middle = area.y + area.height * 0.5 - 24.0;
  if (
    selected > s32(0) &&
    Button({
      session: session,
      props: {
        key: u64(50251),
        bounds: { x: area.x + 12.0, y: middle, width: 48.0, height: 48.0 },
        label: previous,
        icon_shape: SHOVEY_BACK_ICON,
        icon_only: true,
        circle: true,
        emphasis: ButtonEmphasis.ButtonEmphasisFilled
      }
    })
  ) {
    selected -= s32(1);
  }
  if (
    selected < count - s32(1) &&
    Button({
      session: session,
      props: {
        key: u64(50252),
        bounds: { x: area.x + area.width - 60.0, y: middle, width: 48.0, height: 48.0 },
        label: next,
        icon_shape: "S2rr:M9 5L16 12L9 19",
        icon_only: true,
        circle: true,
        emphasis: ButtonEmphasis.ButtonEmphasisFilled
      }
    })
  ) {
    selected += s32(1);
  }
  const dots = float32(count - s32(1)) * 16.0 + 22.0;
  let left = area.x + (area.width - dots) / 2.0;
  <Box
    session={session}
    props={{
      key: u64(50253),
      bounds: { x: left - 10.0, y: y + 78.0, width: dots + 20.0, height: 24.0 },
      fill: ColorFromPacked(u32(0x18311cb4)),
      radius: 12.0
    }}
  />;
  for (let page = s32(0); page < count; page += s32(1)) {
    const width = page === selected ? float32(22) : float32(8);
    <Box
      session={session}
      props={{
        key: u64(s32(50260) + page),
        bounds: { x: left, y: y + 86.0, width: width, height: 8.0 },
        fill: ColorFromPacked(page === selected ? u32(0xffedb5ff) : u32(0xffffff87)),
        radius: 4.0
      }}
    />;
    left += width + 8.0;
  }
  return { activated: activated, selected: selected, map: map };
}

export function IslandNotice(session: Session, area: Rectangle, message: string): void {
  const width = area.width - 48.0 < 420.0 ? area.width - 48.0 : 420.0;
  const x = area.x + (area.width - width) / 2.0;
  const y = ActionTop(area) - 86.0;
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{
      key: u64(49220),
      bounds: { x: x, y: y, width: width, height: 56.0 },
      fill: ColorFromPacked(palette.base),
      border: ColorFromPacked(palette.border),
      radius: 14.0
    }}
  />;
  <Text
    session={session}
    props={{
      key: u64(49221),
      bounds: { x: x + 12.0, y: y + 4.0, width: width - 24.0, height: 48.0 },
      text: message,
      size: s32(15),
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignCenter,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

function ImageAction(
  session: Session,
  key: u64,
  area: Rectangle,
  art: string,
  label: string
): boolean {
  <Image
    session={session}
    props={{
      key: key + u64(1),
      bounds: area,
      asset_path: art,
      alt_text: label,
      fit: ImageFit.ImageFitContain,
      smooth: true
    }}
  />;
  return Button({
    session: session,
    props: { key: key, id: s32(key), bounds: area, label: label, invisible: true }
  });
}

function Balance(
  session: Session,
  key: u64,
  area: Rectangle,
  art: string,
  label: string,
  value: string
): void {
  <Image
    session={session}
    props={{
      key: key,
      bounds: { x: area.x, y: area.y + 2.0, width: 24.0, height: 24.0 },
      asset_path: art,
      alt_text: label,
      fit: ImageFit.ImageFitContain,
      smooth: true
    }}
  />;
  <Text
    session={session}
    props={{
      key: key + u64(1),
      bounds: {
        x: area.x + 28.0,
        y: area.y + 4.0,
        width: area.width - 28.0,
        height: 24.0
      },
      text: value,
      size: s32(15)
    }}
  />;
}

export interface CoverLabels {
  shop: string;
  chest: string;
  book: string;
  coins: string;
  dew: string;
  profile: string;
  leaderboard: string;
}

export interface CoverInput {
  shop: boolean;
  chest: boolean;
  book: boolean;
  profile: boolean;
  leaderboard: boolean;
}

export function CoverControls(
  session: Session,
  area: Rectangle,
  labels: CoverLabels,
  signedIn: boolean,
  chestReady: boolean,
  now: float64,
  coinBalance: string,
  dewBalance: string,
  avatar: string,
  avatarKey: u64
): CoverInput {
  const y = area.y + 12.0;
  const profileX = area.x + area.width - (signedIn ? float32(104) : float32(56));
  const shop = ImageAction(
    session,
    u64(49200),
    { x: 12.0, y: y, width: 44.0, height: 44.0 },
    "assets/shovey/shop/stall.png",
    labels.shop
  );
  const chestArea: Rectangle = { x: 12.0, y: y + 60.0, width: 44.0, height: 44.0 };
  if (chestReady) {
    ShoveyRewardGlow(session, WidgetPartKey(u64(49202), s32(10)), chestArea, now);
  }
  const chest = ImageAction(
    session,
    u64(49202),
    chestArea,
    chestReady
      ? "assets/shovey/shop/chest-open.png"
      : "assets/shovey/shop/chest-closed.png",
    labels.chest
  );
  if (chestReady) {
    ShoveyGoldSparkles(session, WidgetPartKey(u64(49202), s32(20)), chestArea, now);
  }
  const book = ImageAction(
    session,
    u64(49208),
    { x: profileX - 48.0, y: y, width: 44.0, height: 44.0 },
    "assets/shovey/shop/book.png",
    labels.book
  );
  const balanceWidth = profileX - area.x - 120.0;
  Balance(
    session,
    u64(49210),
    { x: 60.0, y: y, width: balanceWidth, height: 28.0 },
    "assets/shovey/shop/coins.png",
    labels.coins,
    coinBalance
  );
  Balance(
    session,
    u64(49212),
    { x: 60.0, y: y + 30.0, width: balanceWidth, height: 28.0 },
    "assets/shovey/shop/dew.png",
    labels.dew,
    dewBalance
  );
  const profileArea: Rectangle = { x: profileX, y: y, width: 44.0, height: 44.0 };
  if (avatar !== "") {
    <Image
      session={session}
      props={{
        key: avatarKey,
        bounds: profileArea,
        asset_path: avatar,
        alt_text: labels.profile,
        fit: ImageFit.ImageFitContain,
        smooth: true,
        radius: 22.0
      }}
    />;
  }
  const profile = Button({
    session: session,
    props: {
      key: u64(49204),
      bounds: profileArea,
      label: labels.profile,
      invisible: avatar !== "",
      icon_only: avatar === "",
      circle: avatar === "",
      icon_shape:
        "S2rr:M20 21V19C20 16.79 18.21 15 16 15H8C5.79 15 4 16.79 4 19V21M16 7A4 4 0 1 1 8 7A4 4 0 1 1 16 7"
    }
  });
  const leaderboard =
    signedIn &&
    ImageAction(
      session,
      u64(49206),
      { x: area.x + area.width - 56.0, y: y, width: 44.0, height: 44.0 },
      "assets/shovey/shop/trophy.png",
      labels.leaderboard
    );
  return {
    shop: shop,
    chest: chest,
    book: book,
    profile: profile,
    leaderboard: leaderboard
  };
}

export interface WebCoverInput {
  entered: s32;
  controls: CoverInput;
}

function WebBalance(
  session: Session,
  key: u64,
  area: Rectangle,
  art: string,
  label: string,
  value: string
): void {
  <Image
    session={session}
    props={{
      key: key,
      bounds: { x: area.x, y: area.y + 2.0, width: 26.0, height: 26.0 },
      asset_path: art,
      alt_text: label,
      fit: ImageFit.ImageFitContain,
      smooth: true
    }}
  />;
  <Text
    session={session}
    props={{
      key: key + u64(1),
      bounds: {
        x: area.x + 30.0,
        y: area.y,
        width: area.width - 30.0,
        height: area.height
      },
      text: value,
      size: s32(16),
      wrap: Wrap.TextWrapAuto,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

export function WebCover(
  session: Session,
  area: Rectangle,
  items: NativeSlice<CarouselItem>,
  state: NativeRef<CarouselState>,
  now: float64,
  key: s32,
  previous: string,
  next: string,
  labels: CoverLabels,
  chestReady: boolean,
  coins: string,
  dew: string,
  hasProfile: boolean,
  signedIn: boolean,
  avatar: string
): WebCoverInput {
  const entered = Carousel({
    session: session,
    props: {
      key: u64(20210),
      bounds: area,
      logo_max_width: area.width < 600.0 ? area.width * 0.58 : 360.0,
      logo_top: 120.0,
      now: now,
      key_pressed: key,
      dark: true,
      label: nativeAt(items, s32(0)).label,
      previous_label: previous,
      next_label: next
    },
    items: items,
    state: state
  });
  const y = area.y + 12.0;
  const shop = ImageAction(
    session,
    u64(61000),
    { x: 12.0, y: y, width: 44.0, height: 44.0 },
    "assets/shovey/shop/stall.png",
    labels.shop
  );
  const chestArea: Rectangle = { x: 12.0, y: y + 60.0, width: 44.0, height: 44.0 };
  if (chestReady) {
    ShoveyRewardGlow(session, WidgetPartKey(u64(61002), s32(10)), chestArea, now);
  }
  const chest = ImageAction(
    session,
    u64(61002),
    chestArea,
    chestReady
      ? "assets/shovey/shop/chest-open.png"
      : "assets/shovey/shop/chest-closed.png",
    labels.chest
  );
  if (chestReady) {
    ShoveyGoldSparkles(session, WidgetPartKey(u64(61002), s32(20)), chestArea, now);
  }
  WebBalance(
    session,
    u64(61004),
    { x: 60.0, y: y, width: area.width - 176.0, height: 28.0 },
    "assets/shovey/shop/coins.png",
    labels.coins,
    coins
  );
  WebBalance(
    session,
    u64(61006),
    { x: 60.0, y: y + 30.0, width: area.width - 176.0, height: 28.0 },
    "assets/shovey/shop/dew.png",
    labels.dew,
    dew
  );
  const book = ImageAction(
    session,
    u64(20404),
    { x: 64.0, y: y + 60.0, width: 44.0, height: 44.0 },
    "assets/shovey/shop/book.png",
    labels.book
  );
  const profile =
    hasProfile &&
    ImageAction(
      session,
      u64(20400),
      { x: area.width - 104.0, y: y, width: 44.0, height: 44.0 },
      avatar,
      labels.profile
    );
  const leaderboard =
    hasProfile &&
    signedIn &&
    ImageAction(
      session,
      u64(20402),
      { x: area.width - 56.0, y: y, width: 44.0, height: 44.0 },
      "assets/shovey/shop/trophy.png",
      labels.leaderboard
    );
  return {
    entered: entered,
    controls: {
      shop: shop,
      chest: chest,
      book: book,
      profile: profile,
      leaderboard: leaderboard
    }
  };
}
