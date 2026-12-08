#!/usr/bin/env python3
"""AutoTool installer for Thief: The Dark Project Remastered (Linux / Steam Deck).

  python3 install.py install   [GAME_DIR]
  python3 install.py uninstall [GAME_DIR]

Copies mods/autotool.kpf into the game's mods folder and adds kpf:/mods/autotool to the mod_path
line of cam_mod.ini (at the end). Same logic as install.ps1 (Windows).
Env: CAM_MOD_INI=path overrides where cam_mod.ini is looked for.
"""
import os, re, shutil, subprocess, sys

MOD = 'autotool'
NAME = 'AutoTool'
FIRST = False          # True: must load before thiefee, so it goes at the front of mod_path
APPID = '4200960'
GAME = 'Thief The Dark Project Remastered'
ENTRY = 'kpf:/mods/' + MOD
HERE = os.path.dirname(os.path.abspath(__file__))
KPF = os.path.join(os.path.dirname(HERE), 'mods', MOD + '.kpf')
INI_REL = os.path.join('steamapps', 'compatdata', APPID, 'pfx', 'drive_c', 'users', 'steamuser',
                       'Saved Games', 'Nightdive Studios', 'Thief Remastered', 'cam_mod.ini')


def fail(msg):
    print('ERROR: ' + msg)
    sys.exit(1)


def is_game(d):
    return bool(d) and os.path.isfile(os.path.join(d, 'base.kpf'))


def steam_libraries():
    home = os.path.expanduser('~')
    roots = [os.path.join(home, p) for p in (
        '.local/share/Steam', '.steam/steam', '.steam/root',
        '.var/app/com.valvesoftware.Steam/.local/share/Steam',
        'snap/steam/common/.local/share/Steam')]
    libs = []
    for r in roots:
        vdf = os.path.join(r, 'steamapps', 'libraryfolders.vdf')
        if os.path.isfile(vdf):
            libs.append(r)
            with open(vdf, encoding='utf-8', errors='replace') as f:
                libs += [m.replace('\\\\', '\\') for m in re.findall(r'"path"\s+"([^"]+)"', f.read())]
    out = []
    for l in libs:
        l = os.path.realpath(l)
        if l not in out:
            out.append(l)
    return out


def find_game(arg):
    if arg:
        if is_game(arg):
            return os.path.realpath(arg)
        fail('no base.kpf in "%s": that is not the game folder.' % arg)
    for lib in steam_libraries():
        g = os.path.join(lib, 'steamapps', 'common', GAME)
        if is_game(g):
            return g
    fail('game not found. Run again with the game folder, e.g.\n'
         '  ./install_linux.sh "/path/to/steamapps/common/%s"' % GAME)


def find_ini(game):
    if os.environ.get('CAM_MOD_INI'):
        return os.environ['CAM_MOD_INI']
    # Proton keeps the saved-games folder in the same Steam library as the game.
    lib = os.path.dirname(os.path.dirname(os.path.dirname(game)))
    cands = [os.path.join(lib, INI_REL)] + [os.path.join(l, INI_REL) for l in steam_libraries()]
    for c in cands:
        if os.path.isfile(c):
            return c
    return cands[0]


def game_running():
    try:
        return subprocess.run(['pgrep', '-i', '^thief1remaster'], capture_output=True).returncode == 0
    except OSError:
        return False


def edit_mod_path(ini, add):
    """Add (or remove) our entry on the mod_path line. Returns False if there is no such line."""
    with open(ini, 'rb') as f:
        data = f.read().decode('utf-8', errors='surrogateescape')
    lines = data.splitlines(keepends=True)
    for i, line in enumerate(lines):
        m = re.match(r'^(\s*mod_path\s+)(.*?)(\s*)$', line, re.S)
        if not m or line.lstrip().startswith(';'):
            continue
        parts = [p for p in m.group(2).split('+') if p and p.strip().lower() != ENTRY.lower()]
        if add:
            parts = [ENTRY] + parts if FIRST else parts + [ENTRY]
        if parts:
            lines[i] = m.group(1) + '+'.join(parts) + m.group(3)
        else:
            lines[i] = ';' + line  # nothing left on it: comment it out rather than leave it empty
        new = ''.join(lines)
        if new != data:
            bak = ini + '.bak-' + MOD
            if not os.path.exists(bak):
                shutil.copy2(ini, bak)
            with open(ini, 'wb') as f:
                f.write(new.encode('utf-8', errors='surrogateescape'))
        print('mod_path is now: ' + (lines[i].strip()))
        return True
    return False


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else 'install'
    if mode not in ('install', 'uninstall'):
        fail('usage: install.py install|uninstall [GAME_DIR]')
    game = find_game(sys.argv[2] if len(sys.argv) > 2 else '')
    print('%s: game folder %s' % (NAME, game))
    if game_running():
        fail('the game is running. Quit it first, then run this again.')
    ini = find_ini(game)
    mods = os.path.join(game, 'mods')

    if mode == 'install':
        if not os.path.isfile(KPF):
            fail('%s is missing next to this installer (unpack the whole zip).' % KPF)
        os.makedirs(mods, exist_ok=True)
        shutil.copyfile(KPF, os.path.join(mods, MOD + '.kpf'))
        print('copied %s.kpf to %s' % (MOD, mods))
        if not os.path.isfile(ini):
            fail('cam_mod.ini not found (looked for %s).\n'
                 'Start the game once, quit it, and run this again.' % ini)
        if not edit_mod_path(ini, True):
            fail('no mod_path line in %s.\nStart the game once, open Extras > Mods, quit, and run '
                 'this again.' % ini)
        print('Done. %s is installed.' % NAME)
    else:
        if os.path.isfile(ini):
            edit_mod_path(ini, False)
        k = os.path.join(mods, MOD + '.kpf')
        if os.path.isfile(k):
            os.remove(k)
            print('removed ' + k)
        print('Done. %s is uninstalled.' % NAME)


if __name__ == '__main__':
    main()
