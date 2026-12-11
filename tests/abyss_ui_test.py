"""Sample real Level 28 pixels along the shared edges of adjacent abyss cells."""
import json
import subprocess
import time

from native_player_ui import ROOT, arguments, session

LEVEL = 28
SIZES = ((390, 844), (844, 390))
SCALES = (1, 1.1, 1.3, 1.5)


def center(index, wide):
    return (index // 12 + .5, 11 - index % 12 + .5) if wide else (index % 12 + .5, index // 12 + .5)


def seams(picture, grid, pairs):
    # Compare across each seam. Cliff faces at the outer edges intentionally vary in brightness.
    cell = grid['w'] / (20 if grid['wide'] else 12)
    stretch = range(-round(cell / 4), round(cell / 4) + 1)
    bad = []

    def bright(x, y):
        return sum(picture.getpixel((round(x), round(y))))

    for first, second in pairs:
        a, b = center(first, grid['wide']), center(second, grid['wide'])
        x = grid['x'] + (a[0] + b[0]) * cell / 2
        y = grid['y'] + (a[1] + b[1]) * cell / 2
        dx, dy = (b[0] - a[0]) * cell / 4, (b[1] - a[1]) * cell / 4
        line, inside = 0, 0
        for length in stretch:
            sx, sy = (x + length, y) if dx == 0 else (x, y + length)
            inside += max(bright(sx - dx, sy - dy), bright(sx + dx, sy + dy))
            line += max(bright(sx + step * (dx != 0), sy + step * (dy != 0)) for step in (-1, 0, 1))
        if line > inside + 45 * len(stretch):
            bad.append((round(x), round(y), line // len(stretch), inside // len(stretch)))
    return bad


def main():
    args = arguments().parse_args()
    entry = json.loads((ROOT / 'levels/approved.json').read_text())['levels'][LEVEL - 1]
    abyss = {i for i, tile in enumerate(bytes.fromhex(''.join(entry['tiles']))) if tile == 65}
    pairs = [(at, neighbor) for at in sorted(abyss)
             for neighbor in (at + 12, at + 1 if at % 12 < 11 else -1) if neighbor in abyss]
    assert pairs, 'Level 28 needs adjacent abyss cells for this check'
    fixture = subprocess.check_output(['sh', 'scripts/ziran.sh', 'run', 'tests/abyss_fixture.lua'], cwd=ROOT).strip()
    assert fixture.startswith(b'C6001c')
    with session(args) as player:
        player.seed(**{'level-updates': b'off', 'local.campaign': fixture})
        with player.run():
            player.click(f'Level {LEVEL}')
            player.wait(lambda frame: frame['page'] == 'play' and frame['level'] == LEVEL, 'Level 28 did not open')
            player.dismiss_guide()
            for width, height in SIZES:
                for scale in SCALES:
                    size = round(width / scale), round(height / scale)
                    frame = player.size(*size)
                    assert frame['grid']['wide'] == (width > height)
                    time.sleep(.18)
                    picture = player.game.screenshot(full=True)
                    assert picture.size == size
                    bad = seams(picture, frame['grid'], pairs)
                    assert not bad, (size, bad[:5])
    print('Level 28 has no bright internal abyss edges in either orientation at four board scales')


if __name__ == '__main__':
    main()
