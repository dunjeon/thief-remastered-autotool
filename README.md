# AutoTool — Thief: The Dark Project Remastered

Try a locked door, chest or lock and the right item gets selected for you:
- the matching **key**, if you carry it;
- otherwise the right **lockpick** for the current stage.

While you pick, it swaps to the other pick when the next stage needs it.
Nothing opens by itself. You still use the item, and picking takes its normal time.

## Files
- `src/dbmods/autotool.dml`: adds the scripts to `Door`, `Container`, `Locks` (via
  `AutoToolLockScript`) and to `Key`, `LockPick` (via `AutoToolToolScript`) as metaproperties.
- `src/sq_scripts/autotool.nut`: the Squirrel scripts (`AutoToolLock`, `AutoToolTool`).
- `build.sh [install]`: packs `build/autotool.kpf` (stored zip) and copies it to `<game>/mods/`.

## Install
`./build.sh install`, then make sure `+kpf:/mods/autotool` is on the `mod_path` line in
`Saved Games/Nightdive Studios/Thief Remastered/cam_mod.ini` (or enable it in the Mods menu).

## Debug
Logging is off by default (`AT_DEBUG = 0`). Set `AT_DEBUG = 1` and rebuild to write lines starting with `[AutoTool]` to `darkscript.log` in the same
Saved Games folder. Script compile errors show up there too.

## How it works
- Door/chest/lock gets `FrobWorldEnd` from the player while locked: pick the best tool; keys are used at once (InvSelect ignores keys), picks are selected
  (`Key.TryToUseKey(..., kKeyUseCheck)`, then `PickLock.CheckPick(pick, lock, stage)`), then
  `DarkUI.InvSelect` it 0.05 s later.
- Wrong pick on `FrobToolBegin` or wrong key on `FrobToolEnd`: same choice.
- `PickStateChange` on the lock: if the held pick doesn't fit the new stage, select the other one.
- Stage comes from the lock's `PickState` field `CurTumbler/State` (not yet verified in game).

## Status
v0.3, 2026-12-08 (confirmed working in game by user): when a pick or key unlocks a door/chest, its door or lid opens (`NowUnlocked` / `PickStateChange`); if there is no door, loot is selected to get the pick out of the way.
v0.2, 2026-12-07: lockpick swapping works in game (user confirmed). Keys: InvSelect on a key is ignored by the game, so v0.2 uses the key directly (kKeyUseOpen) and opens doors. Confirmed working in game.
Released on the Steam Workshop 2026-12-07 (id 3852616439).

## License
MIT, see [LICENSE](LICENSE).
