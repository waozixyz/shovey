#!/usr/bin/env python3
"""Embed the complete public Classic/editor asset set in current ZX01 guests."""
import json
import os
from pathlib import Path
import shutil
from player_assets import APP, public_assets


def prepare():
    output = APP / "build/game-generated/public"
    output.mkdir(parents=True, exist_ok=True)
    paths = sorted({APP / path for path in public_assets()})
    lines = ['import type { Resource } from "ziran";']
    resources, texts = [], []
    for index, source in enumerate(paths):
        key = source.relative_to(APP).as_posix()
        text = source.suffix in (".json", ".txt", ".boards", ".frames")
        imported = source
        if text or source.suffix in (".jpg", ".otf"):
            imported = output / (f"asset-{index}.txt" if text else f"asset-{index}.bin")
            shutil.copyfile(source, imported)
        relative = os.path.relpath(imported, output).replace(os.sep, "/")
        if not relative.startswith("."):
            relative = "./" + relative
        name = f"asset{index}"
        lines.append(f'import {name} from {json.dumps(relative)};')
        (texts if text else resources).append(f"  {json.dumps(key)}: {name},")
    lines += ['const resources: Record<string, Resource> = {', *resources, '};',
              'const texts: Record<string, string> = {', *texts, '};',
              'export function resource(name: string): Resource | undefined { return resources[name]; }',
              'export function text(name: string): string | undefined { return texts[name]; }', '']
    (output / "resources.ts").write_text("\n".join(lines), encoding="utf-8")
    print(f"Prepared {len(paths)} public guest assets in {output.relative_to(APP)}")


if __name__ == "__main__":
    prepare()
