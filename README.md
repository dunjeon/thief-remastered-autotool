# AutoTool — Thief: The Dark Project Remastered

Try a locked door, chest or lock and the right item gets selected for you:
- the matching **key**, if you carry it (always first, even if you're holding a lockpick or the key
  itself, e.g. right after pickpocketing it);
- otherwise the right **lockpick** for the current stage.

Holding a lockpick or key while highlighting something it can't be used on (a button, a lever,
loot, a lamp, a person, an unlocked door...) puts it away, so it doesn't get in the way of using
that thing. At a locked door or chest the tool stays in your hand, so you can try it and get the
game's own feedback; the one exception is a lockpick at a lock a key you carry opens: the pick is
put away, so the use button frobs it and the key is used.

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
- `src/dbmods/miss6.mis/`, `miss15.mis/`, `miss17.mis/` (`autotool.dml`): put `AutoToolLock` straight on
  three doors whose own script list has "Don't Inherit" set, so they never get it from `Door`. Each
  file has fingerprints for the updated (T1Fixed) and the original mission, so a fan mission with the
  same file name is left alone. Mission patches don't apply to saved games: start the mission again.
- `src/dbmods/miss9.mis/autotool.dml`: gives the Lost City's bridge-lever socket (1005, filed under
  `Levers`, not `Locks`) the `AutoToolLockScript` metaproperty. Same fingerprint and saved-game rules.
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
- A matching key wins over a held fitting pick or a held key: frobbing a door doesn't use the key in
  hand (a picked-up key lands in the hand), so it is used by script.
- Lockpick watcher (`AutoToolAim`, on the Remaster's per-frame player core, `ND.g_PlayerCore`):
  the game silently refuses a pick on a lock it doesn't fit (no `FrobTool*`/`FrobWorld*` message at
  all), so while a pick is held, every 150 ms it looks at the locks that registered themselves on
  `BeginScript` (`ND.autotool_locks`): locked, within 7 ft of the eye, within 60 degrees of the
  heading, and opened by a carried key -> `clear_item`. Off without the player core. Per-frame code
  must not use `SqRootScript` members (`ObjID`, `LinkDest`...): use `Object.Named`, `sLink(l).dest`.
- Same watcher, for a held pick or key: the highlighted object (`DarkUI.GetHighlightObj()`, what
  the game's reticule uses) gets `clear_item` unless it is locked and either a registered lock or
  something that takes a key or pick (`KeyDst` / `PickCfg` on it or its `Lock` link targets).
  Nothing highlighted: nothing happens.
- Same watcher, for a held pick at a highlighted lock it doesn't fit while a fitting one is carried
  (e.g. the second of two double doors): swaps to the fitting pick, after two checks in a row, and never
  while a lock is being picked (`g_AutoToolPicking`, `FrobToolBegin` to `FrobToolEnd` or unlocked).
- Keys with the `KeeperKey` script (Lost City lever and mask plaque) are destroyed after opening their
  lock, as that script does when the player uses them by hand.
- What is really in hand: after `clear_item` the game keeps reporting the old item
  (`DarkUI.InvItem()`), sends it no `InvDeSelect`, and ignores `DarkUI.InvSelect` on it. So AutoTool
  remembers each key or pick it put away (forgotten again on `InvSelect`, `FrobToolBegin`/`End`, or
  when AutoTool brings it back), treats the hand as empty meanwhile, and brings such a pick back with
  the game's own `inv_select <archetype>` command.
- Wrong pick or key on `FrobToolEnd` (button released): same choice. Picks are never swapped while
  the button is held: that leaves the engine's picking sound looping forever.
- Lock opened (`NowUnlocked` / `PickStateChange`) while a pick or key is held: open the door or lid,
  then send the `clear_item` command, and again a few times over 8 s (`AT_CLEAR_WAITS`). The game can
  ignore it while the use button is still held and sends no event when the button is let go. Only a few
  repeats: a `clear_item` between a press and its release cancels that press. It stops once a press
  reaches a door, chest or lock, if another item gets selected, or if the same one is taken out again.
- A pick fits a stage if its `PickSrc` `PickBits` overlap the lock's `PickCfg` `LockBits <stage+1>`;
  the stage is the lock's `PickState` field `CurTumbler/State`.

## Status
v0.10, 2026-12-21: the Lost City bridge lever is fitted into its socket by itself (pulling it is still up to you); the wrong pick is swapped at another locked door (player report, reproduced with v0.9 at double doors in The Sword); use presses in the 10 s after a lock opened no longer get lost (the hand was cleared 40 times, cancelling presses). Tested in DromEd with real use-button presses in Lost City (original and updated), The Sword and Song of the Caverns; ordinary door picking checked in the Remaster; the lever and the swap at a second door were not tried there.
v0.9, 2026-12-20 (player report): keys now work by themselves on the safe in Thieves' Guild, a locked panel in Song of the Caverns and a metal door in The Sword. Checked by loading the original missions with the patches in DromEd (right door patched, a different mission with the same file name refused) and by comparing the updated missions' data; not yet tried in game.
v0.8, 2026-12-11 (tested in game by user on game build 1.1.7352): fixes the right pick not being selected at a locked door after AutoTool had put that same pick away (at a lamp, an unlocked door, or after a lock opened). The game keeps reporting a put-away item as held (`DarkUI.InvItem()`), sends it no `InvDeSelect`, and ignores `DarkUI.InvSelect` on it; AutoTool now tracks what it put away (cleared again on `InvSelect` or when the tool is used) and brings such a pick back with the game's own `inv_select <archetype>` command. Doors unlocked by levers or scripts no longer swing open just because a put-away pick was still reported as held.
v0.7, 2026-12-11 (tested in game by user on game build 1.1.7352): a held pick or key is put away when you highlight something it can't be used on (buttons, levers, loot, people, unlocked doors...); it stays at locked doors.
v0.6, 2026-12-09 (confirmed working in game by user, The Tainted Mirror mission 2): a carried key always wins. Fixes keys doing nothing right after pickpocketing one (it lands in the hand, and the old code left a held fitting tool alone), and holding a lockpick at a key-only gate (the game refuses the pick without telling scripts; the new watcher puts the pick away).
v0.5, 2026-12-08 (confirmed working in game by user): once a lock opens, the held pick or key is put away (hand emptied) instead of selecting loot.
v0.4, 2026-12-08 (confirmed working in game by user): fixes the lockpick sound looping forever. Cause: swapping picks while the use button is held leaves the engine's picking loop running (neither `Sound.HaltSchema` nor `PickLock.FinishPicking` stops it). Picks are now only swapped on `FrobToolEnd` (button released), and pick fit is computed from `PickSrc.PickBits` & `PickCfg.LockBits N` instead of `PickLock.CheckPick`, which chose the wrong first pick.
v0.3, 2026-12-08 (confirmed working in game by user): when a pick or key unlocks a door/chest, its door or lid opens (`NowUnlocked` / `PickStateChange`); if there is no door, loot is selected to get the pick out of the way.
v0.2, 2026-12-07: lockpick swapping works in game (user confirmed). Keys: InvSelect on a key is ignored by the game, so v0.2 uses the key directly (kKeyUseOpen) and opens doors. Confirmed working in game.
Released on the Steam Workshop 2026-12-07 (id 3852616439).

## License
MIT, see [LICENSE](LICENSE).
