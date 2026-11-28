import { Session } from "kryon/session";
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
import { ShoveyGoldSparkles, ShoveyPalette, ShoveyRewardGlow } from "shovey_theme";
import { ModernImage } from "sprite_atlas";

const DEW: string = "assets/shovey/shop/dew.png";

function Caption(session: Session, key: u64, bounds: Rectangle, text: string, size: s32, center: boolean): void {
    <Text session={session} props={{key: key, bounds: bounds, text: text, size: size, wrap: Wrap.TextWrapAuto,
        align: center ? TextAlign.TextAlignCenter : TextAlign.TextAlignStart, vertical_align: TextAlign.TextAlignCenter}}/>;
}

function Action(session: Session, key: u64, bounds: Rectangle, label: string, disabled: boolean,
    selected: boolean): boolean {
    return Button({session: session, props: {key: key, id: s32(key), bounds: bounds, label: label,
        disabled: disabled, selected: selected, fit_content: true,
        tone: selected ? ButtonTone.ButtonToneAccent : ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft}});
}

export interface Price {
    path: string;
    label: string;
    amount: string;
    size: s32;
}

function PriceLine(session: Session, key: u64, bounds: Rectangle, price: Price): void {
    if (price.path === "") {
        Caption(session, key, bounds, price.amount, price.size, true);
    } else {
        <Image session={session} props={{key: key, asset_path: price.path, alt_text: price.label,
            bounds: {x: bounds.x, y: bounds.y + 2.0, width: 26.0, height: 26.0},
            fit: ImageFit.ImageFitContain, smooth: true}}/>;
        Caption(session, key + u64(1), {x: bounds.x + 30.0, y: bounds.y, width: bounds.width - 30.0,
            height: bounds.height}, price.amount, s32(16), false);
    }
}

function Card(session: Session, key: u64, bounds: Rectangle, selected: boolean): void {
    const palette = ShoveyPalette();
    <Box session={session} props={{key: key, bounds: bounds, radius: 16.0,
        fill: ColorFromPacked(palette.base), border: ColorFromPacked(selected ? palette.selected : palette.border)}}/>;
}

export function Tabs(session: Session, area: Rectangle, labels: NativeSlice<string>, active: s32): s32 {
    const width = (area.width - 24.0) / 4.0;
    let pressed = s32(-1);
    for (let tab = s32(0); tab < s32(4); tab += s32(1)) {
        if (Action(session, u64(s32(61300) + tab),
            {x: area.x + float32(tab) * (width + 8.0), y: area.y, width: width, height: 40.0},
            nativeAt(labels, tab), false, active === tab)) { pressed = tab; }
    }
    return pressed;
}

export function SkinCard(session: Session, area: Rectangle, columns: s32, id: s32, name: string,
    picture: string, wearing: boolean, price: Price, action: string): boolean {
    const width = (area.width - float32(columns - s32(1)) * 10.0) / float32(columns);
    const x = area.x + float32(id % columns) * (width + 10.0);
    const y = area.y + float32(id / columns) * 216.0;
    const key = u64(s32(62000) + id * s32(20));
    Card(session, key, {x: x, y: y, width: width, height: 204.0}, wearing);
    ModernImage(session, {key: key + u64(1), asset_path: picture, alt_text: name,
        bounds: {x: x + (width - 76.0) / 2.0, y: y + 8.0, width: 76.0, height: 76.0},
        fit: ImageFit.ImageFitContain, smooth: true});
    Caption(session, key + u64(2), {x: x + 4.0, y: y + 86.0, width: width - 8.0, height: 28.0},
        name, s32(17), true);
    PriceLine(session, key + u64(3), {x: x + 12.0, y: y + 120.0, width: width - 24.0, height: 28.0}, price);
    return Action(session, key + u64(6), {x: x + 8.0, y: y + 156.0, width: width - 16.0, height: 40.0},
        action, wearing, wearing);
}

export function CoinPack(session: Session, area: Rectangle, id: s32, coins: Price, price: Price,
    action: string): boolean {
    const key = u64(s32(62400) + id * s32(20));
    const y = area.y + float32(id - s32(1)) * 138.0;
    Card(session, key, {x: area.x, y: y, width: area.width, height: 126.0}, false);
    PriceLine(session, key + u64(1), {x: area.x + 12.0, y: y + 10.0, width: area.width / 2.0 - 12.0, height: 32.0}, coins);
    PriceLine(session, key + u64(3), {x: area.x + area.width / 2.0, y: y + 10.0,
        width: area.width / 2.0 - 12.0, height: 32.0}, price);
    return Action(session, key + u64(6), {x: area.x + 12.0, y: y + 66.0, width: area.width - 24.0, height: 44.0},
        action, false, false);
}

export function DailyChest(session: Session, area: Rectangle, ready: boolean, now: float64, label: string,
    action: string, amount: Price): boolean {
    const picture: Rectangle = {x: area.x + (area.width - 130.0) / 2.0, y: area.y, width: 130.0, height: 112.0};
    if (ready) { ShoveyRewardGlow(session, u64(63010), picture, now); }
    <Image session={session} props={{key: u64(63000), bounds: picture, alt_text: label,
        asset_path: ready ? "assets/shovey/shop/chest-open.png" : "assets/shovey/shop/chest-closed.png",
        fit: ImageFit.ImageFitContain, smooth: true}}/>;
    if (ready) {
        ShoveyGoldSparkles(session, u64(63040), picture, now);
        PriceLine(session, u64(63020), {x: area.x + (area.width - 88.0) / 2.0,
            y: area.y + 128.0, width: 88.0, height: 32.0}, amount);
    }
    return Action(session, u64(63002), {x: area.x, y: area.y + 180.0, width: area.width, height: 44.0},
        action, !ready, ready);
}

export function DewPane(session: Session, area: Rectangle, label: string, balance: string, buy: string): boolean {
    <Image session={session} props={{key: u64(62500), asset_path: DEW, alt_text: label,
        bounds: {x: area.x + (area.width - 108.0) / 2.0, y: area.y + 4.0, width: 108.0, height: 108.0},
        fit: ImageFit.ImageFitContain, smooth: true}}/>;
    Caption(session, u64(62501), {x: area.x, y: area.y + 118.0, width: area.width, height: 36.0}, balance, s32(24), true);
    return Action(session, u64(62502), {x: area.x, y: area.y + 178.0, width: area.width, height: 44.0}, buy, false, false);
}
