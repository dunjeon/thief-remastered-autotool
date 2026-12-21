// AutoTool for Thief: The Dark Project Remastered
//
// When you try a locked door, chest or lock, this selects the right key from
// your inventory, or the right lockpick. While you pick a lock, it switches
// to the other pick when the next stage needs it. When the lock opens, the
// door or chest lid opens too and the pick or key is put away, so the
// hand is empty again. Picking still takes its normal time.
// Holding a pick or key while highlighting something it can't be used on
// (a button, a lever, loot, an unlocked door...) puts it away, so it doesn't
// get in the way. At a locked door it stays in hand.
//
// Set AT_DEBUG to 0 to stop writing "[AutoTool]" lines to darkscript.log.

const AT_DEBUG = 0;

// Keys and picks put away (by AutoTool's clear_item, or the game's InvDeSelect) and not
// selected again since (InvSelect). DarkUI.InvItem() keeps reporting an item after clear_item
// puts it away, and clear_item sends no InvDeSelect, so InvItem can't be trusted on its own.
g_AutoToolAway <- {};

// The door, chest or lock being picked right now (0: none), from the pick's FrobToolBegin to its
// FrobToolEnd. The game sends no FrobToolEnd when the lock opens, so once it is unlocked it no
// longer counts. Picks must not be swapped while picking (stuck picking sound).
g_AutoToolPicking <- 0;

// The player's use button reached a door, chest or lock since a lock last opened.
g_AutoToolWorldFrob <- false;

// Seconds between repeats of clear_item after a lock opens (see ATClearItem).
AT_CLEAR_WAITS <- [0.25, 0.25, 0.5, 1.0, 2.0, 4.0];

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
			targets.append(sLink(l).dest);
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
			items.append(sLink(l).dest);
		return items;
	}

	// The key or pick (or other item) really in hand: InvItem, unless it was put away.
	function ATHeld()
	{
		local cur = DarkUI.InvItem();
		if (cur != 0 && (cur in ::g_AutoToolAway))
			return 0;
		return cur;
	}

	// clear_item, and remember the item is no longer in hand.
	function ATPutAway(item)
	{
		Debug.Command("clear_item");
		if (item != 0)
			::g_AutoToolAway[item] <- true;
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

	// Some keys are used up: Lost City's bridge lever and Keeper plaque have the KeeperKey script,
	// which destroys the key once it has opened its lock. Using a key by script skips that.
	function ATUsedUp(key)
	{
		foreach (o in [key, Object.Archetype(key)])
		{
			if (!Property.Possessed(o, "Scripts"))
				continue;
			for (local i = 0; i < 4; i++)
			{
				local n = Property.Get(o, "Scripts", "Script " + i);
				if (n != null && n.tostring().tolower() == "keeperkey")
					return true;
			}
		}
		return false;
	}

	// Put a pick in the hand.
	function ATSelect(tool)
	{
		// After clear_item the game still counts the put-away item as selected and ignores
		// InvSelect on it; its own select command (what the F4 key uses) takes it out again.
		if (DarkUI.InvItem() == tool)
		{
			local arch = Object.GetName(Object.Archetype(tool));
			ATLog("selecting put-away " + ATName(tool) + " by command: inv_select " + arch);
			Debug.Command("inv_select", arch);
			// the game sends no InvSelect for this, so mark it as in hand here
			if (tool in ::g_AutoToolAway)
				delete ::g_AutoToolAway[tool];
			return;
		}
		ATLog("selecting " + ATName(tool));
		DarkUI.InvSelect(tool);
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
		local opened = false;
		foreach (t in ATLockTargets(obj))
		{
			if (Locked.IsLocked(t) && Key.TryToUseKey(tool, t, eKeyUse.kKeyUseCheck))
			{
				ATLog("using " + ATName(tool) + " on " + ATName(t));
				Key.TryToUseKey(tool, t, eKeyUse.kKeyUseOpen);
				if (!Locked.IsLocked(t))
					opened = true;
			}
		}
		if (opened && ATUsedUp(tool))
		{
			ATLog("used up: " + ATName(tool));
			Object.Destroy(tool);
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
	// The game can ignore clear_item while the use button is still held and
	// sends no event when it is let go after a lock opens, so it is sent again
	// a few times. Only a few: a clear_item between a press and its release
	// cancels that press (at 40 repeats, many presses after a lock opened did nothing).
	// Stops early once a press reaches a door, chest or lock (g_AutoToolWorldFrob: the hand is
	// empty then), if the player picks another item, or if this one is taken out again (no
	// longer in g_AutoToolAway). DarkUI.InvItem() keeps reporting the old item after a clear.
	function ATClearItem(item, n)
	{
		local cur = DarkUI.InvItem();
		if (cur != item || !(ATIsPick(cur) || ATIsKey(cur)) || n > AT_CLEAR_WAITS.len())
			return;
		if (n == 0)
			::g_AutoToolWorldFrob = false;
		else if (::g_AutoToolWorldFrob)
			return;
		// taken out again since the last try (selected, used, or brought out for the next lock)
		if (n > 0 && !(item in ::g_AutoToolAway))
		{
			ATLog("lock open: " + ATName(item) + " taken out again, stop putting it away");
			return;
		}
		if (n == 0)
			ATLog("lock open, clearing held item " + ATName(cur));
		ATPutAway(cur);
		if (n < AT_CLEAR_WAITS.len())
			SetOneShotTimer("AutoToolClear", AT_CLEAR_WAITS[n], item * 100 + n + 1);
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
		ATClearItem(DarkUI.InvItem(), 0);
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
		if (ATHeld() == tool)
			return;
		ATSelect(tool);
	}
}

// On doors, containers and locks.
class AutoToolLock extends AutoToolBase
{
	// Put this lock on the list the lockpick watcher checks (see AutoToolAim).
	function OnBeginScript()
	{
		AutoToolAimRegister();
		if ("autotool_locks" in ::ND)
			::ND.autotool_locks[self] <- true;
	}

	function OnFrobWorldBegin()
	{
		if (ATIsPlayer(message().Frobber))
			::g_AutoToolWorldFrob = true;
	}

	// The player tried the lock (with an empty hand or with an item).
	function OnFrobWorldEnd()
	{
		local m = message();
		if (!ATIsPlayer(m.Frobber) || !ATIsLocked(self))
			return;
		local cur = ATHeld();
		if (AT_DEBUG)
			ATLog("frob " + ATName(self) + ": InvItem " + DarkUI.InvItem() + ", held " + cur);
		// A matching key always wins (instant, no picking): the one in hand, or one from the
		// inventory, even when the player holds a pick that would work. Frobbing a door doesn't
		// use the key in hand (a key picked up goes straight into the hand), so use it here.
		// Holding the right pick and no key fits: the player picks with the use button, leave it.
		local tool = (cur != 0 && ATIsKey(cur) && ATKeyFits(cur, self)) ? cur : ATChooseTool(m.Frobber, self);
		if (cur != 0 && ATIsPick(cur) && ATToolFits(cur, self) && !ATIsKey(tool))
			return;
		ATLog("tried locked " + ATName(self) + ", holding " + (cur ? ATName(cur) : "nothing") + ", best tool " + tool);
		if (tool != 0)
			ATApplyTool(tool, self);
	}

	// The lock opened. Only act if the player is holding a pick or key, so
	// doors unlocked by levers or scripts elsewhere don't swing open.
	function ATDone()
	{
		local cur = ATHeld();
		if (!(ATIsPick(cur) || ATIsKey(cur)) || IsDataSet("AutoToolDone"))
			return;
		SetData("AutoToolDone", 1);
		SetOneShotTimer("AutoToolDone", 0.2);
	}

	function OnNowUnlocked()
	{
		ATLog("now unlocked " + ATName(self) + ", InvItem " + DarkUI.InvItem() + ", held " + ATHeld());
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
		ATInHand();
		if (ATIsPlayer(message().Frobber))
			::g_AutoToolPicking = 0;
		ATCheck();
	}

	// Being used, so it is in hand, however it got there.
	function OnFrobToolBegin()
	{
		ATInHand();
		if (ATIsPlayer(message().Frobber) && ATIsPick(self))
			::g_AutoToolPicking = message().DstObjId;
	}

	function ATInHand()
	{
		if (ATIsPlayer(message().Frobber) && (self in ::g_AutoToolAway))
		{
			ATLog("in use, so in hand: " + ATName(self));
			delete ::g_AutoToolAway[self];
		}
	}

	// The game took this key or pick out / put it away: keep track, InvItem doesn't.
	function OnInvSelect()
	{
		ATLog("selected " + ATName(self));
		if (self in ::g_AutoToolAway)
			delete ::g_AutoToolAway[self];
	}

	function OnInvDeSelect()
	{
		ATLog("put away " + ATName(self));
		::g_AutoToolAway[self] <- true;
	}
}

// ---------------------------------------------------------------------------------------------
// Lockpick watcher. The game silently refuses a lockpick on a lock it doesn't fit (a key-only
// gate, say): no script hears the button press. So while a pick is held, look for a locked door
// or chest within reach in front of the player that a key in the inventory opens, and put the
// pick away: with an empty hand the use button frobs it, and AutoToolLock uses the key.
// Runs on the Remaster's per-frame player core (like other HUD mods); off without it.
const AT_AIM_EVERY = 150;     // ms between checks
const AT_AIM_REACH = 7.0;     // feet from the eye to the lock object's centre
const AT_AIM_COS = 0.5;       // must be within 60 degrees of where the player looks

class AutoToolAim
{
	m_name = "AutoToolAim";
	m_last = -100000;
	m_lastLog = -100000;
	m_lastCleared = -100000;

	// the lock helpers, shared with the object scripts (they don't need an object script)
	ATLog = AutoToolBase.ATLog;
	ATName = AutoToolBase.ATName;
	ATLockTargets = AutoToolBase.ATLockTargets;
	ATIsLocked = AutoToolBase.ATIsLocked;
	ATPickStage = AutoToolBase.ATPickStage;
	ATInventory = AutoToolBase.ATInventory;
	ATIsKey = AutoToolBase.ATIsKey;
	ATIsPick = AutoToolBase.ATIsPick;
	ATHeld = AutoToolBase.ATHeld;
	ATPutAway = AutoToolBase.ATPutAway;
	ATKeyFits = AutoToolBase.ATKeyFits;
	ATPickFits = AutoToolBase.ATPickFits;
	ATChooseTool = AutoToolBase.ATChooseTool;
	ATSelect = AutoToolBase.ATSelect;

	m_failed = false;

	// never let an error here break the other per-frame handlers (HUD mods etc.)
	function OnFrameUpdate(deltaTime = 0.0)
	{
		if (m_failed)
			return;
		try
		{
			Watch();
		}
		catch (e)
		{
			m_failed = true;
			print("[AutoTool] lockpick watcher stopped: " + e);
		}
	}

	// Holding a pick or key while highlighting something it can't be used on: put it away, so
	// it doesn't get in the way of using that thing (a button won't push with a pick out).
	// AutoTool brings out the right key or pick by itself when a locked door is used, so the
	// tool in hand is never needed. The tool stays at:
	//  - a locked door, chest or lock (trying it gives the game's own feedback; the key-only
	//    lock check below still puts a pick away where a carried key opens it);
	//  - anything else that takes a key or pick (KeyDst / PickCfg, e.g. a mission's special
	//    lock object).
	// Highlighting nothing does nothing.
	// Kept apart from the rest so a failure here can't stop the key-only-lock check.
	m_hlFailed = false;
	m_lastHlLog = -100000;

	function ATTakesTool(obj)
	{
		foreach (t in ATLockTargets(obj))
			if (Property.Possessed(t, "KeyDst") || Property.Possessed(t, "PickCfg"))
				return true;
		return false;
	}

	function ATKeepTool(hl)
	{
		if ((hl in ::ND.autotool_locks) && ATIsLocked(hl))
			return true;
		return ATIsLocked(hl) && ATTakesTool(hl);
	}

	function ClearAtHighlight(cur, now)
	{
		if (m_hlFailed)
			return false;
		try
		{
			local hl = DarkUI.GetHighlightObj();
			if (hl == 0 || !Object.Exists(hl))
			{
				if (AT_DEBUG && now - m_lastHlLog > 1000)
				{
					m_lastHlLog = now;
					ATLog("aim: holding " + ATName(cur) + ", nothing highlighted");
				}
				return false;
			}
			local keep = ATKeepTool(hl);
			if (AT_DEBUG && now - m_lastHlLog > 1000)
			{
				m_lastHlLog = now;
				ATLog("aim: holding " + ATName(cur) + ", highlighted " + ATName(hl)
					+ ", lock " + (hl in ::ND.autotool_locks) + ", locked " + ATIsLocked(hl)
					+ ", takes key/pick " + ATTakesTool(hl) + ", keep " + keep);
			}
			if (keep)
				return false;
			if (now - m_lastCleared >= 400 || now < m_lastCleared)
			{
				m_lastCleared = now;
				ATLog("holding " + ATName(cur) + " at " + ATName(hl) + ": not usable there, putting it away");
				ATPutAway(cur);
			}
			return true;
		}
		catch (e)
		{
			m_hlFailed = true;
			print("[AutoTool] highlight check stopped: " + e);
		}
		return false;
	}

	// Holding a pick that doesn't fit the highlighted lock while carrying one that does (at the
	// second of two double doors, say): the game refuses it without telling scripts, so swap here.
	// Seen on two checks in a row first, so the normal swap on FrobToolEnd goes first.
	// Never while a lock is being picked (see g_AutoToolPicking).
	m_swapFailed = false;
	m_swapLock = 0;

	function SwapAtHighlight(cur)
	{
		if (m_swapFailed)
			return false;
		try
		{
			local seen = m_swapLock;
			m_swapLock = 0;
			local hl = DarkUI.GetHighlightObj();
			local busy = ::g_AutoToolPicking;
			if (busy != 0 && Object.Exists(busy) && ATIsLocked(busy))
				return false;
			if (hl == 0 || !Object.Exists(hl)
				|| !(hl in ::ND.autotool_locks) || !ATIsLocked(hl) || ATPickFits(cur, hl))
				return false;
			local tool = ATChooseTool(Object.Named("Player"), hl);
			if (tool == cur || !ATIsPick(tool))
				return false;
			if (seen != hl)
			{
				m_swapLock = hl;
				return false;
			}
			ATLog("holding " + ATName(cur) + " at " + ATName(hl) + ", which needs the other pick");
			ATSelect(tool);
			return true;
		}
		catch (e)
		{
			m_swapFailed = true;
			print("[AutoTool] pick swap check stopped: " + e);
		}
		return false;
	}

	function Watch()
	{
		local now = Engine.SimTime();
		if (now - m_last < AT_AIM_EVERY && now >= m_last)
			return;
		m_last = now;
		local cur = ATHeld();
		if (!ATIsPick(cur) && !ATIsKey(cur))
			return;
		if (ClearAtHighlight(cur, now))
			return;
		if (!ATIsPick(cur))
			return;
		if (SwapAtHighlight(cur))
			return;
		local player = Object.Named("Player");
		local eye = Camera.GetPosition();
		local h = Camera.GetFacing().z * PI / 180.0;
		local fx = cos(h), fy = sin(h);
		local log = AT_DEBUG && now - m_lastLog > 1000;
		local n = 0, best = null, bestD = 1e9;
		foreach (lock, _ in ::ND.autotool_locks)
		{
			n++;
			if (!Object.Exists(lock))
				continue;
			local d = Object.Position(lock) - eye;
			local dist = d.Length();
			if (dist > AT_AIM_REACH)
				continue;
			local flat = sqrt(d.x * d.x + d.y * d.y);
			local c = flat > 0.01 ? (d.x * fx + d.y * fy) / flat : 1.0;
			if (log)
				ATLog("aim: near " + ATName(lock) + " dist " + dist + " cos " + c + " locked " + ATIsLocked(lock));
			if (c < AT_AIM_COS || !ATIsLocked(lock))
				continue;
			local tool = ATChooseTool(player, lock);
			if (!ATIsKey(tool))
				continue;
			if (dist < bestD)
			{
				best = lock;
				bestD = dist;
			}
		}
		if (log)
		{
			m_lastLog = now;
			ATLog("aim: holding " + ATName(cur) + ", " + n + " locks listed, player " + player
				+ ", eye " + eye + ", heading " + Camera.GetFacing().z + ", target " + best);
		}
		if (best == null || (now - m_lastCleared < 400 && now >= m_lastCleared))
			return;
		m_lastCleared = now;
		ATLog("holding " + ATName(cur) + " at " + ATName(best) + ", which a key opens: putting the pick away");
		ATPutAway(cur);
	}
}

g_AutoToolAim <- AutoToolAim();

function AutoToolAimRegister()
{
	if (!("ND" in getroottable()) || !("g_PlayerCore" in ::ND))
		return;
	if ("autotool_locks" in ::ND)
		return;
	::ND.autotool_locks <- {};
	::ND.g_PlayerCore.AddHandler(::g_AutoToolAim);
	print("[AutoTool] lockpick watcher on");
}
