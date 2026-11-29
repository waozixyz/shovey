import { Session } from "kryon/session";
import { Rectangle, Vector2 } from "kryon/geometry";
import { Color, ColorFromPacked } from "kryon/drawing_props";
import { Circle, Ring } from "kryon/tsx/shape";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { SvgIcon } from "kryon/tsx/svg_icon";

export function Backdrop(session: Session, area: Rectangle): void {
    <Box session={session} props={{key: u64(59999), bounds: area, fill: ColorFromPacked(u32(0x619d41ff))}}/>;
}


export function HighlightRing(session: Session, key: u64, center: Vector2, inner_radius: float32,
    outer_radius: float32, start_angle: float32, end_angle: float32, color: Color): void {
    <Ring session={session} props={{key: key, center: center, inner_radius: inner_radius,
        outer_radius: outer_radius, start_angle: start_angle, end_angle: end_angle, color: color}}/>;
}

export function NodeButton(session: Session, place: s32, bounds: Rectangle, label: string, status: string,
    available: boolean, focused: boolean): boolean {
    const id = s32(33000) + place;
    return Button({session: session, props: {key: u64(id), id: id, bounds: bounds, label: label, detail: status,
        disabled: !available, invisible: true, icon_only: true, selected: focused, circle: true}});
}

export function NodeMarker(session: Session, place: s32, center: Vector2, radius: float32, available: boolean,
    completed: boolean, earned: s32, replay: boolean, focused: boolean): void {
    <Circle session={session} props={{key: u64(s32(900000) + place), center: center, radius: radius,
        fill: ColorFromPacked(u32(0x304c2eff))}}/>;
    <Circle session={session} props={{key: u64(s32(920000) + place), center: center, radius: 23.5,
        fill: ColorFromPacked(completed ? u32(0xf7df81ff) : available ? u32(0x75deafff) : u32(0x4f5b67ff))}}/>;
    if (completed) {
        // Older completion records carry a completion star without a performance rating.
        const count = earned > s32(0) ? s32(3) : s32(1);
        const width = earned > s32(0) ? float32(60) : float32(28);
        <Box session={session} props={{key: u64(s32(940000) + place), radius: 10.0,
            bounds: {x: center.x - width * 0.5, y: center.y + 24.0, width: width, height: 24.0},
            fill: ColorFromPacked(u32(0x183b28eb))}}/>;
        for (let star = s32(0); star < count; star += s32(1)) {
            <SvgIcon session={session} props={{bounds: {x: center.x + (count === s32(1) ? -7.5 : -24.0 + float32(star) * 17.0),
                y: center.y + 27.0, width: 15.0, height: 17.0},
                shape: "F:M12 2L15 8L22 9L17 14L18 21L12 18L6 21L7 14L2 9L9 8Z",
                color: ColorFromPacked(earned === s32(0) || star < earned ? u32(0xffe048ff) : u32(0x404836ff))}}/>;
        }
    }
    if (!available) {
        <SvgIcon session={session} props={{bounds: {x: center.x - 6.0, y: center.y - 6.0, width: 12.0, height: 12.0},
            shape: "S2rr:M6 10H18V21H6ZM8 10V6L10 4H14L16 6V10", color: ColorFromPacked(u32(0xc8d0a2ff))}}/>;
    }
    if (replay) {
        const offset = focused ? float32(18.5) : float32(14);
        <Circle session={session} props={{key: u64(s32(43000) + place), center: {x: center.x + offset, y: center.y - offset},
            radius: focused ? float32(3.5) : float32(3), fill: ColorFromPacked(u32(0xffe296ff))}}/>;
    }
}
