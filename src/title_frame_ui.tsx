import * as Title from "./title_view.zi";
import * as Shop from "shop_view";
import * as Wallet from "shop_state";
import { BookOpen, BookFrame } from "collectible_book";
import { ClassicEditorAvailable, OpenClassicEditor } from "controls";
import { AppUiFrame } from "apps/node_types";
import { AppSupports } from "kryon/app_context";
import { CarouselItem } from "kryon/carousel";
import { Rectangle } from "kryon/geometry";
import { WidgetPaletteUse, WidgetPaletteRestore } from "kryon/widget_palette";
import { CopyCString } from "std/c_string";
import { TextUntilNul } from "std/text_buffer";
import { FormatInteger } from "std/number_text";
import { ShoveyPalette } from "shovey_theme";
import { TitleCarousel, IslandNotice, CoverControls, CoverLabels } from "title_ui";
import { AppLocaleHost as Local } from "./title_view.zi";

export function Frame(frame: AppUiFrame, today: s64): boolean {
  const session = frame.session;
  const bounds: Rectangle = {
    x: 0.0,
    y: float32(frame.top),
    width: float32(frame.width),
    height: float32(frame.height - frame.bottom - frame.top)
  };
  if (!Title.prepared) {
    nativeSet(nativeRef(Title.prepared), true);
    Shop.RefreshWallet();
    nativeSet(nativeRef(Title.map_requested), false);
  }
  if (
    BookFrame(session, bounds, "") ||
    Shop.ShopFrame(session, bounds, frame.now, today)
  ) {
    return false;
  }
  WidgetPaletteUse(session, ShoveyPalette());
  let level = nativeInit<Title.TitleText>({});
  const classic = nativeInit<CarouselItem>({
    label: "Shovey",
    portrait: "assets/shovey/title/shovey-portrait.jpg",
    landscape: "assets/shovey/title/shovey-landscape.jpg",
    logo: "assets/shovey/title/shovey-logo.png",
    action: Title.LevelLabel(Local("shovey_level"), nativeSlice(level.bytes))
  });
  const islandEnabled =
    AppSupports("shovey.standalone") && AppSupports("shovey.island.enabled");
  const owned = islandEnabled && AppSupports("shovey.island.owned");
  const shown = owned || (islandEnabled && AppSupports("shovey.island.shown"));
  // Copy the price before another host call can reuse the reply buffer.
  let unlockText = nativeInit<Title.TitleText>({});
  let unlock = "";
  if (
    islandEnabled &&
    !owned &&
    CopyCString(
      Title.AppServiceHost("arcade.navigation", "island-unlock"),
      nativeSlice(unlockText.bytes)
    )
  ) {
    unlock = TextUntilNul(nativeSlice(unlockText.bytes));
  }
  const island = nativeInit<CarouselItem>({
    label: Local("shovey_island_title"),
    portrait: "assets/shovey/title/shovey-island-portrait.jpg",
    landscape: "assets/shovey/title/shovey-island-landscape.jpg",
    logo: "assets/shovey/title/shovey-island-logo.png",
    action:
      unlock !== "" ? unlock : Local(shown ? "shovey_play" : "shovey_island_unlock"),
    action_ribbon:
      islandEnabled && !owned
        ? Title.AppServiceHost("arcade.navigation", "island-offer")
        : ""
  });
  const editor = nativeInit<CarouselItem>({
    label: Local("shovey_editor"),
    portrait: "assets/shovey/title/shovey-editor-portrait.jpg",
    landscape: "assets/shovey/title/shovey-editor-landscape.jpg",
    logo: "assets/shovey/title/shovey-editor-logo.png",
    action: Local("shovey_open"),
    disabled: !ClassicEditorAvailable()
  });
  const count = islandEnabled ? s32(3) : s32(2);
  const items: [CarouselItem, CarouselItem, CarouselItem] = [
    classic,
    islandEnabled ? island : editor,
    editor
  ];
  const input = TitleCarousel(
    session,
    bounds,
    frame.now,
    Title.AppKeyHost(),
    nativeSlice(items, s32(0), count),
    nativeRef(Title.state),
    Local("shovey_levels"),
    Local("shovey_page_previous"),
    Local("shovey_page_next")
  );
  if (input.map || Title.map_requested) {
    nativeSet(nativeRef(Title.map_requested), true);
    nativeSet(nativeRef(Title.prepared), false);
    WidgetPaletteRestore(session);
    return true;
  }
  Shop.Pump(frame.now, today);
  if (islandEnabled && !owned && Title.state.selected === s32(1)) {
    let notice = nativeInit<Title.TitleNotice>({});
    if (
      CopyCString(
        Title.AppServiceHost("arcade.navigation", "island-notice"),
        nativeSlice(notice.bytes)
      ) &&
      nativeAt(notice.bytes, s32(0)) !== u8(0)
    ) {
      IslandNotice(session, bounds, TextUntilNul(nativeSlice(notice.bytes)));
    }
  }
  let digits = nativeInit<Title.TitleDigits>({});
  const avatar = AppSupports("entity.profile.picture") ? Shop.SkinPath() : "";
  const labels: CoverLabels = {
    shop: Local("shovey_shop_shop"),
    chest: Local("shovey_shop_chest"),
    book: Local("shovey_book"),
    coins: Local("shovey_shop_coins"),
    dew: Local("shovey_shop_dew"),
    profile: Local("shovey_shop_profile"),
    leaderboard: Local("shovey_shop_leaderboard")
  };
  const cover = CoverControls(
    session,
    bounds,
    labels,
    Shop.SignedIn(),
    Shop.ChestReady(today),
    frame.now,
    FormatInteger(s64(Wallet.ShopCoins()), nativeSlice(digits.bytes)),
    Shop.DewText(),
    avatar,
    u64(s32(50204) + Shop.Skin())
  );
  if (cover.shop) {
    Shop.Open(s32(1));
  }
  if (cover.chest) {
    Shop.Open(s32(2));
  }
  if (cover.book) {
    BookOpen();
  }
  if (cover.profile) {
    Title.AppServiceHost("entity.profile", "open");
  }
  if (cover.leaderboard) {
    Title.AppServiceHost("entity.profile", "leaderboard");
  }
  if (input.activated === s32(0)) {
    nativeSet(nativeRef(Title.prepared), false);
    nativeSet(nativeRef(Title.map_requested), false);
    WidgetPaletteRestore(session);
    return true;
  }
  if (input.activated === count - s32(1)) {
    OpenClassicEditor();
  } else if (islandEnabled && input.activated === s32(1)) {
    Title.AppServiceHost("arcade.navigation", "island");
  }
  WidgetPaletteRestore(session);
  return false;
}
