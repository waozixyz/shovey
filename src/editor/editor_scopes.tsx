import { Session } from "kryon/session";
import * as ScrollModel from "kryon/scroll";
import { EditCatalog } from "edit";
import { ScrollViewport } from "view_scopes";

export interface EditorLevelRowsContext {
    catalog: NativeRef<EditCatalog>;
    columns: s32;
    custom_rows: s32;
    new_height: float32;
    gap: float32;
    custom_height: float32;
    cell_width: float32;
    island: boolean;
    owned: boolean;
    choose: boolean;
    open_custom: s32;
}

export function EditorLevelRows(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<EditorLevelRowsContext>,
    draw: (context: NativeRef<EditorLevelRowsContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}

export interface EditorPaletteRowsContext {
    columns: s32;
    count: s32;
    chosen: s32;
    size: float32;
    gap: float32;
    shown: NativeSlice<s32>;
    choose: s32;
}

export function EditorPaletteRows(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<EditorPaletteRowsContext>,
    draw: (context: NativeRef<EditorPaletteRowsContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}

export interface EditorShareRowsContext {
    catalog: NativeRef<EditCatalog>;
    busy: boolean;
}

export function EditorShareRows(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<EditorShareRowsContext>,
    draw: (context: NativeRef<EditorShareRowsContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}

export interface EditorExploreRowsContext {
    busy: boolean;
    fetch: s32;
}

export function EditorExploreRows(session: Session, props: ScrollModel.Props, offset: NativeRef<s32>,
    context: NativeRef<EditorExploreRowsContext>,
    draw: (context: NativeRef<EditorExploreRowsContext>, view: ScrollModel.ScrollResult) => void): void {
    ScrollViewport(session, props, offset, (view: ScrollModel.ScrollResult): void => { draw(context, view); });
}
