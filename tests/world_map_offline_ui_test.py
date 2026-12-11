"""Packaged Classic opens offline; actual native curl transport is intercepted."""
from native_player_ui import CONTROLS, arguments, checkpoint, session, until
from shovey_standalone_ui_test import map_open


def main():
    parser = arguments()
    from pathlib import Path
    parser.add_argument('--tripwire', type=Path, required=True)
    args = parser.parse_args()
    tripwire = args.tripwire.resolve(strict=True)
    counts = {}
    for phase, setting in (('offline', b'off'), ('positive', b'on')):
        with session(args) as player:
            player.seed(**{'level-updates': setting, 'controls': b'off'})
            logs = {}
            for window in (player.probe, player.game):
                path = window.profile / 'transport.log'
                logs[window] = path
                window.environment.update(LD_PRELOAD=str(tripwire), SHOVEY_HTTP_TRIPWIRE=str(path))
            with player.run():
                map_open(player)
                player.click('Play')
                player.wait(lambda f: f['page'] == 'play' and f['level'] == 1, 'Bundled Classic did not open')
                player.dismiss_guide()
                player.move()
                assert not any('Request rejected' in label for label in player.frame()['labels'])
                until(lambda: player.record('local.campaign') and checkpoint(player.record('local.campaign'))[2][2:4] == b'01', 'Actual unpacked product did not persist Classic level1')
                if phase == 'offline':
                    player.click(CONTROLS + 'back.png')
                    player.page('map')
                    assert player.target('map-level-1')
                    player.click('Play')
                    player.page('play')
                else:
                    until(lambda: logs[player.game].is_file() and 'attempt' in logs[player.game].read_text(), 'Positive control did not exercise actual host curl transport', 20)
                assert player.record('level-updates') == setting
                pids = {window: window.process.pid for window in (player.probe, player.game)}
            for window, path in logs.items():
                entries = [line.split() for line in path.read_text().splitlines()]
                assert entries.count(['loaded', str(pids[window])]) >= 1, ('Tripwire missing from actual player', pids[window], entries)
                # stdbuf and the executable share a PID across exec; both load
                # LD_PRELOAD. Only the executable may make transport attempts.
                attempts = [int(pid) for kind, pid in entries if kind == 'attempt']
                assert all(pid == pids[window] for pid in attempts), 'Transport proof came from a subprocess'
                assert (len(attempts) == 0) if phase == 'offline' else (len(attempts) > 0), (phase, window.binary.name, attempts)
                if window is player.game:
                    counts[phase] = len(attempts)
    print('Packaged Classic offline local UI test passed: actual host attempts0 with downloadsOFF; positive actual host attempts', counts['positive'])


if __name__ == '__main__':
    main()
