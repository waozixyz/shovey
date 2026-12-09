import { ScrollResult } from "kryon/scroll";
import { Session, WidgetPartKey } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ColorFromPacked } from "kryon/drawing_props";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { ImageFit } from "kryon/image";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Image } from "kryon/tsx/image";
import { Text } from "kryon/tsx/text";
import { SHOVEY_HEADER_HEIGHT, ShoveyPalette } from "shovey_theme";
import { ShoveyGoldSparkles, ShoveyHeaderBar, ShoveyRewardGlow } from "shovey_theme_ui";
import { ModernImage } from "sprite_atlas";
import { WidgetPaletteUse, WidgetPaletteRestore } from "kryon/widget_palette";
import { AppService } from "kryon/app_context";
import { FormatInteger } from "std/number_text";
import { TextUntilNul } from "std/text_buffer";
import * as Wallet from "shop_state";
import * as Chest from "daily_chest";
import * as Products from "entity/game_shop";
import { DewFormat, DewUnits } from "entity/dew_model";
import * as Shop from "./shop_view.zi";
import { ScrollViewport } from "view_scopes";

const DEW: string = "assets/shovey/shop/dew.png";

function Caption(
  session: Session,
  key: u64,
  bounds: Rectangle,
  text: string,
  size: s32 = s32(16),
  center: boolean = false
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

function Action(
  session: Session,
  key: u64,
  bounds: Rectangle,
  label: string,
  disabled: boolean = false,
  selected: boolean = false
): boolean {
  return Button({
    session: session,
    props: {
      key: key,
      id: s32(key),
      bounds: bounds,
      label: label,
      disabled: disabled,
      selected: selected,
      fit_content: true,
      tone: selected ? ButtonTone.ButtonToneAccent : ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisSoft
    }
  });
}

export interface Price {
  path: string;
  label: string;
  amount: string;
  size: s32;
}

function PriceValue(coins: s32, dew: s64, digits: NativeSlice<u8>): Price {
  if (coins > s32(0)) {
    return {
      path: "assets/shovey/shop/coins.png",
      label: Shop.Copy("coins"),
      amount: FormatInteger(s64(coins), digits),
      size: s32(16)
    };
  }
  if (dew > s64(0) && DewFormat(dew, DewUnits, digits)) {
    return {
      path: DEW,
      label: Shop.Copy("dew"),
      amount: TextUntilNul(digits),
      size: s32(16)
    };
  }
  return { path: "", label: "", amount: Shop.Copy("free"), size: s32(15) };
}

function PriceLine(session: Session, key: u64, bounds: Rectangle, price: Price): void {
  if (price.path === "") {
    Caption(session, key, bounds, price.amount, price.size, true);
  } else {
    <Image
      session={session}
      props={{
        key: key,
        asset_path: price.path,
        alt_text: price.label,
        bounds: { x: bounds.x, y: bounds.y + 2.0, width: 26.0, height: 26.0 },
        fit: ImageFit.ImageFitContain,
        smooth: true
      }}
    />;
    Caption(
      session,
      key + u64(1),
      {
        x: bounds.x + 30.0,
        y: bounds.y,
        width: bounds.width - 30.0,
        height: bounds.height
      },
      price.amount,
      s32(16),
      false
    );
  }
}

function Card(session: Session, key: u64, bounds: Rectangle, selected: boolean): void {
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{
      key: key,
      bounds: bounds,
      radius: 16.0,
      fill: ColorFromPacked(palette.base),
      border: ColorFromPacked(selected ? palette.selected : palette.border)
    }}
  />;
}

export function Tabs(
  session: Session,
  area: Rectangle,
  labels: NativeSlice<string>,
  active: s32
): s32 {
  const width = (area.width - 24.0) / 4.0;
  let pressed = s32(-1);
  for (let tab = s32(0); tab < s32(4); tab += s32(1)) {
    if (
      Action(
        session,
        u64(s32(61300) + tab),
        {
          x: area.x + float32(tab) * (width + 8.0),
          y: area.y,
          width: width,
          height: 40.0
        },
        nativeAt(labels, tab),
        false,
        active === tab
      )
    ) {
      pressed = tab;
    }
  }
  return pressed;
}

export function SkinCard(
  session: Session,
  area: Rectangle,
  columns: s32,
  id: s32,
  name: string,
  picture: string,
  wearing: boolean,
  price: Price,
  action: string
): boolean {
  const width = (area.width - float32(columns - s32(1)) * 10.0) / float32(columns);
  const x = area.x + float32(id % columns) * (width + 10.0);
  const y = area.y + float32(id / columns) * 216.0;
  const key = u64(s32(62000) + id * s32(20));
  Card(session, key, { x: x, y: y, width: width, height: 204.0 }, wearing);
  ModernImage(session, {
    key: key + u64(1),
    asset_path: picture,
    alt_text: name,
    bounds: { x: x + (width - 76.0) / 2.0, y: y + 8.0, width: 76.0, height: 76.0 },
    fit: ImageFit.ImageFitContain,
    smooth: true
  });
  Caption(
    session,
    key + u64(2),
    { x: x + 4.0, y: y + 86.0, width: width - 8.0, height: 28.0 },
    name,
    s32(17),
    true
  );
  PriceLine(
    session,
    key + u64(3),
    { x: x + 12.0, y: y + 120.0, width: width - 24.0, height: 28.0 },
    price
  );
  return Action(
    session,
    key + u64(6),
    { x: x + 8.0, y: y + 156.0, width: width - 16.0, height: 40.0 },
    action,
    wearing,
    wearing
  );
}

export function CoinPack(
  session: Session,
  area: Rectangle,
  id: s32,
  coins: Price,
  price: Price,
  action: string
): boolean {
  const key = u64(s32(62400) + id * s32(20));
  const y = area.y + float32(id - s32(1)) * 138.0;
  Card(session, key, { x: area.x, y: y, width: area.width, height: 126.0 }, false);
  PriceLine(
    session,
    key + u64(1),
    { x: area.x + 12.0, y: y + 10.0, width: area.width / 2.0 - 12.0, height: 32.0 },
    coins
  );
  PriceLine(
    session,
    key + u64(3),
    {
      x: area.x + area.width / 2.0,
      y: y + 10.0,
      width: area.width / 2.0 - 12.0,
      height: 32.0
    },
    price
  );
  return Action(
    session,
    key + u64(6),
    { x: area.x + 12.0, y: y + 66.0, width: area.width - 24.0, height: 44.0 },
    action,
    false,
    false
  );
}

export function DailyChest(
  session: Session,
  area: Rectangle,
  ready: boolean,
  now: float64,
  label: string,
  action: string,
  amount: Price
): boolean {
  const picture: Rectangle = {
    x: area.x + (area.width - 130.0) / 2.0,
    y: area.y,
    width: 130.0,
    height: 112.0
  };
  if (ready) {
    ShoveyRewardGlow(session, u64(63010), picture, now);
  }
  <Image
    session={session}
    props={{
      key: u64(63000),
      bounds: picture,
      alt_text: label,
      asset_path: ready
        ? "assets/shovey/shop/chest-open.png"
        : "assets/shovey/shop/chest-closed.png",
      fit: ImageFit.ImageFitContain,
      smooth: true
    }}
  />;
  if (ready) {
    ShoveyGoldSparkles(session, u64(63040), picture, now);
    PriceLine(
      session,
      u64(63020),
      {
        x: area.x + (area.width - 88.0) / 2.0,
        y: area.y + 128.0,
        width: 88.0,
        height: 32.0
      },
      amount
    );
  }
  return Action(
    session,
    u64(63002),
    { x: area.x, y: area.y + 180.0, width: area.width, height: 44.0 },
    action,
    !ready,
    ready
  );
}

export function DewPane(
  session: Session,
  area: Rectangle,
  label: string,
  balance: string,
  buy: string
): boolean {
  <Image
    session={session}
    props={{
      key: u64(62500),
      asset_path: DEW,
      alt_text: label,
      bounds: {
        x: area.x + (area.width - 108.0) / 2.0,
        y: area.y + 4.0,
        width: 108.0,
        height: 108.0
      },
      fit: ImageFit.ImageFitContain,
      smooth: true
    }}
  />;
  Caption(
    session,
    u64(62501),
    { x: area.x, y: area.y + 118.0, width: area.width, height: 36.0 },
    balance,
    s32(24),
    true
  );
  return Action(
    session,
    u64(62502),
    { x: area.x, y: area.y + 178.0, width: area.width, height: 44.0 },
    buy,
    false,
    false
  );
}

function IconAction(
  session: Session,
  key: u64,
  bounds: Rectangle,
  path: string,
  label: string
): boolean {
  ModernImage(session, {
    key: key + u64(1),
    bounds: bounds,
    asset_path: path,
    alt_text: label,
    fit: ImageFit.ImageFitContain,
    smooth: true
  });
  return Button({
    session: session,
    props: { key: key, id: s32(key), bounds: bounds, label: label, invisible: true }
  });
}

export function ChestAction(session: Session, key: u64, bounds: Rectangle): boolean {
  const ready = Shop.ChestReady(Shop.chest_today);
  if (ready) {
    ShoveyRewardGlow(session, WidgetPartKey(key, s32(10)), bounds, Shop.chest_now);
  }
  const pressed = IconAction(
    session,
    key,
    bounds,
    ready ? "assets/shovey/shop/chest-open.png" : "assets/shovey/shop/chest-closed.png",
    Shop.Copy("chest")
  );
  if (ready) {
    ShoveyGoldSparkles(session, WidgetPartKey(key, s32(20)), bounds, Shop.chest_now);
  }
  return pressed;
}

export function TitleActions(session: Session, bounds: Rectangle): void {
  const size = bounds.height < 44.0 ? bounds.height : 44.0;
  if (
    IconAction(
      session,
      u64(61000),
      { x: bounds.x, y: bounds.y, width: size, height: size },
      "assets/shovey/shop/stall.png",
      Shop.Copy("shop")
    )
  ) {
    Shop.Open(s32(1));
  }
  if (
    ChestAction(session, u64(61002), {
      x: bounds.x + size + 4.0,
      y: bounds.y,
      width: size,
      height: size
    })
  ) {
    Shop.Open(s32(2));
  }
}

export function CoverActions(session: Session, bounds: Rectangle): void {
  if (
    IconAction(
      session,
      u64(61000),
      { x: bounds.x, y: bounds.y, width: 44.0, height: 44.0 },
      "assets/shovey/shop/stall.png",
      Shop.Copy("shop")
    )
  ) {
    Shop.Open(s32(1));
  }
  if (
    ChestAction(session, u64(61002), {
      x: bounds.x,
      y: bounds.y + 60.0,
      width: 44.0,
      height: 44.0
    })
  ) {
    Shop.Open(s32(2));
  }
  let digits = nativeInit<Shop.ShopShortDigits>({});
  PriceLine(
    session,
    u64(61004),
    { x: bounds.x + 48.0, y: bounds.y, width: bounds.width - 48.0, height: 28.0 },
    {
      path: "assets/shovey/shop/coins.png",
      label: Shop.Copy("coins"),
      amount: FormatInteger(s64(Wallet.ShopCoins()), nativeSlice(digits.bytes)),
      size: s32(16)
    }
  );
  PriceLine(
    session,
    u64(61006),
    {
      x: bounds.x + 48.0,
      y: bounds.y + 30.0,
      width: bounds.width - 48.0,
      height: 28.0
    },
    { path: DEW, label: Shop.Copy("dew"), amount: Shop.DewText(), size: s32(16) }
  );
}

function ResetConfirmation(): void {
  nativeSet(nativeRef(Shop.confirm), s32(0));
  nativeSet(nativeRef(Shop.notice), "");
}

function Confirmation(session: Session, bounds: Rectangle): void {
  const confirm: Rectangle = {
    x: bounds.x,
    y: bounds.y + 202.0,
    width: bounds.width,
    height: 44.0
  };
  let digits = nativeInit<Shop.ShopDigits>({});
  if (Shop.confirm === s32(200)) {
    Caption(
      session,
      u64(61602),
      { x: bounds.x, y: bounds.y + 16.0, width: bounds.width, height: 100.0 },
      Shop.Localized("shovey_hint_pack"),
      s32(20),
      true
    );
    PriceLine(
      session,
      u64(61603),
      { x: bounds.x, y: bounds.y + 120.0, width: bounds.width, height: 30.0 },
      PriceValue(s32(30), s64(0), nativeSlice(digits.bytes))
    );
    if (
      Action(
        session,
        u64(61610),
        confirm,
        Shop.Copy("confirm"),
        Wallet.ShopCoins() < s32(30)
      )
    ) {
      if (Wallet.ShopBuyHints()) {
        ResetConfirmation();
      } else {
        nativeSet(nativeRef(Shop.notice), "purchase_failed");
      }
    }
  } else {
    const pack = Shop.confirm >= s32(100);
    const id = pack ? Shop.confirm - s32(100) : Shop.confirm - s32(1);
    ModernImage(session, {
      key: u64(61601),
      asset_path: pack ? "assets/shovey/shop/coins.png" : Wallet.ShopSkinPath(id),
      alt_text: Shop.Copy("confirm"),
      fit: ImageFit.ImageFitContain,
      smooth: true,
      bounds: {
        x: bounds.x + (bounds.width - 104.0) / 2.0,
        y: bounds.y + 8.0,
        width: 104.0,
        height: 104.0
      }
    });
    let titleDigits = nativeInit<Shop.ShopShortDigits>({});
    Caption(
      session,
      u64(61602),
      { x: bounds.x, y: bounds.y + 116.0, width: bounds.width, height: 32.0 },
      pack
        ? FormatInteger(
            s64(Products.ShoveyCoinPackCoins(id)),
            nativeSlice(titleDigits.bytes)
          )
        : Shop.SkinName(id),
      s32(22),
      true
    );
    PriceLine(
      session,
      u64(61603),
      {
        x: bounds.x + (bounds.width - 100.0) / 2.0,
        y: bounds.y + 156.0,
        width: 100.0,
        height: 30.0
      },
      PriceValue(
        pack ? s32(0) : Wallet.ShopSkinCoins(id),
        pack ? Products.ShoveyCoinPackPrice(id) : Wallet.ShopSkinDew(id),
        nativeSlice(digits.bytes)
      )
    );
    if (
      Action(
        session,
        u64(61610),
        confirm,
        Shop.Copy("confirm"),
        !pack && Wallet.ShopSkinCoins(id) > Wallet.ShopCoins()
      )
    ) {
      const accepted = pack ? Wallet.ShopBuyCoins(id) : Wallet.ShopBuy(id);
      if (accepted) {
        if (!pack && Wallet.ShopAvailable(id)) {
          Wallet.ShopSelect(id);
        }
        nativeSet(nativeRef(Shop.confirm), s32(0));
        nativeSet(
          nativeRef(Shop.notice),
          !pack && Wallet.ShopAvailable(id) ? "wearing" : "purchase_pending"
        );
      } else {
        nativeSet(nativeRef(Shop.notice), "purchase_failed");
      }
    }
  }
  if (
    Action(
      session,
      u64(61611),
      { x: bounds.x, y: bounds.y + 256.0, width: bounds.width, height: 44.0 },
      Shop.Copy("cancel")
    )
  ) {
    ResetConfirmation();
  }
}

function ShopContents(
  session: Session,
  area: Rectangle,
  columns: s32,
  today: s64,
  now: float64
): void {
  if (Shop.confirm !== s32(0)) {
    Confirmation(session, area);
  } else if (Shop.page === s32(2)) {
    const ready = Chest.DailyChestReady(today);
    let digits = nativeInit<Shop.ShopShortDigits>({});
    const amount: Price = ready
      ? PriceValue(
          s32(Chest.DailyChestPlanCoins(Chest.DailyChestDay(today))),
          s64(0),
          nativeSlice(digits.bytes)
        )
      : { path: "", label: "", amount: "", size: s32(0) };
    if (
      DailyChest(
        session,
        area,
        ready,
        now,
        Shop.Copy("chest"),
        Shop.Copy(ready ? "claim" : "chest_wait"),
        amount
      )
    ) {
      if (Chest.DailyChestClaim(today)) {
        Wallet.ShopSetEarnedCoins(Chest.DailyChestCoins());
        nativeSet(nativeRef(Shop.notice), "claimed");
      } else {
        nativeSet(nativeRef(Shop.notice), "purchase_failed");
      }
    }
  } else if (Shop.tab === s32(0)) {
    for (let id = s32(0); id < Wallet.SHOP_SKIN_COUNT; id += s32(1)) {
      const wearing = Wallet.ShopSkin() === id;
      const owned = Wallet.ShopAvailable(id);
      let digits = nativeInit<Shop.ShopDigits>({});
      const price: Price = owned
        ? {
            path: "",
            label: "",
            amount: Shop.Copy(id === s32(0) ? "free" : "owned"),
            size: s32(14)
          }
        : PriceValue(
            Wallet.ShopSkinCoins(id),
            Wallet.ShopSkinDew(id),
            nativeSlice(digits.bytes)
          );
      if (
        SkinCard(
          session,
          area,
          columns,
          id,
          Shop.SkinName(id),
          Wallet.ShopSkinPath(id),
          wearing,
          price,
          Shop.Copy(wearing ? "wearing" : owned ? "wear" : "buy")
        )
      ) {
        nativeSet(nativeRef(Shop.notice), "");
        if (owned) {
          if (!Wallet.ShopSelect(id)) {
            nativeSet(nativeRef(Shop.notice), "purchase_failed");
          }
        } else {
          nativeSet(nativeRef(Shop.confirm), id + s32(1));
          nativeSet(nativeRef(Shop.scroll), s32(0));
        }
      }
    }
  } else if (Shop.tab === s32(1)) {
    for (let pack = s32(1); pack <= s32(3); pack += s32(1)) {
      let coinsDigits = nativeInit<Shop.ShopShortDigits>({});
      let priceDigits = nativeInit<Shop.ShopDigits>({});
      const coins = PriceValue(
        Products.ShoveyCoinPackCoins(pack),
        s64(0),
        nativeSlice(coinsDigits.bytes)
      );
      const price = PriceValue(
        s32(0),
        Products.ShoveyCoinPackPrice(pack),
        nativeSlice(priceDigits.bytes)
      );
      if (CoinPack(session, area, pack, coins, price, Shop.Copy("buy"))) {
        nativeSet(nativeRef(Shop.confirm), pack + s32(100));
        nativeSet(nativeRef(Shop.scroll), s32(0));
        nativeSet(nativeRef(Shop.notice), "");
      }
    }
  } else if (Shop.tab === s32(3)) {
    let digits = nativeInit<Shop.ShopShortDigits>({});
    let priceDigits = nativeInit<Shop.ShopDigits>({});
    Caption(
      session,
      u64(62600),
      { x: area.x, y: area.y, width: area.width, height: 44.0 },
      Shop.Localized("shovey_hint_pack"),
      s32(20),
      true
    );
    Caption(
      session,
      u64(62601),
      { x: area.x, y: area.y + 50.0, width: area.width, height: 44.0 },
      FormatInteger(s64(Wallet.ShopHintBank()), nativeSlice(digits.bytes)),
      s32(20),
      true
    );
    Caption(
      session,
      u64(62602),
      { x: area.x, y: area.y + 100.0, width: area.width, height: 80.0 },
      Shop.Localized("shovey_hint_loot"),
      s32(16),
      true
    );
    PriceLine(
      session,
      u64(62603),
      { x: area.x, y: area.y + 186.0, width: area.width, height: 30.0 },
      PriceValue(s32(30), s64(0), nativeSlice(priceDigits.bytes))
    );
    if (
      Action(
        session,
        u64(62610),
        { x: area.x, y: area.y + 230.0, width: area.width, height: 44.0 },
        Shop.Copy("buy"),
        Wallet.ShopCoins() < s32(30)
      )
    ) {
      nativeSet(nativeRef(Shop.confirm), s32(200));
    }
  } else if (
    DewPane(
      session,
      area,
      Shop.Copy("dew"),
      TextUntilNul(nativeSlice(Shop.dew_balance)),
      Shop.Copy("buy_dew")
    )
  ) {
    AppService("entity.profile", "dew");
  }
}

export function ShopFrame(
  session: Session,
  bounds: Rectangle,
  now: float64,
  today: s64
): boolean {
  if (!Shop.IsOpen()) {
    return false;
  }
  Shop.Pump(now, today);
  const palette = ShoveyPalette();
  WidgetPaletteUse(session, palette);
  <Box
    session={session}
    props={{
      key: u64(61100),
      bounds: bounds,
      fill: ColorFromPacked(palette.background)
    }}
  />;
  let digits = nativeInit<Shop.ShopShortDigits>({});
  if (
    ShoveyHeaderBar(
      session,
      u64(61190),
      bounds.x,
      bounds.y,
      bounds.width,
      SHOVEY_HEADER_HEIGHT,
      s32(61101),
      Shop.Copy("back"),
      FormatInteger(s64(Wallet.ShopCoins()), nativeSlice(digits.bytes)),
      Shop.Copy("coins"),
      Shop.DewText(),
      Shop.Copy("dew")
    )
  ) {
    Shop.Back();
    WidgetPaletteRestore(session);
    return true;
  }
  Caption(
    session,
    u64(61102),
    {
      x: bounds.x + 108.0,
      y: bounds.y + 6.0,
      width: bounds.width - 216.0,
      height: 44.0
    },
    Shop.Copy(Shop.page === s32(1) ? "shop" : "chest"),
    s32(20),
    true
  );
  const signedIn = Shop.SignedIn();
  const profileX = bounds.x + bounds.width - (signedIn ? 96.0 : 50.0);
  if (
    IconAction(
      session,
      u64(61104),
      { x: profileX, y: bounds.y + 8.0, width: 40.0, height: 40.0 },
      "assets/shovey/shop/profile.png",
      Shop.Copy("profile")
    )
  ) {
    AppService("entity.profile", "open");
  }
  if (
    signedIn &&
    IconAction(
      session,
      u64(61106),
      {
        x: bounds.x + bounds.width - 50.0,
        y: bounds.y + 8.0,
        width: 40.0,
        height: 40.0
      },
      "assets/shovey/shop/trophy.png",
      Shop.Copy("leaderboard")
    )
  ) {
    AppService("entity.profile", "leaderboard");
  }
  const width = bounds.width - 24.0 < 900.0 ? bounds.width - 24.0 : 900.0;
  const x = bounds.x + (bounds.width - width) / 2.0;
  let top = bounds.y + 62.0;
  if (Shop.page === s32(1)) {
    const tabs: [string, string, string, string] = [
      Shop.Copy("skins"),
      Shop.Copy("coins"),
      Shop.Copy("dew"),
      Shop.Copy("hints")
    ];
    const next = Tabs(
      session,
      { x: x, y: top, width: width, height: 40.0 },
      nativeSlice(tabs),
      Shop.tab
    );
    if (next >= s32(0)) {
      nativeSet(nativeRef(Shop.tab), next);
      nativeSet(nativeRef(Shop.scroll), s32(0));
      ResetConfirmation();
    }
    top += 50.0;
  }
  if (Shop.notice !== "") {
    Caption(
      session,
      u64(61400),
      { x: x, y: top, width: width, height: 44.0 },
      Shop.Copy(Shop.notice),
      s32(14),
      true
    );
    top += 48.0;
  }
  const gridWidth = width - 16.0;
  const columns = gridWidth >= 740.0 ? s32(4) : gridWidth >= 490.0 ? s32(3) : s32(2);
  let height = ((Wallet.SHOP_SKIN_COUNT + columns - s32(1)) / columns) * s32(216);
  if (Shop.confirm !== s32(0)) {
    height = s32(320);
  } else if (Shop.page === s32(2)) {
    height = s32(232);
  } else if (Shop.tab === s32(1)) {
    height = s32(414);
  } else if (Shop.tab === s32(2)) {
    height = s32(270);
  }
  const viewportHeight = bounds.y + bounds.height - top - 8.0;
  if (viewportHeight >= 1.0) {
    ScrollViewport(
      session,
      {
        key: u64(61500),
        bounds: { x: x, y: top, width: width, height: viewportHeight },
        content_height: height,
        scroll_offset: Shop.scroll
      },
      nativeRef(Shop.scroll),
      (view: ScrollResult): void => {
        ShopContents(session, view.content, columns, today, now);
      }
    );
  }
  WidgetPaletteRestore(session);
  return true;
}
