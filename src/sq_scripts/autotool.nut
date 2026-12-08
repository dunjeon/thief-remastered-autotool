// AutoTool for Thief: The Dark Project Remastered
//
// When you try a locked door, chest or lock, this selects the right key from
// your inventory, or the right lockpick. While you pick a lock, it switches
// to the other pick when the next stage needs it. When the lock opens, the
// door or chest lid opens too and the pick or key is put away, so the
// hand is empty again. Picking still takes its normal time.
//
// Set AT_DEBUG to 0 to stop writing "[AutoTool]" lines to darkscript.log.

const AT_DEBUG = 0;

class AutoToolBase extends SqRootScript
{
	function ATLog(s)
	{
		if (AT_DEBUG)
			print("[AutoTool] " + s);
	}

	function ATIsPlayer(obj)
	{
		return obj != 0 && Object.InheritsFrom(obj, ObjID("Avatar"));
	}

	function ATName(obj)
	{
		return "" + obj + " " + Object.GetName(Object.Archetype(obj));
	}

	// The object itself plus any separate lock objects it is linked to.
	function ATLockTargets(obj)
	{
		local targets = [obj];
		foreach (l in Link.GetAll("Lock", obj))
			targets.append(LinkDest(l));
		return targets;
	}

	function ATIsLocked(obj)
	{
		foreach (t in ATLockTargets(obj))
			if (Locked.IsLocked(t))
				return true;
		return false;
	}

	// Which pick stage the lock is at (0, 1, 2). 0 if picking hasn't started.
	function ATPickStage(lock)
	{
		if (!Property.Possessed(lock, "PickState"))
			return 0;
		local v = Property.Get(lock, "PickState", "CurTumbler/State");
		ATLog("PickState " + ATName(lock) + ": CurTumbler/State " + v
			+ ", Pin " + Property.Get(lock, "PickState", "Pin")
			+ ", Done " + Property.Get(lock, "PickState", "Done"));
		if (v == null)
			return 0;
		return v.tointeger();
	}

	function ATInventory(owner)
	{
		local items = [];
		foreach (l in Link.GetAll("Contains", owner))
			items.append(LinkDest(l));
		return items;
	}

	function ATIsKey(obj)  { return obj != 0 && Property.Possessed(obj, "KeySrc"); }
	function ATIsPick(obj) { return obj != 0 && Property.Possessed(obj, "PickSrc"); }

	function ATKeyFits(key, obj)
	{
		foreach (t in ATLockTargets(obj))
			if (Locked.IsLocked(t) && Key.TryToUseKey(key, t, eKeyUse.kKeyUseCheck))
				return true;
		return false;
	}

	function ATPickFits(pick, obj, stage = null)
	{
		foreach (t in ATLockTargets(obj))
		{
			if (!Locked.IsLocked(t) || !Property.Possessed(t, "PickCfg"))
				continue;
			local s = (stage == null) ? ATPickStage(t) : stage;
			if (s < 0 || s > 2)
				s = 0;
			local lockBits = Property.Get(t, "PickCfg", "LockBits " + (s + 1));
			local pickBits = Property.Get(pick, "PickSrc", "PickBits");
			if (lockBits == null || pickBits == null)
				continue;
			ATLog("fit " + ATName(pick) + " bits " + pickBits + " vs " + ATName(t)
				+ " stage " + s + " bits " + lockBits);
			if ((pickBits.tointeger() & lockBits.tointeger()) != 0)
				return true;
		}
		return false;
	}

	// Best tool in the owner's inventory for this lock: a matching key first,
	// otherwise a pick that works on the current stage. 0 if nothing fits.
	function ATChooseTool(owner, obj, stage = null)
	{
		local inv = ATInventory(owner);
		foreach (o in inv)
			if (ATIsKey(o) && ATKeyFits(o, obj))
				return o;
		foreach (o in inv)
			if (ATIsPick(o) && ATPickFits(o, obj, stage))
				return o;
		return 0;
	}

	function ATToolFits(tool, obj, stage = null)
	{
		if (ATIsKey(tool))
			return ATKeyFits(tool, obj);
		if (ATIsPick(tool))
			return ATPickFits(tool, obj, stage);
		return false;
	}

	// Keys: the game won't let a script select a key, so use the key on the
	// lock directly, then open the door a moment later.
	// Picks: select the pick a moment later, outside of the frob handling.
	function ATApplyTool(tool, obj)
	{
		if (!ATIsKey(tool))
		{
			SetOneShotTimer("AutoToolSelect", 0.05, tool);
			return;
		}
		foreach (t in ATLockTargets(obj))
		{
			if (Locked.IsLocked(t) && Key.TryToUseKey(tool, t, eKeyUse.kKeyUseCheck))
			{
				ATLog("using " + ATName(tool) + " on " + ATName(t));
				Key.TryToUseKey(tool, t, eKeyUse.kKeyUseOpen);
			}
		}
		SetOneShotTimer(obj, "AutoToolOpen", 0.1);
	}

	function ATIsDoor(obj)
	{
		return Property.Possessed(obj, "RotDoor") || Property.Possessed(obj, "TransDoor");
	}

	// This object plus the doors/chests that use it as their lock.
	function ATOpenTargets(obj)
	{
		local targets = [obj];
		foreach (l in Link.GetAll("Lock", 0, obj))
			targets.append(sLink(l).source);
		return targets;
	}

	// Put the held pick or key away: the hand is empty again, so using the
	// door, chest or anything else afterwards just does what it normally does.
	// The game ignores clear_item while the use button is still held and
	// sends no event when it is let go after a lock opens, so clear_item is
	// sent every 0.25 s for 10 s. DarkUI.InvItem() keeps reporting the old
	// item after a clear, so stop early only if the player picks another item.
	function ATClearItem(item, tries)
	{
		local cur = DarkUI.InvItem();
		if (cur != item || !(ATIsPick(cur) || ATIsKey(cur)) || tries <= 0)
			return;
		if (tries == 40)
			ATLog("lock open, clearing held item " + ATName(cur));
		Debug.Command("clear_item");
		SetOneShotTimer("AutoToolClear", 0.25, item * 100 + tries - 1);
	}

	// The lock is open: open the door or chest lid and empty the hand.
	function ATFinish(obj)
	{
		foreach (t in ATOpenTargets(obj))
		{
			if (ATIsDoor(t) && !Locked.IsLocked(t))
			{
				ATLog("unlocked, opening " + ATName(t));
				Door.OpenDoor(t);
			}
		}
		ATClearItem(DarkUI.InvItem(), 40);
	}

	function OnTimer()
	{
		if (message().name == "AutoToolOpen")
		{
			if (!ATIsLocked(self) && ATIsDoor(self))
				Door.OpenDoor(self);
			return;
		}
		if (message().name == "AutoToolDone")
		{
			ATFinish(self);
			return;
		}
		if (message().name == "AutoToolClear")
		{
			local d = message().data.tointeger();
			ATClearItem(d / 100, d % 100);
			return;
		}
		if (message().name != "AutoToolSelect")
			return;
		local tool = message().data.tointeger();
		if (tool == 0 || Link.GetOne("Contains", 0, tool) == 0)
			return;
		if (DarkUI.InvItem() == tool)
			return;
		local cur = DarkUI.InvItem();
		ATLog("selecting " + ATName(tool));
		DarkUI.InvSelect(tool);
	}
}

// On doors, containers and locks.
class AutoToolLock extends AutoToolBase
{
	// The player tried the lock (with an empty hand or with an item).
	function OnFrobWorldEnd()
	{
		local m = message();
		if (!ATIsPlayer(m.Frobber) || !ATIsLocked(self))
			return;
		local cur = DarkUI.InvItem();
		if (cur != 0 && ATToolFits(cur, self))
			return;
		local tool = ATChooseTool(m.Frobber, self);
		ATLog("tried locked " + ATName(self) + ", holding " + (cur ? ATName(cur) : "nothing") + ", best tool " + tool);
		if (tool != 0)
			ATApplyTool(tool, self);
	}

	// The lock opened. Only act if the player is holding a pick or key, so
	// doors unlocked by levers or scripts elsewhere don't swing open.
	function ATDone()
	{
		local cur = DarkUI.InvItem();
		if (!(ATIsPick(cur) || ATIsKey(cur)) || IsDataSet("AutoToolDone"))
			return;
		SetData("AutoToolDone", 1);
		SetOneShotTimer("AutoToolDone", 0.2);
	}

	function OnNowUnlocked()
	{
		ATLog("now unlocked " + ATName(self) + ", holding " + DarkUI.InvItem());
		ATDone();
	}

	function OnNowLocked()
	{
		ClearData("AutoToolDone");
	}

	// A pick stage was finished (or picking state changed).
	function OnPickStateChange()
	{
		local m = message();
		local stage = ATPickStage(self);
		ATLog("pick state " + ATName(self) + ": " + m.prevstate + " -> " + m.currentstate
			+ ", stage " + stage + ", locked " + ATIsLocked(self));
		if (!ATIsLocked(self))
		{
			ATDone();
			return;
		}
		// No pick swap here: the player may still be holding the button.
		// The right pick is selected on FrobToolEnd instead.
	}
}

// On keys and lockpicks.
class AutoToolTool extends AutoToolBase
{
	function ATCheck()
	{
		local m = message();
		local target = m.DstObjId;
		if (!ATIsPlayer(m.Frobber) || target == 0 || !ATIsLocked(target))
			return;
		if (ATToolFits(self, target))
			return;
		local tool = ATChooseTool(m.Frobber, target);
		ATLog("wrong tool " + ATName(self) + " on " + ATName(target) + ", best tool " + tool);
		if (tool != 0 && tool != self)
			ATApplyTool(tool, target);
	}

	// Keys: after the key was tried. Picks: only once the button is let go.
	// Swapping a pick while it is in use leaves the engine's picking sound
	// looping forever, so never do that.
	function OnFrobToolEnd()
	{
		ATCheck();
	}
}
