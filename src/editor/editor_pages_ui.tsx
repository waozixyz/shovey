import { ScrollResult } from "kryon/scroll";
import * as Editor from "./editor_view.zi";
import * as Edit from "./edit.zi";
import { SHARING_TITLE_MAX } from "./sharing.zi";
import { SHOVEY_AMMO } from "rules";
import {
  BoardEngineDirection,
  BoardLandscape,
  BoardLogicalIndex
} from "../orientation.zi";
import { TouchDirection } from "kryon/joystick";
import { SpriteFile } from "../shovey_board.zi";
import * as Home from "editor_home_ui";
import * as Level from "editor_levels_ui";
import * as Board from "editor_controls_ui";
import * as Collection from "editor_collections_ui";
import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ColorFromPacked } from "kryon/drawing_props";
import { ButtonEmphasis, ButtonTone } from "kryon/control_props";
import { ImageFit } from "kryon/image";
import { Wrap } from "kryon/text";
import { TextAlign } from "kryon/text_align";
import { TileMapCellAt } from "kryon/tile_map";
import * as Field from "kryon/text_field";
import * as Area from "kryon/text_area";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Press } from "kryon/tsx/press";
import { SwipeArea } from "kryon/tsx/joystick";
import { Text } from "kryon/tsx/text";
import { TextField } from "kryon/tsx/text_field";
import { ShoveyPalette } from "shovey_theme";
import { ShoveyDress } from "shovey_theme_ui";
import { ModernImage } from "../sprite_atlas.zi";
import { ScrollViewport } from "view_scopes";
import { CopyCString } from "std/c_string";
import { TextUntilNul } from "std/text_buffer";
import { EditorText as Local } from "./editor_view.zi";

function Caption(
  session: Session,
  key: u64,
  bounds: Rectangle,
  text: string,
  size: s32,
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

export function EditorField(
  session: Session,
  state: NativeRef<Field.State>,
  key: u64,
  bounds: Rectangle,
  label: string,
  placeholder: string,
  maxBytes: s32,
  input: Field.Input
): Field.BindingResult {
  return TextField({
    session: session,
    state: state,
    props: {
      key: key,
      bounds: bounds,
      label: label,
      placeholder: placeholder,
      focus_id: s32(key),
      max_bytes: maxBytes,
      max_codepoints: maxBytes,
      input: input
    }
  });
}

function IslandNotice(session: Session, bounds: Rectangle): void {
  let notice = nativeInit<Editor.EditorNoticeBuffer>({});
  if (
    !CopyCString(
      Editor.AppServiceHost("arcade.navigation", "island-notice"),
      nativeSlice(notice.bytes)
    ) ||
    nativeAt(notice.bytes, s32(0)) === u8(0)
  ) {
    return;
  }
  const palette = ShoveyPalette();
  <Box
    session={session}
    props={{
      key: u64(137),
      bounds: bounds,
      fill: ColorFromPacked(palette.base),
      border: ColorFromPacked(palette.border),
      radius: 12.0
    }}
  />;
  Caption(
    session,
    u64(138),
    bounds,
    TextUntilNul(nativeSlice(notice.bytes)),
    s32(14),
    true
  );
}

function HomePage(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32
): void {
  const island = Editor.AppSupportsHost("shovey.island.enabled");
  const owned = island && Editor.AppSupportsHost("shovey.island.owned");
  let unlock = nativeInit<Editor.EditorUnlockBuffer>({});
  let offer = nativeInit<Editor.EditorOfferBuffer>({});
  let notice = nativeInit<Editor.EditorNoticeBuffer>({});
  let locked = "";
  if (island) {
    if (!owned && !Editor.AppSupportsHost("shovey.island.shown")) {
      locked = Editor.EditorIslandUnlock(nativeSlice(unlock.bytes));
    }
    if (locked !== "") {
      CopyCString(
        Editor.AppServiceHost("arcade.navigation", "island-offer"),
        nativeSlice(offer.bytes)
      );
    }
    if (!owned) {
      CopyCString(
        Editor.AppServiceHost("arcade.navigation", "island-notice"),
        nativeSlice(notice.bytes)
      );
    }
  }
  const classic: Home.Edition = {
    name: Local("editor_classic"),
    wide: Editor.EDITOR_CLASSIC_WIDE,
    tall: Editor.EDITOR_CLASSIC_TALL,
    logo: Editor.EDITOR_CLASSIC_LOGO,
    locked: "",
    offer: ""
  };
  const islands: Home.Edition = {
    name: Local("editor_island"),
    wide: Editor.EDITOR_ISLAND_WIDE,
    tall: Editor.EDITOR_ISLAND_TALL,
    logo: Editor.EDITOR_ISLAND_LOGO,
    locked: locked,
    offer: TextUntilNul(nativeSlice(offer.bytes))
  };
  const action = Home.EditorHomeLayout(
    session,
    width,
    top,
    bottom,
    Local("editor_back"),
    Local("editor_new_level"),
    Local("editor_levels"),
    classic,
    islands,
    island,
    TextUntilNul(nativeSlice(notice.bytes))
  );
  if (action === s32(100)) {
    Editor.AppServiceHost("arcade.navigation", "back");
  }
  if (action === s32(110)) {
    Editor.EditorNewLevel();
  }
  if (action === s32(130)) {
    Editor.AppServiceHost("arcade.navigation", "island-editor");
  }
  if (action === s32(122)) {
    nativeSet(nativeRef(Editor.editor_levels_scroll), s32(0));
    nativeSet(nativeRef(Editor.editor_island_checked), -1000.0);
    nativeSet(nativeRef(Editor.editor_page), Editor.EDITOR_LEVELS);
  }
}

function LevelsPage(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32
): void {
  const catalog = Editor.EditorCatalog();
  const count = catalog.count;
  const navigation = Level.LevelNavigation(
    session,
    width,
    top,
    Local("editor_back"),
    Local("editor_your_levels"),
    Local("editor_publish")
  );
  if (navigation === s32(200)) {
    nativeSet(nativeRef(Editor.editor_page), Editor.EDITOR_HOME);
    return;
  }
  if (navigation === s32(202)) {
    Editor.EditorPublishOpen();
    return;
  }
  let columns = s32((width - 32.0) / 160.0);
  if (columns < s32(2)) {
    columns = s32(2);
  }
  const gap: float32 = 8.0;
  const cellWidth = (width - 32.0 - gap * float32(columns - s32(1))) / float32(columns);
  const customHeight: float32 = 64.0;
  const customRows = (count + columns - s32(1)) / columns;
  const island = Editor.AppSupportsHost("shovey.island.enabled");
  const owned = island && Editor.AppSupportsHost("shovey.island.owned");
  if (owned) {
    Editor.EditorIslandCount();
  }
  const newHeight: float32 = 56.0;
  const islandHeight = island ? 36.0 + customHeight + gap : float32(0);
  const content =
    newHeight + gap + 36.0 + float32(customRows) * (customHeight + gap) + islandHeight;
  const foot = bottom - 60.0;
  const footer = Level.LevelFooter(
    session,
    width,
    foot,
    Local("editor_explore"),
    Local("editor_export")
  );
  if (footer === s32(120)) {
    Editor.EditorExploreOpen();
    return;
  }
  if (footer === s32(121)) {
    Editor.EditorExportOpen();
    return;
  }
  let choose = false;
  let open = s32(-1);
  ScrollViewport(
    session,
    {
      key: u64(203),
      bounds: {
        x: 16.0,
        y: top + 56.0,
        width: width - 32.0,
        height: foot - top - 64.0
      },
      content_height: s32(content),
      scroll_offset: Editor.editor_levels_scroll
    },
    nativeRef(Editor.editor_levels_scroll),
    (scroll: ScrollResult): void => {
      let base = scroll.content;
      choose = Level.NewLevel(
        session,
        { x: base.x, y: base.y, width: base.width, height: newHeight },
        Local("editor_new_level")
      );
      base.y = base.y + newHeight + gap;
      Level.ClassicLevels(session, base, Local("editor_classic"));
      for (let index = s32(0); index < count; index += s32(1)) {
        const cell: Rectangle = {
          x: base.x + float32(index % columns) * (cellWidth + gap),
          y: base.y + 36.0 + float32(index / columns) * (customHeight + gap),
          width: cellWidth,
          height: customHeight
        };
        if (
          cell.y + cell.height < scroll.viewport.y ||
          cell.y > scroll.viewport.y + scroll.viewport.height
        ) {
          continue;
        }
        const summary = nativeRef(catalog.levels[index]);
        const proven = summary.proof !== Edit.EDIT_PROOF_NONE;
        let status = Local(
          !proven
            ? "editor_not_proven"
            : summary.completed
              ? "editor_completed"
              : "editor_proven"
        );
        if (summary.author_length > s32(0) && !summary.completed) {
          status = Editor.EditorSay(
            s32(1),
            "editor_by_author",
            s64(0),
            Edit.EditField(nativeSlice(summary.author), summary.author_length)
          );
        }
        if (
          Level.DraftLevel(
            session,
            cell,
            index,
            Editor.EditorLevelName(s32(0), summary),
            status,
            proven,
            summary.completed
          )
        ) {
          open = index;
        }
      }
      base.y = base.y + 36.0 + float32(customRows) * (customHeight + gap);
      if (island) {
        let unlock = nativeInit<Editor.EditorUnlockBuffer>({});
        const shown = owned || Editor.AppSupportsHost("shovey.island.shown");
        const detail = owned
          ? Editor.EditorSay(
              s32(2),
              "editor_custom_count",
              s64(Editor.editor_island_levels)
            )
          : shown
            ? ""
            : Editor.EditorIslandUnlock(nativeSlice(unlock.bytes));
        if (
          Level.IslandLevels(
            session,
            base,
            customHeight,
            Local("editor_island"),
            detail,
            shown
          )
        ) {
          Editor.AppServiceHost("arcade.navigation", "island-editor");
        }
      }
    }
  );
  if (Editor.editor_notice_until > Editor.editor_frame.now) {
    Level.LevelNotice(
      session,
      { x: 16.0, y: foot - 44.0, width: width - 32.0, height: 36.0 },
      Editor.editor_notice
    );
  } else if (island && !owned) {
    IslandNotice(session, {
      x: 16.0,
      y: foot - 60.0,
      width: width - 32.0,
      height: 52.0
    });
  }
  if (choose) {
    nativeSet(nativeRef(Editor.editor_page), Editor.EDITOR_HOME);
  } else if (open >= s32(0)) {
    Editor.EditorOpenCustom(open);
  }
}

function PieceImage(
  session: Session,
  key: u64,
  kind: s32,
  bounds: Rectangle,
  label: string
): void {
  const art = Editor.EditorPieceArt(kind);
  if (art.floor >= s32(0)) {
    ModernImage(session, {
      key: key,
      bounds: bounds,
      asset_path: SpriteFile(art.floor),
      alt_text: label,
      fit: ImageFit.ImageFitContain,
      smooth: true
    });
  }
  if (art.sprite >= s32(0)) {
    ModernImage(session, {
      key: key + u64(1),
      bounds: bounds,
      asset_path: SpriteFile(art.sprite),
      alt_text: label,
      fit: ImageFit.ImageFitContain,
      smooth: true
    });
  }
}

function Palette(session: Session, bounds: Rectangle, custom: boolean): void {
  let toolsHeight: float32 = custom ? 96.0 : 48.0;
  if (
    Button({
      session: session,
      props: {
        key: u64(310),
        id: s32(310),
        bounds: { x: bounds.x, y: bounds.y, width: 88.0, height: 40.0 },
        label: Local("editor_pick"),
        selected: Editor.editor_picking,
        fit_content: true,
        tone: ButtonTone.ButtonToneNeutral,
        emphasis: ButtonEmphasis.ButtonEmphasisSoft
      }
    })
  ) {
    nativeSet(nativeRef(Editor.editor_picking), !Editor.editor_picking);
  }
  const chosen = Editor.editor_piece;
  PieceImage(
    session,
    u64(311),
    chosen,
    { x: bounds.x + 96.0, y: bounds.y + 2.0, width: 36.0, height: 36.0 },
    Local(Edit.EditPieceName(chosen))
  );
  Caption(
    session,
    u64(313),
    { x: bounds.x + 140.0, y: bounds.y, width: bounds.width - 140.0, height: 40.0 },
    Local(Editor.editor_picking ? "editor_pick_hint" : Edit.EditPieceName(chosen)),
    s32(14)
  );
  if (custom) {
    if (
      Editor.EditorFieldDraw(
        nativeRef(Editor.editor_name),
        u64(314),
        { x: bounds.x, y: bounds.y + 48.0, width: bounds.width - 104.0, height: 40.0 },
        Local("editor_name"),
        Local("editor_name_hint"),
        Edit.EDIT_NAME
      ) ||
      !Editor.editor_name.state.focused
    ) {
      Editor.EditorSaveName();
    }
    if (
      Button({
        session: session,
        props: {
          key: u64(315),
          id: s32(315),
          bounds: {
            x: bounds.x + bounds.width - 96.0,
            y: bounds.y + 48.0,
            width: 96.0,
            height: 40.0
          },
          label: Local(
            Editor.editor_delete_armed ? "editor_delete_confirm" : "editor_delete"
          ),
          fit_content: true,
          tone: ButtonTone.ButtonToneDanger,
          emphasis: ButtonEmphasis.ButtonEmphasisSoft
        }
      })
    ) {
      Editor.EditorDelete();
    }
  }
  const tab = Editor.editor_palette_tab;
  const half = (bounds.width - 6.0) / 2.0;
  for (let side = s32(0); side <= s32(1); side += s32(1)) {
    const active = tab === side;
    if (
      Button({
        session: session,
        props: {
          key: u64(s32(317) + side),
          id: s32(317) + side,
          bounds: {
            x: bounds.x + float32(side) * (half + 6.0),
            y: bounds.y + toolsHeight,
            width: half,
            height: 36.0
          },
          label: Local(side === s32(0) ? "editor_tiles" : "editor_objects"),
          selected: active,
          tone: active ? ButtonTone.ButtonToneAccent : ButtonTone.ButtonToneNeutral,
          emphasis: active
            ? ButtonEmphasis.ButtonEmphasisFilled
            : ButtonEmphasis.ButtonEmphasisSoft
        }
      }) &&
      !active
    ) {
      nativeSet(nativeRef(Editor.editor_palette_tab), side);
      nativeSet(nativeRef(Editor.editor_palette_scroll), s32(0));
    }
  }
  toolsHeight += 42.0;
  const size: float32 = 48.0;
  const gap: float32 = 4.0;
  let columns = s32((bounds.width - 12.0 + gap) / (size + gap));
  if (columns < s32(1)) {
    columns = s32(1);
  }
  let shown = nativeInit<Editor.EditorPaletteIndices>({});
  let count = s32(0);
  for (
    let index = s32(0);
    index < Edit.EditPieceCount() && count < s32(128);
    index += s32(1)
  ) {
    if (
      Editor.EditorPieceIsTile(Edit.EditPieceKind(index)) ===
      (Editor.editor_palette_tab === s32(0))
    ) {
      nativeSet(shown.values, count, index);
      count += s32(1);
    }
  }
  const rows = (count + columns - s32(1)) / columns;
  let choice = s32(-1);
  ScrollViewport(
    session,
    {
      key: u64(316),
      bounds: {
        x: bounds.x,
        y: bounds.y + toolsHeight,
        width: bounds.width,
        height: bounds.height - toolsHeight
      },
      content_height: s32(float32(rows) * (size + gap)),
      scroll_offset: Editor.editor_palette_scroll
    },
    nativeRef(Editor.editor_palette_scroll),
    (scroll: ScrollResult): void => {
      for (let slot = s32(0); slot < count; slot += s32(1)) {
        const index = nativeAt(shown.values, slot);
        const cell: Rectangle = {
          x: scroll.content.x + float32(slot % columns) * (size + gap),
          y: scroll.content.y + float32(slot / columns) * (size + gap),
          width: size,
          height: size
        };
        if (
          cell.y + cell.height < scroll.viewport.y ||
          cell.y > scroll.viewport.y + scroll.viewport.height
        ) {
          continue;
        }
        const kind = Edit.EditPieceKind(index);
        const name = nativeAt(Editor.editor_piece_names, index);
        const id = s32(230000) + index * s32(4);
        if (
          Button({
            session: session,
            props: {
              key: u64(id),
              id: id,
              bounds: cell,
              label: name,
              icon_only: true,
              selected: kind === chosen && !Editor.editor_picking,
              icon_shape:
                kind === s32(0) ? "S2rr:M5 19H19M7 15L15 7L19 11L13 17H9Z" : "",
              emphasis: ButtonEmphasis.ButtonEmphasisSoft
            }
          })
        ) {
          choice = kind;
        }
        PieceImage(
          session,
          u64(id) + u64(1),
          kind,
          { x: cell.x + 6.0, y: cell.y + 6.0, width: size - 12.0, height: size - 12.0 },
          name
        );
      }
    }
  );
  if (choice >= s32(0)) {
    nativeSet(nativeRef(Editor.editor_piece), choice);
    nativeSet(nativeRef(Editor.editor_picking), false);
  }
}

function EditPage(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32
): void {
  const custom = Editor.EditorHasDraft();
  const undoAvailable = Editor.editor_history.count > s32(0);
  const toolbar = Board.EditToolbar(
    session,
    width,
    top,
    {
      back: Local("editor_back"),
      levels: Local("editor_levels"),
      title: Editor.EditorTitle(),
      undo: Local("editor_undo"),
      play: Local("editor_play")
    },
    undoAvailable
  );
  if (toolbar.navigation === s32(299)) {
    Editor.EditorExit();
    return;
  }
  if (toolbar.navigation === s32(300)) {
    nativeSet(nativeRef(Editor.editor_page), Editor.EDITOR_LEVELS);
    return;
  }
  const key = Editor.editor_key;
  if (
    toolbar.undo ||
    (!Editor.editor_name.state.focused &&
      (key === s32(90) || key === s32(259)) &&
      undoAvailable)
  ) {
    Editor.EditorUndo();
  }
  if (toolbar.play && Editor.EditorStartPlay()) {
    return;
  }
  const landscape = BoardLandscape(width, float32(Editor.editor_frame.height));
  const layout = Board.EditLayout(
    session,
    width,
    top,
    bottom,
    landscape,
    Editor.editor_notice_until > Editor.editor_frame.now
      ? Editor.editor_notice
      : Editor.EditorCheckText()
  );
  const grid = Editor.EditorBoard(
    nativeRef(Editor.editor_level.board),
    layout.board,
    u64(200000),
    landscape
  );
  const press = Press({
    session: session,
    props: {
      key: u64(305),
      id: s32(305),
      bounds: grid.board,
      label: Local("editor_board"),
      now: Editor.editor_frame.now,
      capture: true,
      hold_seconds: 3600.0
    }
  });
  if (press.down) {
    Editor.EditorPaintStroke(
      BoardLogicalIndex(TileMapCellAt(grid, press.x, press.y), landscape)
    );
  }
  if (press.released || !press.down) {
    Editor.EditorFinishStroke();
  }
  Palette(session, layout.palette, custom);
}

function PlayPage(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32
): void {
  const play = nativeRef(Editor.editor_play);
  const toolbar = Board.PlayToolbar(
    session,
    width,
    top,
    {
      edit: Local("editor_edit"),
      title: Local("editor_testing"),
      undo: Local("editor_undo"),
      restart: Local("editor_restart")
    },
    play.undo_count > s32(0)
  );
  const key = Editor.editor_key;
  if (toolbar.edit) {
    nativeSet(nativeRef(Editor.editor_page), Editor.EDITOR_EDIT);
    return;
  }
  if (toolbar.undo || key === s32(90) || key === s32(259)) {
    Edit.EditPlayUndo(play);
  }
  if (toolbar.restart || key === s32(82)) {
    Editor.EditorRestartPlay();
  }
  const won = Edit.EditPlayWon(play);
  const lost = Edit.EditPlayLost(play);
  let status = "";
  if (won) {
    status = Local(Editor.editor_open_id > s32(0) ? "editor_won_proof" : "editor_won");
  } else if (lost) {
    status = Local("editor_lost");
  } else if (Editor.EditorPlayReady()) {
    status = Local("editor_ready_classic");
  }
  const area = Board.PlayLayout(session, width, top, bottom, status, won, lost);
  const landscape = BoardLandscape(width, float32(Editor.editor_frame.height));
  let keyed = s32(-1);
  if (key === s32(263) || key === s32(65)) {
    keyed = s32(0);
  }
  if (key === s32(265) || key === s32(87)) {
    keyed = s32(1);
  }
  if (key === s32(262) || key === s32(68)) {
    keyed = s32(2);
  }
  if (key === s32(264) || key === s32(83)) {
    keyed = s32(3);
  }
  if (keyed >= s32(0)) {
    Editor.EditorAct(BoardEngineDirection(keyed, landscape));
  }
  if (key === s32(32)) {
    Editor.EditorAct(s32(-1));
  }
  Editor.EditorTickPlay();
  const grid = Editor.EditorPlayBoard(area, landscape);
  const disabled = won || lost;
  const gesture = SwipeArea({
    session: session,
    props: {
      key: u64(405),
      id: s32(405),
      bounds: grid.board,
      label: Local("editor_controls"),
      now: Editor.editor_frame.now,
      min_distance: grid.cell * 0.6,
      repeat_seconds: 0.16,
      secondary_tap: true,
      disabled: disabled
    }
  });
  let step = BoardEngineDirection(gesture.swiped, landscape);
  if (gesture.tapped || gesture.held) {
    const cell = BoardLogicalIndex(
      TileMapCellAt(grid, gesture.x, gesture.y),
      landscape
    );
    if (cell >= s32(0)) {
      const player = play.classic.player;
      step = TouchDirection(
        float32((cell % Edit.EDIT_WIDTH) - (player % Edit.EDIT_WIDTH)),
        float32(cell / Edit.EDIT_WIDTH - player / Edit.EDIT_WIDTH),
        1.0
      );
    }
  }
  if (
    !disabled &&
    (play.classic.powers & SHOVEY_AMMO) !== s32(0) &&
    Board.PlayThrow(session, width, bottom, Local("editor_throw"))
  ) {
    Editor.EditorAct(s32(-1));
  }
  if (step >= s32(0)) {
    Editor.EditorAct(step);
  }
}

function ExportPage(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32
): void {
  if (
    Collection.PageHeader(
      session,
      s32(500),
      width,
      top,
      Local("editor_back"),
      Local("editor_export")
    )
  ) {
    nativeSet(nativeRef(Editor.editor_page), Editor.EDITOR_LEVELS);
    return;
  }
  const length = Editor.editor_export_length;
  const copy = Collection.ExportCopy(
    session,
    width,
    top,
    Local("editor_copy"),
    length !== s32(0)
  );
  const note =
    Editor.editor_notice_until > Editor.editor_frame.now
      ? Editor.editor_notice
      : Editor.EditorSay(
          s32(0),
          Editor.editor_export_count === s32(0)
            ? "editor_export_none"
            : "editor_export_note",
          s64(Editor.editor_export_count)
        );
  Collection.PageStatus(session, u64(503), width, top, note);
  let input = nativeInit<Area.Input>({});
  // Copy selects everything through the same text area used for manual selection.
  if (copy || Editor.editor_export_copy) {
    nativeSet(nativeRef(Editor.editor_export_anchor), s32(0));
    nativeSet(nativeRef(Editor.editor_export_cursor), length);
    input.focus = true;
    input.copy = true;
    nativeSet(nativeRef(Editor.editor_export_copy), false);
    Editor.EditorNotice("editor_copied_text");
  }
  const area = Collection.ExportText(session, width, top, bottom, {
    value: Editor.EditorExportText(),
    label: Local("editor_export"),
    cursor: Editor.editor_export_cursor,
    anchor: Editor.editor_export_anchor,
    scroll_y: Editor.editor_export_scroll,
    focused: Editor.editor_export_focused || copy,
    input: input
  });
  nativeSet(nativeRef(Editor.editor_export_cursor), area.cursor);
  nativeSet(nativeRef(Editor.editor_export_anchor), area.anchor);
  nativeSet(nativeRef(Editor.editor_export_scroll), area.scroll_y);
  nativeSet(nativeRef(Editor.editor_export_focused), area.focused);
}

export function EditorPublishPage(width: float32, top: float32, bottom: float32): void {
  const session = Editor.editor_frame.session;
  if (
    Collection.PageHeader(
      session,
      s32(600),
      width,
      top,
      Local("editor_back"),
      Local("editor_publish")
    )
  ) {
    Editor.EditorCollectionKeep();
    nativeSet(nativeRef(Editor.editor_page), Editor.EDITOR_LEVELS);
    return;
  }
  Editor.EditorCollectionCheck();
  const busy = Editor.editor_share !== Editor.SHARE_IDLE;
  let status = Local("editor_publish_note");
  if (!Editor.editor_sharing) {
    status = Local("editor_share_unavailable");
  } else if (Editor.editor_share_status !== "") {
    status = Local(Editor.editor_share_status);
  }
  Collection.PageStatus(session, u64(602), width, top, status);
  const y = top + 100.0;
  if (Editor.editor_entity) {
    const at = Editor.EditorCollectionAt();
    const previous =
      at < s32(0) ? Editor.editor_collection_count - s32(1) : at - s32(1);
    const next = at < s32(0) ? s32(-1) : at + s32(1);
    const direction = Collection.CollectionArrows(
      session,
      width,
      y,
      !busy && previous >= s32(0),
      !busy && next >= s32(0) && next < Editor.editor_collection_count
    );
    if (direction !== s32(0)) {
      Editor.EditorCollectionGo(direction < s32(0) ? previous : next);
      return;
    }
  }
  if (
    Editor.EditorFieldDraw(
      nativeRef(Editor.editor_share_title),
      u64(603),
      Collection.CollectionTitle(width, y, Editor.editor_entity),
      Local("editor_collection_title"),
      Local("editor_collection_title"),
      SHARING_TITLE_MAX
    )
  ) {
    Editor.EditorCollectionKeep();
  }
  const choices: [string, string, string] = [
    Local("editor_public"),
    Local("editor_friends"),
    Local("editor_private")
  ];
  nativeSet(
    nativeRef(Editor.editor_share_visibility),
    Collection.Visibility(
      session,
      width,
      y + 48.0,
      nativeSlice(choices),
      Editor.editor_share_visibility,
      busy
    )
  );
  const published = Editor.editor_collection.publication_length > s32(0);
  const labels: Collection.PublicationLabels = {
    publish: Local(published ? "editor_publish_again" : "editor_publish_now"),
    unpublish: Local("editor_unpublish"),
    newCollection: Local("editor_new_collection"),
    deleteCollection: Local(
      Editor.editor_collection_armed ? "editor_delete_confirm" : "editor_delete"
    ),
    levels: Local("editor_publish_levels")
  };
  const input = Collection.PublicationActions(
    session,
    width,
    y + 96.0,
    bottom,
    labels,
    published,
    Editor.editor_sharing && !busy,
    Editor.editor_entity,
    busy,
    !busy &&
      Editor.EditorCollectionAt() >= s32(0) &&
      (!published || Editor.editor_sharing)
  );
  if (input.publish) {
    Editor.EditorPublish();
  }
  if (input.unpublish) {
    Editor.EditorUnpublish();
  }
  if (input.create) {
    Editor.EditorCollectionNew();
  }
  if (input.remove) {
    Editor.EditorCollectionDelete();
  }
  const catalog = Editor.EditorCatalog();
  let rows = s32(0);
  for (let at = s32(0); at < catalog.count; at += s32(1)) {
    if (nativeAt(catalog.levels, at).proof !== Edit.EDIT_PROOF_NONE) {
      rows += s32(1);
    }
  }
  ScrollViewport(
    session,
    {
      key: u64(613),
      bounds: input.list,
      content_height: rows * s32(52),
      scroll_offset: Editor.editor_list_scroll
    },
    nativeRef(Editor.editor_list_scroll),
    (scroll: ScrollResult): void => {
      let row = s32(0);
      for (let at = s32(0); at < catalog.count; at += s32(1)) {
        const summary = nativeRef(catalog.levels[at]);
        if (summary.proof === Edit.EDIT_PROOF_NONE) {
          continue;
        }
        const bounds: Rectangle = {
          x: scroll.content.x,
          y: scroll.content.y + float32(row * s32(52)),
          width: scroll.content.width,
          height: 46.0
        };
        row += s32(1);
        if (
          bounds.y + bounds.height < scroll.viewport.y ||
          bounds.y > scroll.viewport.y + scroll.viewport.height
        ) {
          continue;
        }
        if (
          Collection.PublicationLevel(
            session,
            at,
            bounds,
            Editor.EditorLevelName(s32(0), summary),
            nativeAt(Editor.editor_share_member, at),
            busy
          )
        ) {
          Editor.EditorCollectionToggle(at);
        }
      }
    }
  );
}

function ExplorePage(
  session: Session,
  width: float32,
  top: float32,
  bottom: float32
): void {
  if (
    Collection.PageHeader(
      session,
      s32(700),
      width,
      top,
      Local("editor_back"),
      Local("editor_explore")
    )
  ) {
    nativeSet(nativeRef(Editor.editor_page), Editor.EDITOR_LEVELS);
    return;
  }
  const busy = Editor.editor_share !== Editor.SHARE_IDLE;
  const refused =
    Editor.editor_verify_refused > s32(0)
      ? Editor.EditorSay(s32(1), "editor_refused", s64(Editor.editor_verify_refused))
      : "";
  let status = Local("editor_explore_note");
  if (!Editor.editor_sharing) {
    status = Local("editor_share_unavailable");
  } else if (Editor.editor_share === Editor.SHARE_VERIFY) {
    status = Editor.EditorSay(
      s32(0),
      "editor_verifying",
      s64(Editor.editor_verify_added)
    );
  } else if (
    Editor.editor_share_status === "editor_downloaded" ||
    Editor.editor_share_status === "editor_imported"
  ) {
    status = Editor.EditorSay(
      s32(0),
      Editor.editor_share_status,
      s64(Editor.editor_verify_added),
      refused
    );
  } else if (Editor.editor_share_status !== "") {
    status = Local(Editor.editor_share_status);
  }
  Collection.PageStatus(session, u64(702), width, top, status);
  let y = top + 100.0;
  const search = Editor.EditorFieldDraw(
    nativeRef(Editor.editor_share_query),
    u64(703),
    Collection.SearchField(width, y),
    Local("editor_search_label"),
    Local("editor_search_hint"),
    s32(80)
  );
  const canSearch = Editor.editor_sharing && !busy;
  if (
    Collection.Search(session, width, y, Local("editor_search"), canSearch) ||
    (search && canSearch)
  ) {
    Editor.EditorFind();
  }
  y += 52.0;
  let fetch = s32(-1);
  ScrollViewport(
    session,
    {
      key: u64(705),
      bounds: { x: 16.0, y: y, width: width - 32.0, height: bottom - y - 8.0 },
      content_height: Editor.editor_result_count * s32(64),
      scroll_offset: Editor.editor_list_scroll
    },
    nativeRef(Editor.editor_list_scroll),
    (scroll: ScrollResult): void => {
      for (let index = s32(0); index < Editor.editor_result_count; index += s32(1)) {
        const meta = nativeRef(Editor.editor_results[index]);
        const bounds: Rectangle = {
          x: scroll.content.x,
          y: scroll.content.y + float32(index * s32(64)),
          width: scroll.content.width,
          height: 58.0
        };
        if (
          bounds.y + bounds.height < scroll.viewport.y ||
          bounds.y > scroll.viewport.y + scroll.viewport.height
        ) {
          continue;
        }
        const detail = Editor.EditorSay(
          (index % s32(2)) + s32(2),
          "editor_result_detail",
          s64(meta.levels),
          TextUntilNul(nativeSlice(meta.alias))
        );
        if (
          Collection.ExploreResult(
            session,
            index,
            bounds,
            TextUntilNul(nativeSlice(meta.title)),
            detail,
            busy
          )
        ) {
          fetch = index;
        }
      }
    }
  );
  if (fetch >= s32(0)) {
    Editor.EditorFetch(fetch);
  }
}

export function EditorPages(): void {
  const frame = Editor.editor_frame;
  const width = float32(frame.width);
  const top = float32(frame.top);
  const bottom = float32(frame.height - frame.bottom);
  const session = frame.session;
  ShoveyDress(session, width, top, bottom);
  if (
    Editor.editor_key === s32(256) &&
    Editor.editor_page !== Editor.EDITOR_EDIT &&
    !Editor.editor_name.state.focused &&
    !Editor.editor_share_title.state.focused &&
    !Editor.editor_share_query.state.focused
  ) {
    Editor.EditorBack();
  }
  const page = Editor.editor_page;
  if (page === Editor.EDITOR_HOME) {
    HomePage(session, width, top, bottom);
  } else if (page === Editor.EDITOR_LEVELS) {
    LevelsPage(session, width, top, bottom);
  } else if (page === Editor.EDITOR_EDIT) {
    EditPage(session, width, top, bottom);
  } else if (page === Editor.EDITOR_PLAY) {
    PlayPage(session, width, top, bottom);
  } else if (page === Editor.EDITOR_EXPORT) {
    ExportPage(session, width, top, bottom);
  } else if (page === Editor.EDITOR_PUBLISH) {
    EditorPublishPage(width, top, bottom);
  } else {
    ExplorePage(session, width, top, bottom);
  }
  if (Editor.editor_save_failed) {
    Caption(
      session,
      u64(900),
      { x: 16.0, y: bottom - 26.0, width: width - 32.0, height: 22.0 },
      Local("editor_save_failed"),
      s32(13),
      true
    );
  }
}
