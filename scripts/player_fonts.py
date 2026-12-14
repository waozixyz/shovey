"""Rebuild Shovey Sans with fonttools, fonts-noto-core and fonts-noto-cjk.

Run `python3 scripts/player_fonts.py` with the Entity checkout beside Shovey.
Only the generated OpenType fonts and their license ship with the player.
"""

from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.t2CharStringPen import T2CharStringPen
from fontTools.ttLib import TTFont


APP = Path(__file__).resolve().parents[1]
ENTITY = APP.parent / "entity"
FONTS = Path("/usr/share/fonts")
REGIONS = {"ja": 0, "ko": 1, "zh": 2}


def repertoire():
    shared = set(range(32, 127)) | set(range(160, 384)) | set(range(0x400, 0x460))
    shared.update(map(ord, "·×…‹›←↑→↓⌃⌄□✓▾—–“”‘’•−±€₽¥₩£¢™"))
    regional = {code: set() for code in REGIONS}
    for path in sorted((APP / "src/locales").glob("*.txt")):
        game = path.read_text() + (APP / "src/editor/locales" / path.name).read_text()
        profile = (ENTITY / "i18n" / path.name).read_text()
        profile += (ENTITY / "profile/game-panel-locales" / path.name).read_text()
        shared.update(ord(char) for char in profile if ord(char) >= 32)
        for char in game:
            if ord(char) >= 0x3000 and path.stem in regional:
                regional[path.stem].add(ord(char))
            elif ord(char) >= 32:
                shared.add(ord(char))
    yield "common", shared
    for code, extra in regional.items():
        yield code, shared | extra


def build(locale, codes, sources):
    name = "Shovey Sans " + locale.upper()
    postscript = name.replace(" ", "")
    builder = FontBuilder(1000, isTTF=False)
    builder.font.recalcTimestamp = False
    builder.font["head"].created = builder.font["head"].modified = max(
        source["head"].modified for source in sources
    )
    cmap = {code: f"uni{code:04X}" for code in sorted(codes)}
    faces = [(source.getBestCmap(), source.getGlyphSet()) for source in sources]
    metrics, strings = {}, {}
    for code, glyph_name in [(0, ".notdef"), *cmap.items()]:
        for mapping, glyphs in faces:
            if not code or code in mapping:
                glyph = glyphs[mapping[code] if code else ".notdef"]
                break
        else:
            raise ValueError(f"Missing U+{code:04X} for {locale}")
        record = DecomposingRecordingPen(glyphs)
        glyph.draw(record)
        pen = T2CharStringPen(glyph.width, None)
        record.replay(pen)
        bounds = BoundsPen(None)
        record.replay(bounds)
        if not bounds.bounds and not chr(code).isspace() and code != 0xAD:
            raise ValueError(f"Empty U+{code:04X} for {locale}")
        metrics[glyph_name] = glyph.width, round(bounds.bounds[0]) if bounds.bounds else 0
        strings[glyph_name] = pen.getCharString()
    builder.setupGlyphOrder(list(strings))
    builder.setupCharacterMap(cmap)
    builder.setupCFF(postscript, {"FullName": name, "FamilyName": name, "Weight": "Regular"}, strings, {})
    builder.setupHorizontalMetrics(metrics)
    builder.setupHorizontalHeader(ascent=950, descent=-250)
    builder.setupNameTable({
        "familyName": name, "styleName": "Regular", "psName": postscript, "fullName": name,
        "copyright": "Copyright 2015-2016 Google LLC, 2017 Google Inc., 2014-2021 Adobe.",
        "licenseDescription": "SIL Open Font License, Version 1.1",
    })
    builder.setupOS2(sTypoAscender=950, sTypoDescender=-250, usWinAscent=1100, usWinDescent=300)
    builder.setupPost()
    builder.setupMaxp()
    builder.save(APP / "assets/shovey/fonts" / (locale + ".otf"))


if __name__ == "__main__":
    common = [TTFont(FONTS / "truetype/noto" / f"Noto{name}-Regular.ttf")
              for name in ("Sans", "SansSymbols", "SansSymbols2")]
    for locale, codes in repertoire():
        region = TTFont(FONTS / "opentype/noto/NotoSansCJK-Regular.ttc", fontNumber=REGIONS.get(locale, 0))
        build(locale, codes, [*common, region])
