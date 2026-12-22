import { inflateSync } from "node:zlib";

/** Decode a browser screenshot (8-bit RGB or RGBA, not interlaced). */
export function decodePng(bytes) {
  let at = 8,
    width = 0,
    height = 0,
    channels = 0;
  const parts = [];
  while (at < bytes.length) {
    const size = bytes.readUInt32BE(at);
    const kind = bytes.toString("latin1", at + 4, at + 8);
    const data = bytes.subarray(at + 8, at + 8 + size);
    if (kind === "IHDR") {
      width = data.readUInt32BE(0);
      height = data.readUInt32BE(4);
      channels = { 2: 3, 6: 4 }[data[9]];
      if (data[8] !== 8 || !channels || data[12]) {
        throw Error("Unsupported screenshot format");
      }
    } else if (kind === "IDAT") {
      parts.push(data);
    }
    at += size + 12;
  }
  const raw = inflateSync(Buffer.concat(parts));
  const stride = width * channels;
  const rows = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    for (let i = 0; i < stride; i++) {
      const left = i < channels ? 0 : rows[y * stride + i - channels];
      const up = y ? rows[(y - 1) * stride + i] : 0;
      const corner = y && i >= channels ? rows[(y - 1) * stride + i - channels] : 0;
      let guess = 0;
      if (filter === 1) {
        guess = left;
      } else if (filter === 2) {
        guess = up;
      } else if (filter === 3) {
        guess = (left + up) >> 1;
      } else if (filter === 4) {
        const p = left + up - corner;
        const [a, b, c] = [Math.abs(p - left), Math.abs(p - up), Math.abs(p - corner)];
        guess = a <= b && a <= c ? left : b <= c ? up : corner;
      }
      rows[y * stride + i] = raw[y * (stride + 1) + 1 + i] + guess;
    }
  }
  return {
    width,
    height,
    at: (x, y) => {
      const start = y * stride + x * channels;
      return (rows[start] << 16) | (rows[start + 1] << 8) | rows[start + 2];
    }
  };
}

const luminances = new Map();
function luminance(color) {
  let value = luminances.get(color);
  if (value === undefined) {
    const [r, g, b] = [color >> 16, (color >> 8) & 255, color & 255].map((byte) => {
      const part = byte / 255;
      return part <= 0.04045 ? part / 12.92 : ((part + 0.055) / 1.055) ** 2.4;
    });
    value = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    luminances.set(color, value);
  }
  return value;
}

export function contrast(a, b) {
  const [light, dark] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (light + 0.05) / (dark + 0.05);
}

export const hex = (color) => "#" + color.toString(16).padStart(6, "0");

function area(picture, { x, y, w, h }) {
  return [
    Math.max(0, Math.round(x)),
    Math.max(0, Math.round(y)),
    Math.min(picture.width, Math.round(x + w)),
    Math.min(picture.height, Math.round(y + h))
  ];
}

/**
 * The most frequent color of an area is its ground. The ink is the color that
 * stands out most from it, so smoothed letter edges do not count as ink.
 */
export function inkOnGround(picture, rect) {
  const [left, top, right, bottom] = area(picture, rect);
  const counts = new Map();
  for (let y = top; y < bottom; y++) {
    for (let x = left; x < right; x++) {
      const color = picture.at(x, y);
      counts.set(color, (counts.get(color) || 0) + 1);
    }
  }
  if (!counts.size) {
    return null;
  }
  const ground = [...counts].reduce((a, b) => (b[1] > a[1] ? b : a))[0];
  let ink = ground,
    ratio = 1;
  for (const color of counts.keys()) {
    const value = contrast(color, ground);
    if (value > ratio) {
      [ink, ratio] = [color, value];
    }
  }
  return { ground, ink, ratio };
}

/** How much the four edges of a field stand out from what is around it: the weakest. */
export function edgeContrast(picture, { x, y, w, h }) {
  const [left, top, right, bottom] = area(picture, { x, y, w, h });
  const middleX = (left + right) >> 1;
  const middleY = (top + bottom) >> 1;
  const sides = [
    [left, middleY, 1, 0],
    [right - 1, middleY, -1, 0],
    [middleX, top, 0, 1],
    [middleX, bottom - 1, 0, -1]
  ];
  return Math.min(
    ...sides.map(([px, py, dx, dy]) => {
      const inside = (step) => {
        const [cx, cy] = [px + dx * step, py + dy * step];
        return cx >= 0 && cy >= 0 && cx < picture.width && cy < picture.height
          ? picture.at(cx, cy)
          : null;
      };
      const outer = inside(-4) ?? inside(-2);
      if (outer === null) {
        return Infinity;
      }
      return Math.max(
        ...[-2, -1, 0, 1, 2]
          .map(inside)
          .filter((c) => c !== null)
          .map((c) => contrast(c, outer))
      );
    })
  );
}
