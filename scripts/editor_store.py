#!/usr/bin/env python3
"""Private developer editor disk operations. The Lua editor owns game rules.

Commands are short-lived children of the editor, never a listening service.
Draft records retain the original editor's format. Writes compare the loaded
board before replacing a level, and preserve every unrelated JSON byte.
"""
import argparse
from collections import Counter
import fcntl
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import level_boards

ROOT = Path(__file__).resolve().parents[1]
LAYERS = ('cells', 'tiles', 'decorations')
FLOORS = {0, 4, 5, 6, 12, 14, 47, 48, 49, *range(57, 72), 76, 77, 78,
          *range(95, 104), *range(127, 131), 162, 163, 164, 166}
COSMETIC = {0, 57, 58, 59, 60, 61, 77, 78, *range(99, 104), 162, 163}
TERRAIN = FLOORS - {57, 58, 59, 62, 66, 67, 68, 69, 71}


def atomic(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile('w', dir=path.parent, delete=False) as stream:
        temporary = Path(stream.name)
        stream.write(text)
        stream.flush()
        os.fsync(stream.fileno())
    try:
        if path.exists():
            temporary.chmod(path.stat().st_mode & 0o777)
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


def read(path):
    return path.read_text() if path.exists() else ''


def default_tile(kind):
    if kind in TERRAIN:
        return kind
    return 77 if kind == 7 else 64 if 89 <= kind <= 91 or kind in (148, 149) else 12 if kind == 62 else 0


def normalize(board):
    if not isinstance(board, str) or len(board) not in (480, 960, 1440) or not re.fullmatch('[0-9a-f]+', board):
        raise ValueError('Invalid board')
    values = [int(board[i:i + 2], 16) for i in range(0, len(board), 2)]
    cells = values[:240]
    tiles = values[240:480] if len(values) >= 480 else list(map(default_tile, cells))
    decor = values[480:720] if len(values) == 720 else [0] * 240
    for at, kind in enumerate(cells):
        if 79 <= decor[at] <= 81:
            decor[at] = 0
        if kind == 62:
            cells[at], tiles[at] = 71, 12
        elif kind and kind in TERRAIN and kind not in COSMETIC:
            cells[at], tiles[at] = 0, kind
        tile = tiles[at]
        if tile in (62, 71):
            tiles[at] = 12 if tile == 62 else 0
            if cells[at] == 0:
                cells[at] = 71
        if 66 <= tile <= 69 and cells[at] == 0:
            cells[at], tiles[at] = tile, 0
        if 57 <= tile <= 59:
            decor[at], tiles[at] = tile, 0
    return ''.join(f'{kind:02x}' for kind in cells + tiles + decor)


def board_of(entry):
    effective = dict(entry, **entry.get('engine_variant', {}))
    for name in LAYERS:
        if name in effective:
            rows = effective[name]
            if len(rows) != 20 or any(not re.fullmatch('[0-9a-f]{24}', row) for row in rows):
                raise ValueError('Invalid board rows')
    if 'decorations' in effective and 'tiles' not in effective:
        raise ValueError('Decorations require tiles')
    return normalize(''.join(''.join(effective.get(name, [])) for name in LAYERS))


def fields(board, route):
    if not re.fullmatch('[0-9a-f]{1440}', board) or not re.fullmatch('[0123ft]{1,60000}', route):
        raise ValueError('Incomplete board or winning route')
    result = {name: [board[i:i + 24] for i in range(layer * 480, (layer + 1) * 480, 24)]
              for layer, name in enumerate(LAYERS)}
    result['solution'] = route
    return result


def spans(text, start=0):
    """Top-level object fields or array elements, including their byte spans."""
    decoder = json.JSONDecoder()
    at = start + 1
    result = {}
    index = 0
    while True:
        while text[at].isspace() or text[at] == ',':
            at += 1
        if text[at] in '}]':
            return result, at
        if text[start] == '{':
            key, at = decoder.raw_decode(text, at)
            while text[at].isspace() or text[at] == ':':
                at += 1
        else:
            key = index
            index += 1
        begin = at
        _, at = decoder.raw_decode(text, at)
        result[key] = (begin, at)


def patch_fields(text, updates):
    positions, end = spans(text, len(text) - len(text.lstrip()))
    edits = []
    added = []
    for key, value in updates.items():
        encoded = json.dumps(value, ensure_ascii=False)
        if key in positions:
            begin, stop = positions[key]
            edits.append((begin, stop, encoded))
        else:
            added.append(json.dumps(key) + ': ' + encoded)
    if added:
        edits.append((end, end, (', ' if positions else '') + ', '.join(added)))
    for begin, stop, replacement in sorted(edits, reverse=True):
        text = text[:begin] + replacement + text[stop:]
    return text


def replace_record(text, collection, index, board, route, insert=False):
    positions, _ = spans(text, len(text) - len(text.lstrip()))
    array_start, _ = positions[collection]
    records, end = spans(text, array_start)
    updates = fields(board, route)
    if insert:
        if not 0 <= index <= len(records):
            raise ValueError('Invalid insertion')
        updates['number'] = index + 1
        edits = []
        for number in range(index, len(records)):
            begin, stop = records[number]
            edits.append((begin, stop, patch_fields(text[begin:stop], {'number': number + 2})))
        position = records[index][0] if index < len(records) else end
        edits.append((position, position, (', ' if index == len(records) and records else '') +
                      json.dumps(updates) + (', ' if index < len(records) else '')))
        for begin, stop, replacement in sorted(edits, reverse=True):
            text = text[:begin] + replacement + text[stop:]
        return text
    begin, stop = records[index]
    record = text[begin:stop]
    entry = json.loads(record)
    if 'engine_variant' in entry:
        child = spans(record)[0]['engine_variant']
        record = record[:child[0]] + patch_fields(record[child[0]:child[1]], updates) + record[child[1]:]
    else:
        record = patch_fields(record, updates)
    return text[:begin] + record + text[stop:]


def mapping(root, count):
    drafts = root / 'backup/editor-drafts'
    waiting = set(map(int, re.findall(r'^classic (\d+)$', read(root / 'backup/redesign/stuck.txt'), re.M)))
    unlinked = Counter(map(int, re.findall(r'^before (\d+)$', read(drafts / 'unlinked.txt'), re.M)))
    valid = 175 - len(waiting) == count - sum(unlinked.values())
    if not valid:
        waiting = set(range(count - sum(unlinked.values()) + 1, 176))
    numbers, number = {}, 1
    for place in range(1, 176):
        number += unlinked[place]
        numbers[place] = number
        if place not in waiting:
            number += 1
    return waiting, numbers, valid


def snapshot(root, admin=False):
    drafts = root / 'backup/editor-drafts'
    source = root / 'levels/classic.json'
    if admin or source.exists():
        campaign = json.loads(source.read_text())
    else:
        campaign = json.loads((root / 'levels/approved.json').read_text())
    entries = campaign['levels']
    for index, entry in enumerate(entries, 1):
        if entry['number'] != index:
            raise ValueError('Levels must be numbered sequentially')
    waiting, numbers, valid = mapping(root, len(entries))
    approved = json.loads((root / 'levels/approved.json').read_text())
    approvals = {e['number']: board_of(e) for e in approved['levels']}
    server = json.loads(read(drafts / 'server-campaign.json') or '{}')
    verified = server.get('status') == 'verified'
    originals = {} if admin else {int(n): normalize(board) for n, board in re.findall(
        r'number == (\d+) \{ return "([0-9a-f]{480})"', read(root / 'backup/original/classic-levels.zi'))}
    secrets = [] if admin else json.loads(read(root / 'levels/secret.json') or '{"levels":[]}')['levels']
    hidden = [] if admin else [e for e in approved.get('hidden_levels', []) if e.get('name') == '29a']
    places = []
    empty = ''.join('0c' if at < 12 or at >= 228 or at % 12 in (0, 11) else '00' for at in range(240))
    for place in range(1, 176 if admin else 179):
        number = numbers.get(place, place)
        entry = entries[number - 1] if place <= 175 and place not in waiting and number <= len(entries) else None
        if place in (176, 177) and len(secrets) > place - 176:
            entry = secrets[place - 176]
        if place == 178 and hidden:
            entry = hidden[0]
        saved = board_of(entry) if entry else originals.get(place, normalize(empty))
        raw = read(drafts / f'{place:03}.hex').strip()
        board = normalize(raw) if raw else saved
        routes = [entry.get('engine_variant', {}).get('solution', entry.get('solution', ''))] if entry else []
        records = (read(drafts / f'{place:03}.proof') + '\n' + read(drafts / f'{place:03}.routes')).splitlines()
        routes += [records[i + 1] for i in range(len(records) - 1) if re.fullmatch('[0-9a-f]{1440}', records[i])]
        approval = read(drafts / f'{place:03}.approved').strip() or approvals.get(place, '')
        published = read(drafts / f'{place:03}.published').strip()
        if verified:
            published = server.get('boards', [])[number - 1] if place <= 175 and number <= len(server.get('boards', [])) else ''
        places.append(dict(place=place, number=number, in_game=place <= 175 and place not in waiting,
                           hex=board, saved=saved, routes=list(dict.fromkeys(filter(None, routes))),
                           original=originals.get(place, ''), approved=normalize(approval) if approval else '',
                           published=normalize(published) if published else '',
                           attempt=read(drafts / f'{place:03}.attempt'),
                           publication=json.loads(read(drafts / f'{place:03}.publication') or '{}')))
    return dict(boards=places, mapping_ok=valid, place=read(drafts / 'place').strip() or '1',
                landscape=read(drafts / 'orientation').strip() == 'landscape',
                server_configured=(root / 'backup/editor-publish.json').exists(), server_verified=verified,
                status=read(drafts / 'publish-status'))


def save(root, args):
    drafts = root / 'backup/editor-drafts'
    fields(args.board, args.route)
    solver = root / 'build/shovey-solve-classic'
    subprocess.run([str(solver), 'verify', '--level', '1003' if args.place == 178 else '1',
                    args.board, args.route], check=True, capture_output=True)
    from level_rules import validate_star_spacing
    validate_star_spacing([int(args.board[i:i + 2], 16) for i in range(0, 480, 2)], 'Editor board')
    path = root / ('levels/approved.json' if args.place == 178 else
                   'levels/secret.json' if args.place > 175 else 'levels/classic.json')
    with (drafts / 'approval.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        text = path.read_text()
        document = json.loads(text)
        if args.place > 175:
            collection = 'hidden_levels' if args.place == 178 else 'levels'
            index = next(i for i, e in enumerate(document[collection]) if e.get('name') == '29a') if args.place == 178 else args.place - 176
            insert = False
        else:
            waiting, numbers, valid = mapping(root, len(document['levels']))
            if not valid:
                raise ValueError('Waiting list and level file disagree; reopen after resolving them')
            if len(document['levels']) != args.count or numbers[args.place] != args.number:
                raise ValueError('Level order changed since it was opened; reopen before saving')
            collection, index, insert = 'levels', numbers[args.place] - 1, args.place in waiting
        if not insert and board_of(document[collection][index]) != args.expected:
            raise ValueError('Level changed since it was opened; reopen before saving')
        if insert:
            current = snapshot(root, args.admin)['boards'][args.place - 1]
            if current['saved'] != args.expected:
                raise ValueError('Waiting place changed since it was opened')
        output = replace_record(text, collection, index, args.board, args.route, insert)
        if path.read_text() != text:
            raise ValueError('Level file changed during save')
        atomic(path, output)
        if path.name == 'approved.json':
            level_boards.write(root)
        if insert:
            waiting.remove(args.place)
            atomic(root / 'backup/redesign/stuck.txt', ''.join(f'classic {n}\n' for n in sorted(waiting)))
    # A newer draft written by another editor must survive this save.
    draft = drafts / f'{args.place:03}.hex'
    if read(draft).strip() == args.board:
        draft.unlink(missing_ok=True)
    return dict(saved=args.board, status='Saved')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=('load', 'draft', 'record', 'save', 'action', 'check', 'cancel-check', 'cleanup', 'check-file', 'export'))
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--output', type=Path)
    parser.add_argument('--place', type=int, default=1)
    parser.add_argument('--board', default='')
    parser.add_argument('--expected', default='')
    parser.add_argument('--count', type=int)
    parser.add_argument('--number', type=int)
    parser.add_argument('--route', default='')
    parser.add_argument('--name', default='')
    parser.add_argument('--text', default='')
    parser.add_argument('--admin', action='store_true')
    args = parser.parse_args()
    root = args.root.resolve()
    drafts = root / 'backup/editor-drafts'
    drafts.mkdir(parents=True, exist_ok=True)
    if not 1 <= args.place <= (175 if args.admin else 178):
        parser.error('Invalid place')
    try:
        result = {}
        if args.command in ('load', 'export'):
            result = snapshot(root, args.admin)
        elif args.command == 'check-file':
            data = json.loads(Path(args.text).read_text())
            for level in data['levels']:
                board_of(level)
            result = dict(status='Level file reads unchanged')
        elif args.command == 'draft':
            atomic(drafts / f'{args.place:03}.hex', normalize(args.board))
        elif args.command == 'record':
            if args.name not in ('.attempt', '.proof', '.check', 'place', 'orientation'):
                raise ValueError('Invalid record name')
            path = drafts / (args.name if not args.name.startswith('.') else f'{args.place:03}{args.name}')
            atomic(path, args.text)
            if args.name == '.proof':
                from editor_actions import remember_route
                import editor_actions
                editor_actions.DRAFTS = drafts
                remember_route(args.place, args.board, args.route)
        elif args.command == 'save':
            result = save(root, args)
        elif args.command == 'action':
            if args.name not in ('approve', 'cancel', 'update', 'update-all', 'glm', 'glm-redesign', 'glm-prettify', 'fix', 'server'):
                raise ValueError('Invalid action')
            if args.name == 'server':
                subprocess.run(['python3', str(root / 'scripts/editor_server.py')], cwd=root, check=True)
            else:
                if args.place > 175:
                    raise ValueError('Secret rooms stay private')
                if args.name == 'approve':
                    fields(args.board, args.route)
                    subprocess.run([str(root / 'build/shovey-solve-classic'), 'verify', '--level', '1', args.board, args.route], check=True, capture_output=True)
                    atomic(drafts / f'{args.place:03}.approval-request', args.board + '\n' + args.route)
                    atomic(drafts / f'{args.place:03}.approved', args.board)
                if args.name.startswith('glm') or args.name == 'fix':
                    atomic(drafts / f'{args.place:03}.glm-base', args.board)
                subprocess.run(['python3', str(root / 'scripts/editor_actions.py'), args.name, str(args.place)], cwd=root, check=True)
            result = dict(status='Done')
        elif args.command == 'check':
            folder = root / 'build/editor' / args.name
            if not re.fullmatch(r'check-\d+-\d+', args.name):
                raise ValueError('Invalid check name')
            folder.mkdir(parents=True, exist_ok=True)
            atomic(folder / 'request', args.board + '\n' + args.route + '\n1\n120\n' + ('live' if args.text == 'live' else 'repair') + '\n')
            subprocess.run(['python3', str(root / 'scripts/editor_check.py'), str(folder)], cwd=root, check=True)
        elif args.command == 'cancel-check':
            if not re.fullmatch(r'check-\d+-\d+', args.name):
                raise ValueError('Invalid check name')
            atomic(root / 'build/editor' / args.name / 'cancel', '')
        elif args.command == 'cleanup':
            if not re.fullmatch(r'check-\d+-\d+', args.name):
                raise ValueError('Invalid check name')
            shutil.rmtree(root / 'build/editor' / args.name, ignore_errors=True)
    except Exception as error:
        result = dict(error=str(error))
        if args.output:
            atomic(args.output, json.dumps(result))
        else:
            print(json.dumps(result))
        return 1
    if args.output:
        atomic(args.output, json.dumps(result, separators=(',', ':')))
    else:
        print(json.dumps(result, separators=(',', ':')))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
