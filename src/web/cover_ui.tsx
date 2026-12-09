import * as Game from "./game.zi";
import * as Shop from "../shop_view.zi";
import { ShopCoins } from "../shop_state.zi";
import { BookFrame, BookOpen } from "../collectible_book.zi";
import { AppKeyHost, AppLocaleHost as Local } from "./host.zi";
import { AppUiFrame } from "apps/node_types";
import { AppService, AppSupports } from "kryon/app_context";
import { CarouselItem } from "kryon/carousel";
import { Rectangle } from "kryon/geometry";
import { FormatInteger } from "std/number_text";
import { ShoveyDress } from "shovey_theme_ui";
import { CoverLabels, WebCover } from "title_ui";

function CoverArea(page: AppUiFrame): Rectangle {
  return {
    x: 0.0,
    y: float32(page.top),
    width: float32(page.width),
    height: float32(page.height - page.top - page.bottom)
  };
}

export function BookOverlay(page: AppUiFrame): void {
  BookFrame(page.session, CoverArea(page), "");
}

export function ShopOverlay(page: AppUiFrame, today: s64): void {
  Shop.ShopFrame(page.session, CoverArea(page), page.now, today);
}

export function Frame(page: AppUiFrame, today: s64): void {
  const width = float32(page.width);
  const top = float32(page.top);
  const bottom = float32(page.height - page.bottom);
  ShoveyDress(page.session, width, top, bottom);
  const items: [CarouselItem, CarouselItem] = [
    nativeInit<CarouselItem>({
      label: Local("shovey_title_art"),
      portrait: "assets/shovey/title-portrait.png",
      landscape: "assets/shovey/title-landscape.png",
      logo: "assets/shovey/logo.png",
      action: Local("shovey_play")
    }),
    nativeInit<CarouselItem>({
      label: Local("shovey_editor_art"),
      portrait: "assets/shovey/editor-portrait.png",
      landscape: "assets/shovey/editor-landscape.png",
      logo: "assets/covers/shovey-editor-logo.png",
      action: Local("shovey_open")
    })
  ];
  const labels: CoverLabels = {
    shop: Local("shovey_shop_shop"),
    chest: Local("shovey_shop_chest"),
    book: Local("shovey_book"),
    coins: Local("shovey_shop_coins"),
    dew: Local("shovey_shop_dew"),
    profile: Local("shovey_shop_profile"),
    leaderboard: Local("shovey_shop_leaderboard")
  };
  let digits = nativeInit<Game.WebCoverDigits>({});
  const profile = AppSupports("entity.profile");
  const input = WebCover(
    page.session,
    CoverArea(page),
    nativeSlice(items),
    nativeRef(Game.web_covers),
    page.now,
    AppKeyHost(),
    Local("shovey_page_previous"),
    Local("shovey_page_next"),
    labels,
    Shop.ChestReady(today),
    FormatInteger(s64(ShopCoins()), nativeSlice(digits.bytes)),
    Shop.DewText(),
    profile,
    Shop.SignedIn(),
    profile ? Shop.SkinPath() : ""
  );
  if (input.entered === s32(0) || input.entered === s32(1)) {
    Game.WebEnterCover(input.entered);
  }
  if (input.controls.shop) {
    Shop.Open(s32(1));
  }
  if (input.controls.chest) {
    Shop.Open(s32(2));
  }
  if (input.controls.book) {
    BookOpen();
  }
  if (input.controls.profile) {
    AppService("entity.profile", "open");
  }
  if (input.controls.leaderboard) {
    AppService("entity.profile", "leaderboard");
  }
}
