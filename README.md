# AutoTool — Thief: The Dark Project Remastered

Try a locked door, chest or lock and the right item gets selected for you:
- the matching **key**, if you carry it;
- otherwise the right **lockpick** for the current stage.

When the next stage needs the other pick, it is selected as soon as you let go of the button.
Nothing is unlocked for you: you still use the item, and picking takes its normal time. Once the
lock is open, the door or chest opens by itself and the pick or key is put away, so your hand is
empty and using things afterwards just does what they normally do.

## Download & install
1. Download **AutoTool-v<version>.zip** from [Releases](https://github.com/dunjeon/thief-remastered-autotool/releases/latest) and unzip it anywhere.
2. Quit the game, then run the installer:
   - **Windows:** double-click `INSTALL.bat`
   - **Linux / Steam Deck:** run `./install_linux.sh`
3. Done. It finds the game through Steam, copies `autotool.kpf` into the game's `mods` folder and adds
   it to `mod_path` in `cam_mod.ini` (backup kept as `cam_mod.ini.bak-autotool`).

To remove it: `UNINSTALL.bat` / `./uninstall_linux.sh`. Manual steps are in the zip's `INSTALL.txt`.
Also on the [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3852616439) (the game
can't load Workshop mods yet, so the Workshop page explains how to copy the file in by hand).

## Files
- `src/dbmods/autotool.dml`: adds the scripts to `Door`, `Container`, `Locks` (via
  `AutoToolLockScript`) and to `Key`, `LockPick` (via `AutoToolToolScript`) as metaproperties.
- `src/sq_scripts/autotool.nut`: the Squirrel scripts (`AutoToolLock`, `AutoToolTool`).
- `build.sh [install]`: packs `build/autotool.kpf` (stored zip) and copies it to `<game>/mods/`.
- `release.sh`: makes `dist/AutoTool-v<version>.zip` (the .kpf, installers from `release/`, INSTALL.txt, LICENSE).
- `release/installer/`: `install.ps1` (Windows, run by INSTALL.bat) and `install.py` (Linux), same logic.

## Building from source
Needs Python 3. `./build.sh install` (Linux) packs `src/` into `build/autotool.kpf` and copies it to
the game's `mods` folder; `./release.sh` makes the release zip in `dist/`. On Windows, run
`python tools_pack.py build\autotool.kpf` and copy the file by hand.

## Debug
Logging is off by default (`AT_DEBUG = 0`). Set `AT_DEBUG = 1` and rebuild to write lines starting with `[AutoTool]` to `darkscript.log` in the same
Saved Games folder. Script compile errors show up there too.

## How it works
- Door/chest/lock gets `FrobWorldEnd` from the player while locked: pick the best tool; keys are used at once (InvSelect ignores keys), picks are selected
  (`Key.TryToUseKey(..., kKeyUseCheck)`, then the pick bits below), then
  `DarkUI.InvSelect` it 0.05 s later.
- Wrong pick or key on `FrobToolEnd` (button released): same choice. Picks are never swapped while
  the button is held: that leaves the engine's picking sound looping forever.
- Lock opened (`NowUnlocked` / `PickStateChange`) while a pick or key is held: open the door or lid,
  then send the `clear_item` command every 0.25 s for 10 s. The game ignores it while the use button
  is still held and sends no event when the button is let go; `DarkUI.InvItem()` keeps reporting the
  old item after a clear, so retrying stops early only if another item gets selected.
- A pick fits a stage if its `PickSrc` `PickBits` overlap the lock's `PickCfg` `LockBits <stage+1>`;
  the stage is the lock's `PickState` field `CurTumbler/State`.

## Status
v0.5, 2026-12-08 (confirmed working in game by user): once a lock opens, the held pick or key is put away (hand emptied) instead of selecting loot.
v0.4, 2026-12-08 (confirmed working in game by user): fixes the lockpick sound looping forever. Cause: swapping picks while the use button is held leaves the engine's picking loop running (neither `Sound.HaltSchema` nor `PickLock.FinishPicking` stops it). Picks are now only swapped on `FrobToolEnd` (button released), and pick fit is computed from `PickSrc.PickBits` & `PickCfg.LockBits N` instead of `PickLock.CheckPick`, which chose the wrong first pick.
v0.3, 2026-12-08 (confirmed working in game by user): when a pick or key unlocks a door/chest, its door or lid opens (`NowUnlocked` / `PickStateChange`); if there is no door, loot is selected to get the pick out of the way.
v0.2, 2026-12-07: lockpick swapping works in game (user confirmed). Keys: InvSelect on a key is ignored by the game, so v0.2 uses the key directly (kKeyUseOpen) and opens doors. Confirmed working in game.
Released on the Steam Workshop 2026-12-07 (id 3852616439).

## License
MIT, see [LICENSE](LICENSE).
