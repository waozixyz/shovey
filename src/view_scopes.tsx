import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { PointerFrame } from "kryon/input_protocol";
import * as ScrollModel from "kryon/scroll";
import * as ModalModel from "kryon/modal";
import { Scroll } from "kryon/tsx/scroll";
import { ResolvedModal } from "kryon/tsx/modal";
import { Scoped } from "std/callable";
import { Grid } from "collectible_book_ui";
import { WorldMapViewState, WorldMapViewProps, WorldMapSelection } from "world_map_model";

export function ScrollViewport(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    draw: Scoped<(view: ScrollModel.ScrollResult) => void>): void {
    const view = Scroll({session: session, props: props, children: (view: ScrollModel.ScrollResult): void => {
        nativeSet(offset, view.scroll_offset);
        draw(view);
    }});
    if (!view.opened) { nativeSet(offset, view.scroll_offset); }
}

export interface EndingBoardsContext {
    first: s32;
    shown: s32;
    columns: s32;
    rows: s32;
    count: s32;
    gap: float32;
    row_height: float32;
    rolled: float32;
    card_width: float32;
    card_height: float32;
    landscape: boolean;
}

export function EndingBoards(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<EndingBoardsContext>,
    draw: (context: NativeRef<EndingBoardsContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}

export interface LevelSelectCardsContext {
    listed: s32;
    columns: s32;
    row_height: s32;
    cell: float32;
    preview_height: float32;
    landscape: boolean;
}

export function LevelSelectCards(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<LevelSelectCardsContext>,
    draw: (context: NativeRef<LevelSelectCardsContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}

export interface GuideScrollCardsContext {
    topics: u64;
    heights: NativeSlice<float32>;
    w: float32;
}

export function GuideScrollCards(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<GuideScrollCardsContext>,
    draw: (context: NativeRef<GuideScrollCardsContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}

export interface SettingsScrollContext {
    updates_setting: boolean;
    friend_setting: boolean;
}

export function SettingsScroll(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<SettingsScrollContext>,
    draw: (context: NativeRef<SettingsScrollContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}

export function SettingsContent(session: Session, props: ModalModel.Props,
    draw: (view: ModalModel.ModalFrameResult) => void): ModalModel.ModalFrameResult {
    return ResolvedModal({session: session, props: props, children: (view: ModalModel.ModalFrameResult): void => {
        draw(view);
    }});
}

export interface BookCardsContext {
    session: Session;
    owner: string;
    grid: Grid;
}

export function BookCards(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<BookCardsContext>,
    draw: (context: NativeRef<BookCardsContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}

export interface ShopContentsContext {
    session: Session;
    today: s64;
    now: float64;
    columns: s32;
}

export function ShopContents(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<ShopContentsContext>,
    draw: (context: NativeRef<ShopContentsContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}

export interface WorldMapContentContext {
    session: Session;
    bounds: Rectangle;
    state: NativeRef<WorldMapViewState>;
    props: WorldMapViewProps;
    width: float32;
    camera: Rectangle;
    pointer: PointerFrame;
    result: WorldMapSelection;
    opened: boolean;
}

export function WorldMapContent(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<WorldMapContentContext>,
    draw: (context: NativeRef<WorldMapContentContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}

export interface EntityModalContext {
    session: Session;
    key: s32;
    modifiers: s32;
    ok: boolean;
}

export function EntityModalContent(session: Session, props: ModalModel.Props,
    context: NativeRef<EntityModalContext>,
    draw: (context: NativeRef<EntityModalContext>, view: ModalModel.ModalFrameResult) => void): ModalModel.ModalFrameResult {
    return ResolvedModal({session: session, props: props, children: (view: ModalModel.ModalFrameResult): void => {
        draw(context, view);
    }});
}

export interface PaletteTilesContext {
    area: Rectangle;
    tile_kinds: NativeSlice<s32>;
    tile_names: NativeSlice<string>;
    eraser: string;
    count: s32;
}

export function PaletteTiles(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<PaletteTilesContext>,
    draw: (context: NativeRef<PaletteTilesContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}
