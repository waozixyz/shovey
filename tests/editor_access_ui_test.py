"""Editor access, edition banners and locked Island on the native player.

Use a private Xvfb display and disposable signed-out/offline-account profiles.
The unpacked product and an instrumented current player receive the same input.
"""
import json
from pathlib import Path
import re
import subprocess
import time

from native_player_ui import ROOT, arguments, pixels_differ, session, until, xdo

UNLOCK = 'Unlock · 51 Dew'


def presented(player):
    # Both windows share one private pointer. Move it below the windows so a
    # card hover overlay cannot appear in just the most recently raised one.
    height = int(xdo('getdisplaygeometry').split()[1])
    xdo('mousemove', 0, height - 1)
    until(lambda: not pixels_differ(player.probe.screenshot(), player.game.screenshot(), threshold=3),
          'Production editor did not present the observed page')


def page(player, name):
    frame = player.page(name)
    presented(player)
    return frame


def click(player, action):
    frame = player.wait(lambda frame: player.target(action, frame), f'Missing {action} control')
    hit = player.target(action, frame)
    x, y = round(hit['x'] + hit['w'] / 2), round(hit['y'] + hit['h'] / 2)
    for window in (player.probe, player.game):
        xdo('windowraise', window.window, 'windowfocus', '--sync', window.window,
            'mousemove', '--window', window.window, x, y)
        time.sleep(.12)
        xdo('mousedown', 1)
        time.sleep(.12)
        xdo('mouseup', 1)
        time.sleep(.12)


def offline_account(window, account):
    folder = Path(window.environment['XDG_DATA_HOME']) / 'ziran/entity'
    folder.mkdir(parents=True, exist_ok=True)
    key = folder / 'account.key'
    key.write_text(account['key'])
    key.chmod(0o600)
    (folder / f'entity.{account["owner"]}.json').write_text(account['profile'])


def home(player, island):
    frame = page(player, 'editor')
    assert {'New level', 'Classic', 'Levels'} <= set(frame['labels']), frame
    prefixes = ['assets/player/shovey-']
    if island:
        player.wait(lambda frame: player.target(UNLOCK, frame), 'Locked Island action missing')
        prefixes.append('assets/player/shovey-island-')
    for prefix in prefixes:
        frame = player.frame()
        banners = [art for art in frame['artBounds'] if art['path'] in
                   (prefix + 'portrait.jpg', prefix + 'landscape.jpg')]
        assert len(banners) == 1 and banners[0]['w'] >= 200 and banners[0]['h'] >= 200, banners
        assert prefix + 'logo.png' in frame['art'], frame['art']
    assert not any(re.fullmatch(r'(Level )?\d+', label) for label in frame['labels'])


def locked_island(player, signed_in, page, action):
    click(player, action)
    if signed_in:
        messages = {'Connect to the internet to unlock.', 'It could not be unlocked. Try again.'}
        frame = player.wait(lambda frame: frame['page'] == page and player.target(action, frame) and
                            messages.intersection(frame['labels']),
                            'Offline Island unlock did not explain the failure', timeout=60)
        presented(player)
    else:
        frame = player.page('profile')
        assert any(node['id'] == 'entity-create-account' for node in frame['profileControls'])
        player.key('Escape')
        player.page(page)
    assert not player.frame()['grid'], 'Locked Island opened an editor'
    assert not any('purchase' in node['id'] for node in frame['targets'])
    assert not list(player.game.records.glob('island*'))


def access(args, signed_in):
    with session(args) as player:
        player.seed(**{'level-updates': b'off'})
        if args.island:
            catalog = json.loads((ROOT / 'apps.json').read_text())
            next(item for item in catalog['apps'] if item['manifest'] == 'packaging/island.json')['enabled'] = True
            files = [ROOT / 'packaging/island.json', *(ROOT / 'assets/player').glob('shovey-island-*')]
            player.seed(**{str(path.relative_to(ROOT)): path.read_bytes() for path in files},
                        **{'apps.json': json.dumps(catalog).encode()})
        if signed_in:
            generated = subprocess.run([str(ROOT / 'scripts/ziran.sh'), 'run',
                str(ROOT / 'tests/editor_access_account.ts')], cwd=ROOT,
                capture_output=True, text=True)
            assert generated.returncode == 0, generated.stderr[-4000:]
            account = json.loads(generated.stdout)
            assert account['key'] and account['profile']
            for window in (player.game, player.probe):
                offline_account(window, account)
        with player.run():
            click(player, 'profile')
            frame = player.wait(lambda frame: frame['page'] == 'profile' and any(
                node['id'] == ('entity-account-owner' if signed_in else 'entity-create-account')
                for node in frame['profileControls']), 'Disposable account state did not load')
            player.key('Escape')
            page(player, 'title')
            for _ in range(2 if args.island else 1):
                click(player, 'next-cover')
                time.sleep(.30)
                presented(player)
            player.wait(lambda frame: player.target('Open', frame) and any('/shovey-editor-' in art
                        for art in frame['art']), 'Editor cover missing')
            click(player, 'Open')
            home(player, args.island)
            if args.island:
                locked_island(player, signed_in, 'editor', UNLOCK)
                home(player, True)
            click(player, 'Classic')
            player.wait(lambda frame: frame['page'] == 'editor_edit' and frame['grid'], 'New Classic board missing')
            presented(player)
            player.key('Escape')
            home(player, args.island)
            click(player, 'Levels')
            frame = player.wait(lambda frame: frame['page'] == 'editor_levels' and 'Your levels' in frame['labels'],
                                'Creator levels missing')
            assert 'Classic' in frame['labels'] and 'New level' in frame['labels']
            assert not any(node['id'].startswith('level-') for node in frame['targets']), frame['targets']
            own = [label for label in frame['labels'] if re.fullmatch(r'Level \d+', label)]
            assert len(own) == 1, frame['labels']
            presented(player)
            if args.island:
                action = next(node['id'] for node in frame['targets'] if 'Island' in node['id'] and UNLOCK in node['id'])
                locked_island(player, signed_in, 'editor_levels', action)
            click(player, 'New level')
            home(player, args.island)
            player.key('Escape')
            page(player, 'editor_levels')
            player.key('Escape')
            home(player, args.island)
            player.key('Escape')
            page(player, 'title')
            click(player, 'Open')
            home(player, args.island)
            player.key('Escape')
            page(player, 'title')
            player.assert_guest()


def main():
    parser = arguments()
    parser.add_argument('--island', action='store_true', help='Verify actual private Island edition cards too')
    args = parser.parse_args()
    for signed_in in (False, True):
        access(args, signed_in)
        print(('Offline-account' if signed_in else 'Signed-out') + ' editor access passed', flush=True)
    print('Native editor access: signed-out and offline accounts, title banners, creator-only levels and repeated open/back passed')


if __name__ == '__main__':
    main()
