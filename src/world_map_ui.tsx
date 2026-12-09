import * as Map from "./world_map_view.zi";
import {
  WorldMapViewState,
  WorldMapViewProps,
  WorldMapSelection
} from "world_map_model";
import { WorldMapSceneCount } from "world_map_layout";
import { CarouselWheel } from "kryon/carousel";
import { SamplePointer } from "kryon/pointer_input";
import { ScrollResult } from "kryon/scroll";
import { Scroll } from "kryon/tsx/scroll";
import { Session } from "kryon/session";
import { Rectangle, Vector2 } from "kryon/geometry";
import { Color, ColorFromPacked } from "kryon/drawing_props";
import { Circle, Ring } from "kryon/tsx/shape";
import { Box } from "kryon/tsx/box";
import { Button } from "kryon/tsx/button";
import { SvgIcon } from "kryon/tsx/svg_icon";

import { ModernImage } from "sprite_atlas";
import { ImageFit } from "kryon/image";

export function Backdrop(session: Session, area: Rectangle): void {
  <Box
    session={session}
    props={{ key: u64(59999), bounds: area, fill: ColorFromPacked(u32(0x619d41ff)) }}
  />;
}

export function HighlightRing(
  session: Session,
  key: u64,
  center: Vector2,
  inner_radius: float32,
  outer_radius: float32,
  start_angle: float32,
  end_angle: float32,
  color: Color
): void {
  <Ring
    session={session}
    props={{
      key: key,
      center: center,
      inner_radius: inner_radius,
      outer_radius: outer_radius,
      start_angle: start_angle,
      end_angle: end_angle,
      color: color
    }}
  />;
}

export function NodeButton(
  session: Session,
  place: s32,
  bounds: Rectangle,
  label: string,
  status: string,
  available: boolean,
  focused: boolean
): boolean {
  const id = s32(33000) + place;
  return Button({
    session: session,
    props: {
      key: u64(id),
      id: id,
      bounds: bounds,
      label: label,
      detail: status,
      disabled: !available,
      invisible: true,
      icon_only: true,
      selected: focused,
      circle: true
    }
  });
}

export function NodeMarker(
  session: Session,
  place: s32,
  center: Vector2,
  radius: float32,
  available: boolean,
  completed: boolean,
  earned: s32,
  replay: boolean,
  focused: boolean
): void {
  <Circle
    session={session}
    props={{
      key: u64(s32(900000) + place),
      center: center,
      radius: radius,
      fill: ColorFromPacked(u32(0x304c2eff))
    }}
  />;
  <Circle
    session={session}
    props={{
      key: u64(s32(920000) + place),
      center: center,
      radius: 23.5,
      fill: ColorFromPacked(
        completed ? u32(0xf7df81ff) : available ? u32(0x75deafff) : u32(0x4f5b67ff)
      )
    }}
  />;
  if (completed) {
    // Older completion records carry a completion star without a performance rating.
    const count = earned > s32(0) ? s32(3) : s32(1);
    const width = earned > s32(0) ? float32(60) : float32(28);
    <Box
      session={session}
      props={{
        key: u64(s32(940000) + place),
        radius: 10.0,
        bounds: {
          x: center.x - width * 0.5,
          y: center.y + 24.0,
          width: width,
          height: 24.0
        },
        fill: ColorFromPacked(u32(0x183b28eb))
      }}
    />;
    for (let star = s32(0); star < count; star += s32(1)) {
      <SvgIcon
        session={session}
        props={{
          bounds: {
            x: center.x + (count === s32(1) ? -7.5 : -24.0 + float32(star) * 17.0),
            y: center.y + 27.0,
            width: 15.0,
            height: 17.0
          },
          shape: "F:M12 2L15 8L22 9L17 14L18 21L12 18L6 21L7 14L2 9L9 8Z",
          color: ColorFromPacked(
            earned === s32(0) || star < earned ? u32(0xffe048ff) : u32(0x404836ff)
          )
        }}
      />;
    }
  }
  if (!available) {
    <SvgIcon
      session={session}
      props={{
        bounds: { x: center.x - 6.0, y: center.y - 6.0, width: 12.0, height: 12.0 },
        shape: "S2rr:M6 10H18V21H6ZM8 10V6L10 4H14L16 6V10",
        color: ColorFromPacked(u32(0xc8d0a2ff))
      }}
    />;
  }
  if (replay) {
    const offset = focused ? float32(18.5) : float32(14);
    <Circle
      session={session}
      props={{
        key: u64(s32(43000) + place),
        center: { x: center.x + offset, y: center.y - offset },
        radius: focused ? float32(3.5) : float32(3),
        fill: ColorFromPacked(u32(0xffe296ff))
      }}
    />;
  }
}

export function Avatar(session: Session, center: Vector2, bounds: Rectangle): void {
  const shadow: Vector2 = { x: center.x, y: center.y + 4.5 };
  <Circle
    session={session}
    props={{
      key: u64(66003),
      center: shadow,
      radius: 19.5,
      fill: ColorFromPacked(u32(0x283c1e3c))
    }}
  />;
  <Circle
    session={session}
    props={{
      key: u64(66004),
      center: shadow,
      radius: 17.0,
      fill: ColorFromPacked(u32(0x283c1e54))
    }}
  />;
  ModernImage(session, {
    key: u64(64999),
    bounds: bounds,
    asset_path: "assets/shovey/world-map/shovey-avatar.png",
    alt_text: "Shovey",
    fit: ImageFit.ImageFitContain,
    smooth: true
  });
}

export function SceneArtwork(
  session: Session,
  section: s32,
  bounds: Rectangle,
  path: string
): void {
  ModernImage(session, {
    key: u64(s32(60001) + section),
    bounds: bounds,
    asset_path: path,
    fit: ImageFit.ImageFitStretch,
    smooth: true
  });
}

function CurrentHighlight(session: Session, center: Vector2): void {
  HighlightRing(
    session,
    u64(66001),
    center,
    28.5,
    Map.WorldMapViewHighlightRadius,
    0.0,
    360.0,
    { r: u8(255), g: u8(222), b: u8(110), a: u8(72) }
  );
  HighlightRing(session, u64(66002), center, 25.5, 28.5, 0.0, 360.0, {
    r: u8(244),
    g: u8(196),
    b: u8(58),
    a: u8(255)
  });
}

export function Frame(
  session: Session,
  bounds: Rectangle,
  state: NativeRef<WorldMapViewState>,
  options: WorldMapViewProps
): WorldMapSelection {
  let shown = nativeInit<Map.WorldMapVisibility>({});
  for (
    let place = s32(1);
    place <= s32(options.visible.count) && place <= s32(1003);
    place += s32(1)
  ) {
    nativeSet(shown.places, place - s32(1), Map.WorldMapViewBrowsable(options, place));
  }
  let props = options;
  props.visible = nativeSlice(shown.places);
  Map.WorldMapViewUpdateFraming(state, props, bounds);
  const width = state.world_width;
  const camera = Map.WorldMapViewCameraViewport(props, bounds);
  const pointer = SamplePointer();
  const inside =
    pointer.x >= bounds.x &&
    pointer.x < bounds.x + bounds.width &&
    pointer.y >= bounds.y &&
    pointer.y < bounds.y + camera.height;
  if (pointer.pressed && inside) {
    Map.WorldMapViewPress(state, { x: pointer.x, y: pointer.y });
  }
  const view = Map.WorldMapViewPrepareCamera(
    state,
    props,
    bounds,
    camera,
    width,
    pointer
  );
  const wheel = CarouselWheel(session, bounds);
  if (!pointer.down && wheel !== float32(0)) {
    Map.WorldMapViewScrollCamera(
      state,
      props,
      bounds,
      camera,
      width,
      view,
      wheel,
      pointer.x
    );
  }
  let result = view.result;
  const clip = Scroll({
    session: session,
    props: {
      key: u64(20105),
      bounds: bounds,
      manual_scroll: true,
      content_width: s32(bounds.width),
      content_height: s32(bounds.height),
      input: { enabled: true, disabled: true }
    },
    children: (scroll: ScrollResult): void => {
      const origin: Vector2 = {
        x: bounds.x - float32(state.scroll_x),
        y: bounds.y - float32(state.scroll_offset)
      };
      const routeClick =
        pointer.released && state.pointer_drag && !state.pointer_moving && inside;
      if (routeClick) {
        const place = Map.WorldMapViewPointerPlace(props, width, origin, {
          x: pointer.x,
          y: pointer.y
        });
        if (place > s32(0)) {
          result = Map.WorldMapViewClick(state, props, place);
        }
      }
      Backdrop(session, scroll.viewport);
      for (let section = s32(0); section < WorldMapSceneCount; section += s32(1)) {
        const art = Map.WorldMapViewSection(origin, width, props.landscape, section);
        if (Map.WorldMapViewIntersects(art.bounds, scroll.viewport, 0.0)) {
          SceneArtwork(session, section, art.bounds, art.path);
        }
      }
      // Neighbouring circles paint over the highlighted node's glow.
      let focusedCenter: Vector2 = { x: 0.0, y: 0.0 };
      let focusedShown = false;
      if (Map.WorldMapViewBrowsable(props, state.focused)) {
        const point = Map.WorldMapViewPositionFor(state.focused, width, props);
        if (point.x >= 0.0) {
          focusedCenter = { x: origin.x + point.x, y: origin.y + point.y };
          focusedShown = true;
          CurrentHighlight(session, focusedCenter);
        }
      }
      let labels = nativeInit<Map.WorldMapLabels>({});
      for (let place = s32(1); place <= s32(props.visible.count); place += s32(1)) {
        if (!Map.WorldMapViewFlag(props.visible, place)) {
          continue;
        }
        const point = Map.WorldMapViewPositionFor(place, width, props);
        if (point.x < 0.0) {
          continue;
        }
        const center: Vector2 = { x: origin.x + point.x, y: origin.y + point.y };
        const node = Map.WorldMapViewTargetBounds(center);
        if (!Map.WorldMapViewIntersects(node, scroll.viewport, 64.0)) {
          continue;
        }
        const available = Map.WorldMapViewFlag(props.available, place);
        const completed = Map.WorldMapViewFlag(props.completed, place);
        const label = Map.WorldMapViewDisplayName(
          place,
          props,
          nativeSlice(labels.places[place - s32(1)].bytes)
        );
        const status = !available
          ? props.locked_label
          : completed
            ? props.completed_label
            : props.available_label;
        if (
          NodeButton(
            session,
            place,
            node,
            label,
            props.focus_only ? "" : status,
            available,
            place === state.focused
          )
        ) {
          if (!state.pointer_moving && !routeClick) {
            result = Map.WorldMapViewClick(state, props, place);
          }
        }
        NodeMarker(
          session,
          place,
          center,
          Map.WorldMapViewCircleRadius,
          available,
          completed,
          Map.WorldMapViewStars(props, place),
          Map.WorldMapViewFlag(props.replay, place),
          place === state.focused
        );
      }
      if (focusedShown) {
        Avatar(session, focusedCenter, Map.WorldMapViewAvatarBounds(focusedCenter));
      }
    }
  });
  if (clip.opened && (pointer.released || !pointer.down)) {
    Map.WorldMapViewEndDrag(state);
  }
  return result;
}
