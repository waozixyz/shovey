import * as Editor from "./editor.zi";
import * as Campaign from "campaign_editor_ui";
import { Session } from "kryon/session";
import { Rectangle } from "kryon/geometry";
import { ColorFromPacked } from "kryon/drawing_props";
import {
  ButtonEmphasis,
  ButtonTone,
  IconPlacement,
  StyleField
} from "kryon/control_props";
import { ImageFit } from "kryon/image";
import { TextAlign } from "kryon/text_align";
import { Wrap } from "kryon/text";
import { Option } from "kryon/dropdown";
import { ScrollResult } from "kryon/scroll";
import {
  ActiveStyleRules,
  InstallStyleRules,
  StyleDefaultSelector,
  StyleKindButton,
  StyleRule
} from "kryon/style_sheet";
import { WidgetPaletteUse } from "kryon/widget_palette";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { Dropdown } from "kryon/tsx/dropdown";
import { Text } from "kryon/tsx/text";
import { ScrollViewport } from "view_scopes";
import { Frame as WorldMap } from "world_map_ui";
import { BoardEngineDirection } from "orientation";
import { SHOVEY_HEIGHT, SHOVEY_WIDTH, ShoveyDecoration, ShoveyTerrain } from "rules";
import { SPRITE_PLAYER } from "shovey_board";
import { SHOVEY_SLATE, ShoveyPalette } from "shovey_theme";
import { MonotonicMilliseconds } from "std/timer_linux";

export function InstallPalette(session: Session): void {
  WidgetPaletteUse(session, ShoveyPalette());
  let rules = ActiveStyleRules();
  let selector = StyleDefaultSelector();
  selector.kind = StyleKindButton();
  selector.class_name = s32(9001);
  const icons = nativeInit<StyleRule>({
    selector: selector,
    order: rules.count,
    style: {
      fields:
        u32(StyleField.StyleIconSize) |
        u32(StyleField.StyleFontSize) |
        u32(StyleField.StylePaddingX) |
        u32(StyleField.StylePaddingY) |
        u32(StyleField.StyleGap),
      icon_size: 64.0,
      font_size: 12.0,
      padding_x: 4.0,
      padding_y: 4.0,
      gap: 3.0
    }
  });
  nativeSet(rules.items, rules.count, icons);
  rules.count = rules.count + s32(1);
  InstallStyleRules(rules);
}

function Caption(
  session: Session,
  key: u64,
  bounds: Rectangle,
  label: string,
  size: s32
): void {
  <Text
    session={session}
    props={{
      key: key,
      bounds: bounds,
      text: label,
      size: size,
      wrap: Wrap.TextWrapAuto,
      align: TextAlign.TextAlignStart,
      vertical_align: TextAlign.TextAlignCenter
    }}
  />;
}

function Control(
  session: Session,
  id: s32,
  bounds: Rectangle,
  label: string,
  selected: boolean = false
): boolean {
  return Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      selected: selected,
      fit_content: true,
      image: { fit: ImageFit.ImageFitContain },
      tone: selected ? ButtonTone.ButtonToneAccent : ButtonTone.ButtonToneNeutral,
      emphasis: ButtonEmphasis.ButtonEmphasisFilled
    }
  });
}

function SelectorScreen(session: Session, area: Rectangle): void {
  const legendHeight: float32 = 28.0;
  if (
    Editor.IslandEditorAvailable() &&
    Control(
      session,
      s32(62),
      {
        x: area.x + area.width - 300.0,
        y: area.y,
        width: 96.0,
        height: legendHeight - 4.0
      },
      "Island"
    )
  ) {
    Editor.OpenIslandEditor();
  }
  if (
    Control(
      session,
      s32(60),
      {
        x: area.x + area.width - 200.0,
        y: area.y,
        width: 96.0,
        height: legendHeight - 4.0
      },
      "Map",
      Editor.selector_map
    )
  ) {
    nativeSet(nativeRef(Editor.selector_map), true);
  }
  if (
    Control(
      session,
      s32(61),
      {
        x: area.x + area.width - 100.0,
        y: area.y,
        width: 96.0,
        height: legendHeight - 4.0
      },
      "Levels",
      !Editor.selector_map
    )
  ) {
    nativeSet(nativeRef(Editor.selector_map), false);
  }
  if (Editor.selector_map) {
    const mapArea: Rectangle = {
      x: area.x,
      y: area.y + legendHeight,
      width: area.width,
      height: area.height - legendHeight
    };
    for (let index = s32(0); index < Editor.ALL_PLACES; index += s32(1)) {
      nativeSet(Editor.selector_authored, index, true);
    }
    const view = nativeRef(Editor.selector_view);
    if (Editor.selector_focus_pending) {
      view.focused = Editor.selector_focus;
      view.reveal = true;
      nativeSet(nativeRef(Editor.selector_focus_pending), false);
    }
    const selection = WorldMap(session, mapArea, view, {
      visible: nativeSlice(Editor.selector_authored),
      available: nativeSlice(Editor.selector_authored),
      focus_only: true,
      landscape: mapArea.width >= mapArea.height,
      key_pressed: Editor.selector_navigation_key,
      now: float64(MonotonicMilliseconds()) / 1000.0,
      available_label: "Edit",
      completed_label: "Edit",
      locked_label: ""
    });
    if (
      selection.focused > s32(0) &&
      selection.focused <= Editor.ALL_PLACES &&
      selection.focused !== Editor.selector_focus
    ) {
      Editor.SelectorFocus(selection.focused);
    }
    if (
      Control(
        session,
        s32(63),
        {
          x: mapArea.x + 12.0,
          y: mapArea.y + mapArea.height - 56.0,
          width: 96.0,
          height: 40.0
        },
        "Edit"
      )
    ) {
      Editor.SelectorEdit();
    }
    return;
  }
  const columns = Editor.SELECTOR_COLUMNS;
  const rows = (Editor.ALL_PLACES + columns - s32(1)) / columns;
  const gap: float32 = 4.0;
  const cellWidth = (area.width - gap * float32(columns - s32(1))) / float32(columns);
  const cellHeight =
    (area.height - legendHeight - gap * float32(rows - s32(1))) / float32(rows);
  Caption(
    session,
    u64(15),
    { x: area.x, y: area.y, width: area.width - 310.0, height: legendHeight },
    Editor.server_configured && !Editor.server_verified
      ? "Server unverified."
      : "Purple: synced. Pink: changed.",
    s32(14)
  );
  for (let slot = s32(1); slot <= Editor.ALL_PLACES; slot += s32(1)) {
    const place = Editor.SelectorPlace(slot);
    const index = slot - s32(1);
    const bounds: Rectangle = {
      x: area.x + float32(index % columns) * (cellWidth + gap),
      y: area.y + legendHeight + float32(index / columns) * (cellHeight + gap),
      width: cellWidth,
      height: cellHeight
    };
    <Box
      session={session}
      props={{
        key: u64(s32(74000) + place),
        bounds: bounds,
        fill: Editor.LevelCardColor(place),
        border: ColorFromPacked(
          place === Editor.current ? u32(0x1e1e1eff) : u32(0x00000028)
        ),
        radius: 5.0
      }}
    />;
    const id = s32(3000) + place;
    if (
      Button({
        session: session,
        props: {
          key: u64(id),
          id: id,
          bounds: bounds,
          label: Editor.SelectorLabel(slot, place),
          tone: ButtonTone.ButtonToneNeutral,
          emphasis: ButtonEmphasis.ButtonEmphasisGhost
        }
      })
    ) {
      nativeSet(nativeRef(Editor.selector_pick), place);
    }
  }
}

function Palette(session: Session, area: Rectangle): void {
  for (let tab = s32(0); tab <= s32(1); tab += s32(1)) {
    if (
      Control(
        session,
        s32(69000) + tab,
        { x: area.x + float32(tab) * 120.0, y: area.y, width: 116.0, height: 36.0 },
        tab === s32(0) ? "Tiles" : "Objects",
        Editor.palette_tab === tab
      )
    ) {
      nativeSet(nativeRef(Editor.palette_tab), tab);
      nativeSet(nativeRef(Editor.selected), tab === s32(0) ? s32(256) : s32(0));
    }
  }
  const tileKinds: [
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32,
    s32
  ] = [
    s32(0),
    s32(103),
    s32(99),
    s32(100),
    s32(101),
    s32(102),
    s32(77),
    s32(162),
    s32(163),
    s32(78),
    s32(60),
    s32(61),
    s32(70),
    s32(64),
    s32(65),
    s32(166),
    s32(4),
    s32(5),
    s32(6),
    s32(47),
    s32(48),
    s32(49),
    s32(12),
    s32(14),
    s32(95),
    s32(127),
    s32(96),
    s32(128),
    s32(97),
    s32(129),
    s32(98),
    s32(130),
    s32(164)
  ];
  const tileNames: [
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string,
    string
  ] = [
    "Stone floor",
    "Mossy floor",
    "Slate floor",
    "Brick floor",
    "Sandstone floor",
    "Timber floor",
    "Grass",
    "Forest floor",
    "Cave floor",
    "Sand",
    "Checker",
    "Stripes",
    "Ice",
    "Water",
    "Abyss",
    "Lava",
    "Red pit",
    "Blue pit",
    "Green pit",
    "Cyan pit",
    "Purple pit",
    "Yellow pit",
    "Stone wall",
    "Mossy stone",
    "Slate wall",
    "Mossy slate",
    "Brick wall",
    "Mossy brick",
    "Sandstone wall",
    "Mossy sand",
    "Timber wall",
    "Mossy timber",
    "Cave wall"
  ];
  const tab = Editor.palette_tab;
  const tiles = tab === s32(0);
  const count = tiles ? s32(33) : Editor.PALETTE;
  const kinds = tiles ? nativeSlice(tileKinds) : nativeSlice(Editor.palette_kinds);
  const names = tiles ? nativeSlice(tileNames) : nativeSlice(Editor.palette_names);
  let visible = s32(0);
  for (let index = s32(0); index < count; index += s32(1)) {
    const kind = nativeAt(kinds, index);
    if (!tiles && kind !== s32(0) && (ShoveyTerrain(kind) || kind === s32(62))) {
      continue;
    }
    if (tiles && kind === s32(12)) {
      visible = ((visible + s32(2)) / s32(3)) * s32(3);
    }
    visible += s32(1);
  }
  const offset = nativeRef(Editor.palette_scroll[tab]);
  const cellWidth = (area.width - 16.0) / 3.0;
  ScrollViewport(
    session,
    {
      key: u64(69500),
      bounds: {
        x: area.x,
        y: area.y + 44.0,
        width: area.width,
        height: area.height - 44.0
      },
      content_height: ((visible + s32(2)) / s32(3)) * s32(96),
      keep_scrollbar: true,
      scroll_offset: nativeAt(Editor.palette_scroll, tab)
    },
    offset,
    (scroll: ScrollResult): void => {
      let cell = s32(0);
      for (let index = s32(0); index < count; index += s32(1)) {
        const kind = nativeAt(kinds, index);
        if (!tiles && kind !== s32(0) && (ShoveyTerrain(kind) || kind === s32(62))) {
          continue;
        }
        if (tiles && kind === s32(12)) {
          cell = ((cell + s32(2)) / s32(3)) * s32(3);
        }
        const bounds: Rectangle = {
          x: scroll.content.x + float32(cell % s32(3)) * cellWidth,
          y: scroll.content.y + float32(cell / s32(3)) * 96.0,
          width: cellWidth - 4.0,
          height: 92.0
        };
        cell += s32(1);
        if (
          bounds.y + bounds.height < scroll.viewport.y ||
          bounds.y > scroll.viewport.y + scroll.viewport.height
        ) {
          continue;
        }
        const eraser = !tiles && kind === s32(0);
        const label = eraser
          ? "Erase object"
          : !tiles && kind === s32(71)
            ? "Crack"
            : nativeAt(names, index);
        const brush =
          kind +
          (tiles
            ? s32(256)
            : kind !== s32(0) && ShoveyDecoration(kind)
              ? s32(512)
              : s32(0));
        const sprite =
          kind === s32(10)
            ? SPRITE_PLAYER + BoardEngineDirection(s32(1), Editor.boards_landscape)
            : Editor.PrivateSprite(kind);
        const id = s32(70000) + index;
        const selected = Editor.selected === brush;
        if (
          Button({
            session: session,
            props: {
              key: u64(id),
              id: id,
              class_name: s32(9001),
              bounds: bounds,
              label: label,
              selected: selected,
              fit_content: true,
              icon_shape: eraser ? "S2rr:M5 19H19M7 15L15 7L19 11L13 17H9Z" : "",
              image: {
                asset_path: eraser ? "" : nativeAt(Editor.OurTiles(), sprite),
                fit: ImageFit.ImageFitContain
              },
              icon_placement: IconPlacement.IconPlacementAbove,
              tone: selected
                ? ButtonTone.ButtonToneAccent
                : ButtonTone.ButtonToneNeutral,
              emphasis: ButtonEmphasis.ButtonEmphasisFilled
            }
          })
        ) {
          nativeSet(nativeRef(Editor.selected), brush);
        }
      }
    }
  );
}

function GLMMenu(session: Session): void {
  const options: [Option, Option, Option] = [
    nativeInit<Option>({ label: "Modify" }),
    nativeInit<Option>({ label: "Redesign" }),
    nativeInit<Option>({ label: "Prettify" })
  ];
  const choice = Dropdown({
    session: session,
    props: {
      key: u64(18),
      id: s32(18),
      bounds: { x: 180.0, y: 51.0, width: 122.0, height: 30.0 },
      placeholder: "GLM",
      selected_index: s32(-1),
      disabled:
        Editor.playing || Editor.glm_busy || Editor.current === Editor.CHEST_PLACE
    },
    options: nativeSlice(options)
  });
  nativeSet(nativeRef(Editor.glm_menu_open), choice.open);
  if (choice.changed) {
    Editor.ModifyGLM(false, choice.selected_index);
  }
}

export function Backdrop(session: Session, viewport: Rectangle): void {
  <Box
    session={session}
    props={{
      key: u64(19990),
      bounds: viewport,
      fill: ColorFromPacked(u32(SHOVEY_SLATE))
    }}
  />;
}

export function Screen(
  session: Session,
  viewport: Rectangle,
  now: s64,
  modifiers: s32
): void {
  const width = viewport.width;
  const height = viewport.height;
  if (Campaign.LevelSelectorButton(session, Editor.ScreenTitle())) {
    Editor.ToggleSelector();
  }
  if (!Editor.selector_open) {
    const action = Campaign.EditingToolbar(
      session,
      Editor.playing,
      Editor.boards_landscape
    );
    if (action === s32(2)) {
      Editor.Open(Editor.AdjacentPlace(Editor.current, s32(-1)));
    } else if (action === s32(3)) {
      Editor.Open(Editor.AdjacentPlace(Editor.current, s32(1)));
    } else if (action === s32(4)) {
      if (Editor.playing) {
        Editor.StopPlay();
      } else {
        Editor.StartPlay();
      }
    } else if (action === s32(5)) {
      Editor.StartCheck();
    } else if (action === s32(6)) {
      Editor.StartWatch();
    } else if (action === s32(7)) {
      if (Editor.playing) {
        Editor.PlayUndo();
      } else {
        Editor.UndoEdit();
      }
    } else if (action === s32(8)) {
      Editor.StartSave();
    } else if (action === s32(13)) {
      Editor.Open(Editor.NextWaiting());
    } else if (action === s32(14)) {
      Editor.RotateBoards();
    }
    const difference = Editor.ScreenDiffLabel();
    const update = Editor.NeedsUpdate(Editor.current);
    const review = Campaign.ReviewToolbar(session, {
      update: update,
      approved: Editor.Approved(Editor.current),
      canPublish: update ? Editor.UpdateAvailable() : Editor.ApprovalAvailable(),
      diff: difference,
      diffOpen: Editor.diff_open,
      canDiff:
        !Editor.playing &&
        Editor.server_verified &&
        nativeAt(Editor.published_places, Editor.current - s32(1)),
      needsRepair: Editor.NeedsRepair(),
      repairing: Editor.glm_busy && Editor.glm_repair,
      canRepair: !Editor.playing && !Editor.glm_busy
    });
    if (review === s32(16) && !Editor.playing) {
      Editor.RedoEdit();
    } else if (review === s32(17) && !Editor.playing) {
      Editor.ResetEdit();
    } else if (review === s32(19)) {
      if (update) {
        Editor.UpdateEdit();
      } else {
        Editor.ApproveEdit();
      }
    } else if (review === s32(20)) {
      nativeSet(nativeRef(Editor.diff_open), !Editor.diff_open);
    } else if (review === s32(21)) {
      Editor.ModifyGLM(true);
    }
  }
  if (
    Campaign.UpdateAllButton(
      session,
      Editor.selector_open,
      Editor.server_configured && !Editor.playing && !Editor.glm_busy
    )
  ) {
    Editor.UpdateAll();
  }
  if (!Editor.selector_open) {
    if (Campaign.CancelApprovalButton(session, Editor.CancelAvailable())) {
      Editor.RunAction("cancel");
      Editor.ActionMessage("Approval cancelled");
    }
    Campaign.Solution(session, Editor.SolutionColor(), Editor.SolutionText());
  }
  {
    let status = Editor.StatusText(false);
    const publication = Editor.PublicationText();
    if (!Editor.playing && publication !== "") {
      status = publication;
    }
    if (Editor.selector_open) {
      status = Editor.ScreenPublishMessage();
    }
    if (Editor.glm_busy || Editor.action_message_length > s32(0)) {
      status = Editor.ScreenActionMessage();
    }
    if (Editor.level_update_pending) {
      status = "New version ready · Edit to view";
    }
    Campaign.Status(session, width, Editor.selector_open, status);
  }
  if (Editor.selector_open) {
    SelectorScreen(session, {
      x: 8.0,
      y: 88.0,
      width: width - 16.0,
      height: height - 96.0
    });
    return;
  }
  const paletteWidth: float32 = 360.0;
  const boards: Rectangle = {
    x: 8.0,
    y: 84.0,
    width: width - paletteWidth - 24.0,
    height: height - 84.0 - 8.0
  };
  let editTop = boards.y;
  let editHeight = boards.height - 26.0;
  if (Editor.ServerBoardVisible()) {
    const half = (boards.height - 28.0) / 2.0;
    editTop = boards.y + half + 28.0;
    editHeight = half - 26.0;
    Caption(
      session,
      u64(11),
      { x: boards.x, y: boards.y, width: boards.width, height: 24.0 },
      "Server version",
      s32(15)
    );
    Editor.DrawServerBoard({
      x: boards.x,
      y: boards.y + 26.0,
      width: boards.width,
      height: half - 26.0
    });
  }
  Caption(
    session,
    u64(12),
    { x: boards.x, y: editTop, width: boards.width, height: 24.0 },
    Editor.playing
      ? "New level: playing"
      : Editor.diff_open
        ? "Your version"
        : "New level: editing",
    s32(15)
  );
  const area: Rectangle = {
    x: boards.x,
    y: editTop + 26.0,
    width: boards.width,
    height: editHeight
  };
  if (Editor.playing) {
    const aspect = Editor.boards_landscape
      ? float32(SHOVEY_HEIGHT) / float32(SHOVEY_WIDTH)
      : float32(SHOVEY_WIDTH) / float32(SHOVEY_HEIGHT);
    let playWidth = area.width;
    let playHeight = playWidth / aspect;
    if (playHeight > area.height) {
      playHeight = area.height;
      playWidth = playHeight * aspect;
    }
    Editor.DrawPlayBoard(
      {
        x: area.x + (area.width - playWidth) / 2.0,
        y: area.y + (area.height - playHeight) / 2.0,
        width: playWidth,
        height: playHeight
      },
      now
    );
  } else {
    Editor.DrawEditBoard(area, modifiers);
  }
  Palette(session, {
    x: width - paletteWidth - 8.0,
    y: 88.0,
    width: paletteWidth,
    height: height - 88.0 - 8.0
  });
  GLMMenu(session);
}
