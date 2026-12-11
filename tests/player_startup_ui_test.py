"""Launch the unpacked player outside its install directory with private saves."""
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from native_player_ui import arguments, session


def same_profile_start(player, cwd):
    try:
        child = subprocess.run([str(player.game.binary)], cwd=cwd, env=player.game.environment,
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=8, check=False)
    except subprocess.TimeoutExpired as error:
        raise AssertionError('A second process opened the same writable profile') from error
    assert child.returncode == 1, child.returncode
    assert any(word in child.stdout.lower() for word in (b'lock', b'already open', b'already running')), child.stdout[-800:]


def main():
    args = arguments().parse_args()
    with TemporaryDirectory(prefix='shovey-player-cwd-') as work:
        external = Path(work)
        for cwd in (external, external / 'other'):
            cwd.mkdir(exist_ok=True)
            with session(args) as player:
                player.seed(**{'level-updates': b'off'})
                with player.run(cwd=cwd):
                    assert player.target('Level 1')
                    player.select_classic()
                    player.dismiss_guide()
                    frame = player.move()
                    saved = player.record('local.campaign')
                    assert player.record('local.campaign') == saved
                    same_profile_start(player, cwd)
                    assert player.record('local.campaign') == saved
                    player.game.alive()
                with player.run(cwd=cwd):
                    player.click('Level 1')
                    assert player.page('play')['moves'] == 1
                    assert player.record('local.campaign') == saved
                    player.assert_guest()
    print('External cwd, exclusive profile, saved move and reopening the same profile passed')


if __name__ == '__main__':
    main()
