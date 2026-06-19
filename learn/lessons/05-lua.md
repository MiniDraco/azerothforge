<!-- pass2-complete -->
# Lua Events & NPCs (Eluna)

Static content — items, creatures, textures — is the *furniture* of your world. **Behavior** is what makes it
feel alive: NPCs that talk and act, custom commands, timed world events, boss fights that do more than stand
still. On a 3.3.5 core you get all of that without touching C++ or recompiling, thanks to **Eluna** — a Lua
scripting engine bolted onto the server. You drop a `.lua` file into a folder, type `.reload eluna`, and your
code is *live on a running realm*. This lesson is the complete tour: where Eluna lives, the full catalogue of
events you can hook, the register functions, timers, the most-used object methods, and five fully worked
scripts you can drop in today.

> **The one idea to hold onto:** Eluna lets you say *"when X happens in the world, run this Lua."* Everything
> else — gossip menus, boss AI, mailing rewards — is just choosing the right **event** to hook and calling the
> right **methods** on the player/creature/object you're handed.

![How an Eluna script runs: an in-game event fires, the Eluna engine matches it against your registered hooks, your Lua function runs, and object methods change the world — the server always decides, never the client](assets/05-lua.svg)

⬇ Downloadable scripts for this lesson (drop into `lua_scripts/`):
[teleporter+buffer NPC](files/05-lua-teleporter-buffer.lua) ·
[chat command](files/05-lua-chat-command.lua) ·
[timed world event + login welcome](files/05-lua-world-events.lua) ·
[boss AI](files/05-lua-boss-ai.lua) ·
[mailing rewards](files/05-lua-mail-reward.lua) ·
[full walkthrough script](files/05-lua-questgiver-walkthrough.lua) ·
[walkthrough SQL](files/05-lua-questgiver-walkthrough.sql)

> 💡 **Prereqs:** read [Engine Setup](#01-engine) for where your server files live and [Creatures](#04-creature)
> for how to make the NPC entries these scripts attach to. When Eluna isn't enough for a full raid encounter,
> compare it with [SmartAI](#08-smartai) (data-driven, no code) and [C++ scripting](#20-cpp) (maximum power).

---

## What Eluna is, and where it lives

**Eluna** is an embedded Lua 5.x engine that ships as a module/integration for the major 3.3.5 cores. It exposes
the server's objects (Player, Creature, GameObject, Item, the World itself) to Lua, and lets you attach Lua
functions to **events** the server raises. Your scripts run *inside the worldserver process*, so they are fully
**server-authoritative** — they see the real game state, not whatever a client claims.

| Thing | Where it is | Notes |
|---|---|---|
| **AzerothCore** | needs the **`mod-eluna`** module compiled in | scripts in `lua_scripts/` (Docker: `env/dist/etc/lua_scripts/`) |
| **TrinityCore** | Eluna is **integrated** (TrinityCore/Eluna fork) or added as a patch | same `lua_scripts/` folder idea |
| **Script folder** | `lua_scripts/` next to `worldserver` | every `.lua` in here (recursively) loads on startup |
| **Config** | `Eluna.Enabled`, `Eluna.ScriptPath`, `Eluna.AutoReload`, `Eluna.BytecodeCache`, `Eluna.TraceBack` | on AC these live in `mod_LUAEngine.conf`; on TC in `worldserver.conf` |
| **Hot reload** | `.reload eluna` in console or in-game as GM | re-runs every script; no server restart |
| **Logs / debug** | server console (`worldserver` window/log) | `print(...)` and errors show here |

**In this ModKit:** author your scripts in `20-source/lua/`. `build.ps1` copies them to
`server-deploy/lua/`, which you then place into the realm's `lua_scripts/`. Keeping them in `20-source/` means
they're version-controlled alongside your SQL and art (see the [build pipeline](#01-engine)).

> 💡 **Tip — one file per feature.** Name files for what they do: `teleporter.lua`, `events.lua`,
> `wolf-ai.lua`. Eluna loads them all; small focused files are far easier to reload-and-debug than one giant
> script.

> ⚠️ **AC vs TC:** the Eluna *API is the same* on both cores — the same function names, the same event ids.
> Only two things differ: the **install path** (module vs integrated) and a handful of newer methods that exist
> on one core's Eluna fork but not the other. When in doubt, check the
> [Eluna API docs](https://elunaluaengine.github.io/) — they note core availability per method.

> 📸 *Screenshot slot: the lua_scripts/ folder with a few .lua files, and the worldserver console after `.reload eluna` showing "Eluna ... scripts loaded" -> save as assets/shots/05-lua-reload.png*

---

## The hot-reload loop (how you actually work)

This loop is *why* Eluna is the most fun part of server modding:

1. **Edit** the `.lua` (or author in `20-source/lua/` and run `build.ps1`).
2. **`.reload eluna`** in the worldserver console or in-game as a GM.
3. **Test** in seconds — talk to the NPC, type the command, wait for the timer.
4. **`print("here", value)`** to dump state to the console while you debug.
5. Repeat. No compile, no restart.

> ⚠️ **`.reload eluna` resets global timers.** `CreateLuaEvent` timers (below) are wiped and re-created on every
> reload — so a "fires every 60 min" timer restarts its clock each time you reload. Fine while developing;
> just be aware on a live realm.

---

## The event model

Eluna events come in families, each registered with its own function and identified by a numeric **event id**.
You write a Lua function with the right parameters, then **register** it for an entity + event id:

```lua
RegisterPlayerEvent(3, function(event, player) ... end)   -- 3 = ON_LOGIN
```

The first parameter of your function is always the event id; the rest depend on the family (a player event
hands you a `player`; a creature event hands you a `creature` and often a `target`). The tables below are the
catalogue you'll reach for constantly.

### Player events — `RegisterPlayerEvent(eventId, fn)`

Global hooks: they fire for **every** player on the realm. (Ids match Eluna's `PLAYER_EVENT_*` enum.)

| Id | Event | Fires when… | Why / example |
|---|---|---|---|
| 1 | ON_CHARACTER_CREATE | a new character is created | give a starter kit; log new players |
| 3 | **ON_LOGIN** | a player enters the world | welcome message, login buff, MOTD, daily reset |
| 4 | ON_LOGOUT | a player leaves the world | save custom state, "see you" broadcast |
| 5 | ON_SPELL_CAST | a player casts a spell | custom spell effects, anti-exploit checks |
| 6 | ON_KILL_PLAYER | a player kills another player | PvP bounty/announce, honor tweaks |
| 7 | ON_KILL_CREATURE | a player kills a creature | custom kill credit, drop tokens, tracking |
| 8 | **ON_QUEST_COMPLETE** | a quest is turned in | mail a reward, advance a story flag |
| 9 | ON_KILLED_BY_CREATURE | a player dies to a creature | death counters, "corpse run" hints |
| 13 | ON_FIRST_LOGIN | a character logs in the very first time | one-time tutorial, free hearthstone item |
| 14 | ON_REPOP / ON_RELEASE | player releases spirit | custom graveyard, res sickness rules |
| 16 | ON_SAVE | the player is saved to DB | persist custom data alongside the save |
| 17 | ON_BIND_TO_INSTANCE | bound to a saved instance | lockout messaging |
| 23 | ON_MAP_CHANGE | player changes map | zone-entry effects, phasing setup |
| 25 | ON_GIVE_XP | XP is about to be granted | XP-rate events, "double XP weekend" |
| 26 | ON_LEVEL_CHANGE | player levels up | level rewards, announce, unlock gates |
| 27 | ON_MONEY_CHANGE | gold gained/lost | economy logging, anti-dupe checks |
| 28 | ON_REPUTATION_CHANGE | rep gained/lost | rep events, custom faction logic |
| 29 | ON_TALENTS_CHANGE | talents changed | re-apply custom passives |
| 30 | **ON_ACHIEVEMENT** (ON_ACHIEVEMENT_COMPLETE) | an achievement is earned | title/mount rewards, server-first announce |
| 31 | **ON_QUEST_ACCEPT** | a quest is accepted | spawn an escort, start a timer, set phase |
| 36 | ON_DUEL_REQUEST | a duel is requested | dueling rules/zones |
| 37 | ON_DUEL_START | a duel begins | arena-style buffs/heals |
| 38 | ON_DUEL_END | a duel ends | reward winner, reset HP |
| 42 | **ON_COMMAND** | player types a (non-core) command | custom `.commands`, event triggers |
| 43 | ON_CHAT | a player sends a chat message | word filter, chat commands, RP triggers |
| 44 | ON_GROUP_CHAT | party/raid chat | group-only commands |
| 45 | ON_GUILD_CHAT | guild chat | guild perks/announcements |
| 46 | ON_CHANNEL_CHAT | channel chat | channel moderation |
| 49 | ON_EMOTE | player emotes | RP rewards, NPC reactions |
| 51 | ON_LEARN_SPELL | learns a spell | grant linked custom spells |
| 53 | ON_LOOT_ITEM | loots an item | custom loot tracking, tokens |
| 56 | ON_EQUIP | equips an item | set bonuses, transmog logic |

> 💡 The exact id-to-name mapping is stable across Eluna versions, but **always confirm against the
> [API docs](https://elunaluaengine.github.io/)** — they list every `PLAYER_EVENT_*` constant. In your code you
> can also use the constant directly if your build exposes it (e.g. `RegisterPlayerEvent(PLAYER_EVENT_ON_LOGIN, fn)`),
> which is more readable than a bare `3`.

### Creature events — `RegisterCreatureEvent(entry, eventId, fn)`

These bind to a **creature_template entry**, so they fire only for that NPC type. Great for boss AI and special
NPCs. Your function is handed `(event, creature, ...)`.

| Id | Event | Fires when… | Why / example |
|---|---|---|---|
| 1 | **ON_ENTER_COMBAT** | the creature enters combat | start ability timers, yell a pull line |
| 2 | ON_LEAVE_COMBAT | combat ends / it evades | `creature:RemoveEvents()` to reset |
| 3 | ON_TARGET_DEATH | its target dies | switch target, taunt logic |
| 4 | **ON_DIED** | the creature dies | drop a chest, announce, clean up timers |
| 5 | ON_SPAWN | it spawns | set initial waypoints, auras, scale |
| 6 | ON_REACH_WP | reaches a waypoint | branch patrol routes, trigger ambush |
| 7 | ON_AIUPDATE | every AI tick (≈ per server tick) | **heavy — avoid** (see gotchas) |
| 8 | ON_RECEIVE_EMOTE | a player emotes at it | reactive RP NPCs |
| 9 | **ON_DAMAGE_TAKEN** | it takes damage | phase at HP %, shields, threat tweaks |
| 11 | ON_DAMAGE_DEALT | it deals damage | lifesteal, on-hit procs |
| 19 | ON_DUMMY_EFFECT | a spell dummy effect hits it | custom spell-driven mechanics |
| 27 | ON_ADD | added to the world / map | per-instance setup |

> ⚠️ Some Eluna builds register **gossip on creatures** through the *creature event* family while others use the
> dedicated `RegisterCreatureGossipEvent` (next section). Use the gossip-specific function below — it's the
> portable choice on both AC and TC.

### Creature gossip events — `RegisterCreatureGossipEvent(entry, eventId, fn)`

The talk-menu family. The NPC needs `npcflag = 1` (gossip) in its `creature_template`.

| Id | Event | Fires when… | Function gets |
|---|---|---|---|
| 1 | **GOSSIP_ON_HELLO** | a player right-clicks the NPC | `(event, player, creature)` — build the menu here |
| 2 | **GOSSIP_ON_SELECT** | a player clicks a menu line | `(event, player, creature, sender, intid, code)` — act on `intid` |

There are matching `RegisterGameObjectGossipEvent` and `RegisterItemGossipEvent` for clickable objects/items
with menus.

### GameObject events — `RegisterGameObjectEvent(entry, eventId, fn)`

Bind to a **gameobject_template entry** (chests, levers, doors, custom clickies — see [GameObjects](#11-gameobjects)).

| Id | Event | Fires when… | Why / example |
|---|---|---|---|
| 6 | ON_SPAWN | the object spawns | set state, link to an event |
| 10 | ON_DUMMY_EFFECT | hit by a spell dummy | puzzle mechanics |
| 11 | **ON_QUEST_ACCEPT** | quest accepted from the object | object-given quests |
| 13 | ON_GOSSIP_HELLO | object with a gossip menu is used | object menus |
| **14** | **ON_USE** | a player clicks/uses the object | teleporter pads, levers, custom buttons |
| 15 | ON_QUEST_REWARD | quest rewarded at the object | object turn-ins |

### Server / World events — `RegisterServerEvent(eventId, fn)`

Global, not tied to any entity. Fire on world lifecycle and low-level packets.

| Id | Event | Fires when… | Why / example |
|---|---|---|---|
| 2 | ON_LUA_STATE_CLOSE | Lua state shuts down (reload/stop) | flush custom data before reload |
| 14 | WORLD_ON_OPEN_STATE_CHANGE | the world opens/closes to players | maintenance announcements |
| 15 | WORLD_ON_CONFIG_LOAD | config (re)loads | re-read your own settings |
| 16 | WORLD_ON_SHUTDOWN_INIT | shutdown is scheduled | warn players, save state |
| 17 | WORLD_ON_SHUTDOWN_CANCEL | shutdown cancelled | "false alarm" message |
| 18 | WORLD_ON_UPDATE | every world update tick | **heavy — avoid**; use timers instead |
| 19 | WORLD_ON_STARTUP | the world finishes starting | spawn event NPCs, init systems |
| 20 | WORLD_ON_SHUTDOWN | the world shuts down | final cleanup |

There are also **`RegisterPacketEvent`** (raw opcodes — advanced), **`RegisterGuildEvent`**, **`RegisterGroupEvent`**,
**`RegisterBGEvent`** (battlegrounds), and **`RegisterMapEvent`/`RegisterInstanceEvent`** families for those
specific systems. The pattern is identical: `Register<Thing>Event(id, fn)`.

---

## The register functions at a glance

| Function | Binds to | Use it for |
|---|---|---|
| `RegisterPlayerEvent(id, fn)` | every player | login, command, chat, quest, level, achievement |
| `RegisterCreatureEvent(entry, id, fn)` | one creature type | boss AI, special NPC behavior |
| `RegisterCreatureGossipEvent(entry, id, fn)` | one creature's menu | talking utility NPCs |
| `RegisterGameObjectEvent(entry, id, fn)` | one object type | levers, pads, custom clickies |
| `RegisterGameObjectGossipEvent(entry, id, fn)` | one object's menu | object menus |
| `RegisterItemEvent(entry, id, fn)` | one item | on-use trinkets, custom item effects |
| `RegisterItemGossipEvent(entry, id, fn)` | one item's menu | items that open menus |
| `RegisterServerEvent(id, fn)` | the world | startup, shutdown, world-state |
| `RegisterPlayerGossipEvent(menuId, id, fn)` | a menu id (not an NPC) | menus you open from code/items |

---

## Timers: doing things later and on a schedule

Two timer systems, for two scopes:

| Tool | Scope | Signature | Auto-cleanup |
|---|---|---|---|
| **`CreateLuaEvent(fn, delay_ms, repeats)`** | **global / world** | `repeats = 0` means forever; `1` = once | wiped on `.reload eluna` |
| **`unit:RegisterEvent(fn, delay_ms, repeats)`** | **bound to one unit** (creature/player) | same args | auto-removed when the unit despawns/dies |
| `unit:RemoveEvents()` | — | stop *all* timers on that unit | use on death/evade |
| `unit:RemoveEventById(id)` | — | stop one specific timer | one-shot phase transitions |
| `KillLuaEvent(id)` | global | cancel a `CreateLuaEvent` by its returned id | manual cleanup |

The timer callback receives `(eventId, delay, repeats, worker)` — for a unit timer, `worker` is the
creature/player the timer is attached to, which is the safe handle to use inside the callback (don't capture a
stale `creature` from the outer scope).

```lua
-- world timer: announce every 30 minutes, forever
CreateLuaEvent(function() SendWorldMessage("Server is healthy!") end, 30*60*1000, 0)

-- unit timer: a creature casts every 8s while in combat (auto-cleans on despawn)
creature:RegisterEvent(function(e, delay, reps, c)
    if c:IsInCombat() then c:CastSpell(c:GetVictim(), 16827, false) end
end, 8000, 0)
```

> ⚠️ **Never loop "every tick."** Hooking `ON_AIUPDATE`/`WORLD_ON_UPDATE` runs your code dozens of times a
> second per creature/world. Use a **timer at the slowest interval that looks right** (2–8 s for boss abilities)
> instead. This is the single biggest Eluna performance mistake — see [Performance](#34-performance).

---

## The most-used object methods

You'll spend most of your time calling methods on the `player`, `creature`, or object you were handed. This is
the high-frequency subset; the full reference is the [Eluna API](https://elunaluaengine.github.io/).

### Player methods

| Method | Does | Example |
|---|---|---|
| `player:Teleport(map, x, y, z, o)` | move the player | `player:Teleport(571, 5807,588,660,1.6)` (Dalaran) |
| `player:AddItem(entry, count)` | give an item | `player:AddItem(49426, 5)` (5 Emblems) |
| `player:RemoveItem(entry, count)` | take an item | quest/exchange logic |
| `player:HasItem(entry, count)` | check inventory | gate a reward server-side |
| `player:CastSpell(target, spellId, triggered)` | cast a spell | `player:CastSpell(player, 48162, true)` (buff) |
| `player:SendBroadcastMessage(text)` | white system-chat line to that player | feedback after an action |
| `player:SendNotification(text)` | yellow center-screen flash | quick alerts |
| `player:GetName()` / `GetGUIDLow()` | identity | logging, mail target |
| `player:GetLevel()` / `GetClass()` / `GetRace()` | stats | gate options by level/class |
| `player:GetQuestStatus(questId)` | quest progress state | branch gossip on quest state |
| `player:CompleteQuest(questId)` / `AddQuest` / `RemoveQuest` | quest control | story scripting |
| `player:SetPhaseMask(mask, update)` | move player to a phase | personal/phased content ([Phasing](#13-phasing-conditions)) |
| `player:ModifyMoney(copper)` | add/remove gold (copper) | `player:ModifyMoney(100000)` = +10g |
| `player:IsInCombat()` / `IsAlive()` / `IsGM()` | state checks | **server-side gates** before rewards |
| `player:SendMail(subject, body, to, ...)` | mail items/gold | safe payouts even if bags are full |
| `player:GossipMenuAddItem(icon, text, sender, intid)` | add a gossip line | build a menu |
| `player:GossipSendMenu(textId, obj)` / `GossipComplete()` | show / close the menu | gossip flow |
| `player:GetMap()` / `GetZoneId()` / `GetAreaId()` | location | location-gated logic |
| `player:LearnSpell(id)` / `RemoveSpell(id)` | teach/forget | class/profession unlocks |
| `player:KillPlayer()` / `ResurrectPlayer(pct)` | life control | event mechanics |

### Creature methods

| Method | Does | Example |
|---|---|---|
| `creature:CastSpell(target, spellId, triggered)` | cast a spell | boss abilities |
| `creature:MoveTo(id, x, y, z, run)` | walk to a point | scripted movement |
| `creature:MoveRandom(radius)` / `MoveWaypoint()` | wander / follow waypoints | ambient behavior |
| `creature:SendUnitYell(text, lang)` | yell (zone-wide) | boss pull/phase lines (`lang 0` = universal) |
| `creature:SendUnitSay(text, lang)` / `SendUnitWhisper(text, player)` | say / whisper | flavor dialogue |
| `creature:RegisterEvent(fn, ms, reps)` | unit-bound timer | periodic abilities (auto-cleans) |
| `creature:RemoveEvents()` / `RemoveEventById(id)` | stop timers | on death / phase change |
| `creature:GetVictim()` | current melee target | who to cast on |
| `creature:GetHealthPct()` / `SetHealth(n)` | HP | phase at 30% HP |
| `creature:Attack(target)` / `AttackStart(target)` | engage | scripted aggro |
| `creature:DespawnOrUnsummon(ms)` | remove (optionally after delay) | clean up summons |
| `creature:SummonCreature(entry, x,y,z,o, type, ms)` | spawn adds | add-summoning boss |
| `creature:SetScale(n)` / `SetPhaseMask(m)` | size / phase | special bosses |
| `creature:GetAITarget(type)` / `GetNearestPlayer(range)` | pick targets | targeted mechanics |

### World / global functions

| Function | Does |
|---|---|
| `SendWorldMessage(text)` | broadcast to everyone online |
| `WorldDBQuery(sql)` / `WorldDBExecute(sql)` | read/write the **world** DB |
| `CharDBQuery(sql)` / `CharDBExecute(sql)` | read/write the **characters** DB |
| `AuthDBQuery(sql)` / `AuthDBExecute(sql)` | read/write the **auth** DB |
| `GetPlayerByName(name)` / `GetPlayerByGUID(guid)` | fetch an online player handle |
| `PerformIngameSpawn(...)` | spawn a creature/object from code |
| `print(...)` | write to the worldserver console (debugging) |

> ⚠️ **DB queries are blocking.** `*DBQuery` runs synchronously on the world thread. Use them sparingly, never
> inside a per-tick timer, and prefer caching results. For anything hot, query once on login/startup and keep
> the value in a Lua table.

---

## Worked example 1 — gossip teleporter + buffer NPC

The classic utility NPC: right-click, pick an option, something happens. Full file:
[05-lua-teleporter-buffer.lua](files/05-lua-teleporter-buffer.lua).

```lua
local NPC = 900200   -- creature_template entry; must have npcflag = 1 (gossip)

local function OnGossipHello(event, player, creature)
    player:GossipMenuAddItem(0, "Teleport me to Dalaran", 0, 1)
    player:GossipMenuAddItem(0, "Buff me up",             0, 2)
    player:GossipMenuAddItem(0, "Nevermind",             0, 99)
    player:GossipSendMenu(1, creature)
end

local function OnGossipSelect(event, player, creature, sender, intid)
    if intid == 1 then
        if player:IsInCombat() then
            player:SendBroadcastMessage("|cffff0000Not in combat.|r")
        else
            player:Teleport(571, 5807.0, 588.0, 660.0, 1.6)  -- Dalaran
        end
    elseif intid == 2 then
        player:CastSpell(player, 48162, true)   -- Power Word: Fortitude (example)
        player:SendBroadcastMessage("|cff00ff00You feel emboldened!|r")
    end
    player:GossipComplete()
end

RegisterCreatureGossipEvent(NPC, 1, OnGossipHello)    -- 1 = GOSSIP_ON_HELLO
RegisterCreatureGossipEvent(NPC, 2, OnGossipSelect)   -- 2 = GOSSIP_ON_SELECT
```

Apply: ensure entry `900200` has `npcflag = 1`, then `.reload eluna`, `.npc add 900200`, and right-click it.
Note the **server-side combat check** before teleporting — that's the [security](#33-security) mindset: never
let the client talk the server into something illegal.

> 📸 *Screenshot slot: the teleporter NPC's gossip window open with the three menu options -> save as assets/shots/05-lua-gossip.png*

The `|cffRRGGBB ... |r` sequences are WoW color codes: `|cff` + a 6-digit hex, then `|r` to reset. Use them to
make messages pop.

**`GossipMenuAddItem(icon, text, sender, intid, code, popup, money)`** — the full signature.** Most admins only
use the first four args; here is what each one is for:

| Arg | What it is | Why / example |
|---|---|---|
| `icon` | the little glyph left of the line (see icon table below) | `0` = chat bubble (default talk), `2` = trainer, `3` = vendor |
| `text` | the menu line the player sees | `"Teleport me to Dalaran"` |
| `sender` | a number you get back in `OnGossipSelect` as `sender` | almost always `0`; use it to tag *which menu* a line came from in multi-page menus |
| `intid` | the number you get back as `intid` — your "which line was clicked" id | `1`, `2`, `99`… you `if intid == 1 then` on it |
| `code` | `true` = pop a text-entry box; the typed string arrives as the 6th `OnGossipSelect` arg | password gates, "name your pet" inputs |
| `popup` | a confirmation pop-up string shown before the action fires | `"Spend 100g to teleport?"` |
| `money` | copper cost shown/required on the line | `100000` shows "1g" and blocks the click if the player can't pay |

**Gossip icon values** (the `icon` arg) — pick the one that matches the action so the menu reads right:

| Icon | Glyph | Typical use |
|---|---|---|
| 0 | chat bubble | default talk / generic option |
| 1 | vendor (gear) | "Browse my wares" |
| 2 | taxi (flight) | flight master / travel |
| 3 | trainer (book) | "Train me" |
| 4 | gear/interact | repair, interact, gold-cost actions |
| 5 | gear (talk-to) | speak-to / dialogue branch |
| 6 | tabard | guild master |
| 7 | battle (crossed swords) | battlemaster / PvP |
| 8 | dot (small) | sub-option / list item |
| 9 | chat (question) | quest-style talk |
| 10 | mail | "Open the mailbox" |

> 💡 The icon is **cosmetic only** — it changes the glyph, not the behavior. `intid` is what your code branches
> on. A common beginner bug is branching on `icon` or `sender` instead of `intid` (see Common mistakes below).

---

## Worked example 2 — a custom chat command

Players type a word; you react. File: [05-lua-chat-command.lua](files/05-lua-chat-command.lua).

```lua
local function OnCommand(event, player, command)
    if command == "cheeky" then
        player:SendBroadcastMessage("|cffff8800Cheeky Bugger says hi!|r")
        return false   -- false = we handled it; no "unknown command" error
    end
end
RegisterPlayerEvent(42, OnCommand)   -- 42 = PLAYER_EVENT_ON_COMMAND
```

In game, type `.cheeky` — the dot is stripped before your function sees the text, so you compare against
`"cheeky"`. **Return `false`** when you've handled the command so the core doesn't also print "unknown
command"; return `nil`/`true` to let the core keep processing.

---

## Worked example 3 — timed world event + login welcome

Fire on a schedule and greet players. File: [05-lua-world-events.lua](files/05-lua-world-events.lua).

```lua
local function HourlyHype()
    SendWorldMessage("|cfff43438[Cheeky Bugger]|r The Dire Wolf stirs in the north...")
end
CreateLuaEvent(HourlyHype, 60 * 60 * 1000, 0)   -- ms; 0 = forever

local function OnLogin(event, player)
    player:SendBroadcastMessage("Welcome back, " .. player:GetName()
        .. "! Type .cheeky for a surprise.")
end
RegisterPlayerEvent(3, OnLogin)   -- 3 = PLAYER_EVENT_ON_LOGIN
```

Remember `CreateLuaEvent` timers reset on `.reload eluna`. For a *real* scheduled event (e.g. a world boss at
the top of every hour) you'd usually check the actual wall-clock time inside a short timer rather than relying
on the timer's own clock, so a reload can't shift the schedule.

---

## Worked example 4 — simple boss AI

Give the custom wolf from [Creatures](#04-creature) some bite. File:
[05-lua-boss-ai.lua](files/05-lua-boss-ai.lua) (the download adds a 30%-HP enrage phase).

```lua
local BOSS = 900100

local function OnCombat(event, creature, target)
    creature:SendUnitYell("The pack hungers!", 0)
    creature:RegisterEvent(function(e, delay, reps, c)
        if c and c:IsInCombat() and c:GetVictim() then
            c:CastSpell(c:GetVictim(), 16827, false)   -- Claw (example)
        end
    end, 8000, 0)   -- every 8s, forever; auto-cleans on despawn
end

local function OnDeath(event, creature, killer)
    creature:RemoveEvents()
    SendWorldMessage("|cff00ff00The Cheeky Dire Wolf has fallen!|r")
end

RegisterCreatureEvent(BOSS, 1, OnCombat)   -- 1 = ON_ENTER_COMBAT
RegisterCreatureEvent(BOSS, 4, OnDeath)    -- 4 = ON_DIED
```

`creature:RegisterEvent` is the right tool here: the timer is **bound to that one creature** and disappears
automatically when it dies or despawns. Always `RemoveEvents()` on death/evade so a reset boss doesn't keep
old timers. For multi-phase raid encounters, weigh Eluna against [SmartAI](#08-smartai) and
[C++ ScriptedAI](#12-dungeons-bosses).

> 📸 *Screenshot slot: the boss yelling "The pack hungers!" with the death broadcast in chat -> save as assets/shots/05-lua-boss.png*

---

## Worked example 5 — mailing rewards (server-authoritative payout)

Mail is the safe way to hand out items/gold: it works even if bags are full or the player is offline. File:
[05-lua-mail-reward.lua](files/05-lua-mail-reward.lua) (also shows a **one-time claim guard** backed by a
characters-DB table).

```lua
local REWARD_QUEST = 90010
local REWARD_ITEM  = 49426    -- Emblem of Frost (example)

local function OnQuestComplete(event, player, quest)
    local qid = (type(quest) == "number") and quest or REWARD_QUEST
    if qid == REWARD_QUEST then
        player:SendMail("The Dire Pack", "Thank you for thinning the wolves.",
            player:GetGUIDLow(), 61, 0, 100000, 0, REWARD_ITEM, 1)  -- +10g + item
        player:SendBroadcastMessage("|cff00ff00A reward is waiting in your mailbox.|r")
    end
end
RegisterPlayerEvent(8, OnQuestComplete)   -- 8 = PLAYER_EVENT_ON_QUEST_COMPLETE
```

**`player:SendMail(subject, body, receiverGUIDlow, stationery, delay, money, cod, itemEntry, itemCount, ...)`**
— the positional args are the part that trips everyone up. Here is the full breakdown:

| Position | Arg | Value in the example | Why / example |
|---|---|---|---|
| 1 | `subject` | `"The Dire Pack"` | mail subject line |
| 2 | `body` | `"Thank you…"` | mail body text |
| 3 | `receiverGUIDlow` | `player:GetGUIDLow()` | **low GUID** of the recipient, not the name — use `GetGUIDLow()` |
| 4 | `stationery` | `61` | mail skin: `61` = default/normal, `41` = GM, `1` = auction, `62` = valentine — purely cosmetic |
| 5 | `delay` | `0` | seconds before the mail arrives (`0` = instant) |
| 6 | `money` | `100000` | copper attached (`100000` = 10g) |
| 7 | `cod` | `0` | cash-on-delivery in copper the recipient must pay (`0` = free) |
| 8+ | `itemEntry, itemCount` | `REWARD_ITEM, 1` | item attachments, **in pairs**; repeat the pair for more items (max 12 attachments per mail) |

> ⚠️ **Use `GetGUIDLow()`, not the full GUID and not the name.** Passing a name or full 64-bit GUID silently
> fails or mails the wrong character. To mail an offline player you don't have a handle for, look up the low
> GUID from the characters DB (`SELECT guid FROM characters WHERE name = ?`) and pass that integer.

> 💡 On **AzerothCore** the same call is also exposed; both cores deliver the mail through the world DB's `mail`
> table, so an offline recipient still gets it on next login. There is **no** `SendMail` for >12 attachments —
> split into multiple mails.

The download's GM-command variant stamps the character in a custom table so the reward **can't be claimed
twice** — that guard is exactly the kind of server-side check [Security](#33-security) insists on. Pair this
with [Quests & Story](#06-story) to wire rewards into a real questline.

---

## Full walkthrough — a daily "Wolf Bounty" quest-giver, start to finish

The five examples above each show one technique. This section stitches them into **one realistic feature you can
build in ten minutes**, with every command, every SQL statement, and the exact in-game result at each step. The
feature: a custom NPC that gives a repeatable daily "kill 5 wolves" bounty, counts the kills, and mails a reward
that **can only be claimed once per day**. Files:
[05-lua-questgiver-walkthrough.lua](files/05-lua-questgiver-walkthrough.lua) ·
[05-lua-questgiver-walkthrough.sql](files/05-lua-questgiver-walkthrough.sql).

**Step 1 — create the NPC (world DB).** Run the world-DB part of the SQL file. The key columns:

```sql
DELETE FROM creature_template WHERE entry = 900300;
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, unit_class, modelid1)
VALUES
  (900300, 'Bounty Master Hargrove', 'Wolf Bounties', 80, 80, 35, 1, 1, 18681);
```

`entry = 900300` is in the **reserved custom range** (900000+) so a future DB update can't clobber it.
`npcflag = 1` is the gossip flag — **without it, right-clicking does nothing** and your gossip events never
fire. `faction = 35` is the friendly-to-everyone faction.

**Step 2 — create the claim-guard table (characters DB).** Run statement 3 of the SQL on the **characters**
database (`acore_characters` / `characters`), *not* world:

```sql
CREATE TABLE IF NOT EXISTS `char_wolf_bounty` (
  `guid` INT UNSIGNED NOT NULL,
  `claim_date` DATE NOT NULL,
  PRIMARY KEY (`guid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;
```

Putting it in the characters DB (queried via `CharDBQuery`/`CharDBExecute`) keeps per-character state where
character data belongs.

**Step 3 — drop the script in.** Copy `05-lua-questgiver-walkthrough.lua` into `lua_scripts/` (in the ModKit,
author in `20-source/lua/` and run `build.ps1`). It counts kills of wolf entry `900100` from
[Creatures](#04-creature) — change `WOLF` if yours differs.

**Step 4 — load it live.** In the worldserver console (or in-game as a GM) type:

```
.reload eluna
```

You should see `[WolfBounty] loaded: NPC 900300 counts kills of 900100` in the console. **If you don't see it,
the file didn't load** — check the console for a red Lua error (usually a typo or a missing comma).

**Step 5 — spawn the NPC and test.** In-game, as a GM:

```
.npc add 900300
```

Right-click the NPC. **Expected result:** a gossip window with *"Hunt wolves for me (0/5)."* and *"Nevermind."*
Click the hunt line; you get the yellow message *"Kill 5 wolves, then return to me."*

**Step 6 — kill wolves.** Kill the wolf (entry 900100). After each kill you see *"Wolf Bounty: 1/5"*, *"2/5"*,
… up to 5. (Use `.go creature 900100` or spawn a few with `.npc add 900100` to test fast.)

**Step 7 — claim.** Right-click the NPC again. Now the menu shows *"Claim my reward!"* (with the gold icon).
Click it. **Expected result:** *"Reward mailed! Come back tomorrow."*, a mail with **5g + an Emblem** lands in
your mailbox, and the character is stamped in `char_wolf_bounty` for today.

**Step 8 — verify the guard.** Talk to the NPC a third time. The only option is now *"You have already claimed
today's bounty."* Confirm in SQL:

```sql
SELECT * FROM char_wolf_bounty;   -- on the characters DB
```

You'll see your character's `guid` with today's `claim_date`. Tomorrow (server date rolls over), the menu offers
the hunt again. That's a complete, server-authoritative, persistent daily — built without compiling a line of
C++.

> 💡 This walkthrough deliberately tracks kills in a **Lua table** (fast, in-memory) but persists the *claim* to
> the DB (durable). That split — hot state in Lua, durable state in the DB — is the pattern you'll reuse for
> almost every custom system.

---

## AzerothCore vs TrinityCore — the specifics for Eluna

The Eluna **API** (event ids, register functions, object methods) is identical on both cores. What differs is
**install, config, and the surrounding DB schema** your scripts touch:

| Area | AzerothCore | TrinityCore | Why it matters |
|---|---|---|---|
| **Install** | `mod-eluna` module must be cloned into `modules/` and compiled in | Eluna is built into the TrinityCore/Eluna fork (or applied as a patch) | on a stock TC *without* the Eluna fork, none of this lesson works — confirm Eluna is present first |
| **Config file** | `Eluna.Enabled`, `Eluna.ScriptPath`, `Eluna.AutoReload`, `Eluna.BytecodeCache` live in `mod_LUAEngine.conf` (or `worldserver.conf` on some builds) | same keys, in `worldserver.conf` | if `.reload eluna` says "Eluna is disabled," you edited the wrong conf or didn't set `Eluna.Enabled = 1` |
| **Default script path** | `lua_scripts/` next to worldserver (Docker: `env/dist/etc/lua_scripts/`) | `lua_scripts/` next to worldserver | Docker AC users edit the *mounted* path, not the in-container one |
| **`creature_template.faction`** | single `faction` column | single `faction` column (older TC split it into `faction_A`/`faction_H` — gone in 3.3.5 branch) | the walkthrough SQL uses `faction`; on an ancient TC schema check for the split |
| **Creature model** | `modelid1..modelid4` on `creature_template` | newer TC normalizes display into `creature_template_model` (modelid lives there) | if `modelid1` errors as "unknown column," insert into `creature_template_model` instead |
| **DB names** | `acore_world`, `acore_characters`, `acore_auth` | `world`, `characters`, `auth` | `WorldDBQuery`/`CharDBQuery` pick the right DB automatically, but **your raw `SELECT`s in HeidiSQL** must target the right schema |
| **`.reload eluna`** | works the same | works the same | both hot-reload all scripts; both reset `CreateLuaEvent` timers |
| **GM command framework** | core commands identical; `ON_COMMAND` event id 42 the same | identical | custom `.commands` via `RegisterPlayerEvent(42, …)` are portable |

> ⚠️ **The single most common cross-core surprise:** copying a script that does a raw `WorldDBExecute("... acore_world.creature_template ...")` from AC to TC. Never hard-code the **database name** in a query — use the
> bare table name (`creature_template`) and let `WorldDBExecute` route it. Then the same script runs on both
> cores unchanged.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| `.reload eluna` says **"Eluna is disabled"** or nothing loads | `Eluna.Enabled` not set, or Eluna not compiled in | set `Eluna.Enabled = 1` in the right conf (`mod_LUAEngine.conf` on AC, `worldserver.conf` on TC); confirm `mod-eluna` is built on AC |
| Script loads (you see your `print`) but the **NPC ignores right-clicks** | `npcflag` not set to gossip | `UPDATE creature_template SET npcflag = 1 WHERE entry = X;` then `.reload eluna` and **re-spawn** the NPC (existing spawns cache the flag — `.npc del` then `.npc add`) |
| **Red Lua error in console** on reload, file won't load | syntax error (missing `end`, comma, typo) | read the error — it names the file and line; fix and reload. A *syntax* error stops the whole file; a *runtime* error only aborts that one callback |
| Gossip menu opens but **clicks do nothing** | branching on the wrong arg, or `intid`s don't match the menu | branch on **`intid`** (4th `AddItem` arg), not `icon`/`sender`; make sure each `AddItem` `intid` has a matching `if intid ==` |
| Timer **fires far too often** / TPS drops | logic in `ON_AIUPDATE` (7) / `WORLD_ON_UPDATE` (18), or `repeats`/`delay` swapped | move logic to `CreateLuaEvent`/`unit:RegisterEvent`; remember the signature is `(fn, delay_ms, repeats)` — `0` repeats = forever |
| Boss keeps casting **after it resets/evades** | timers not cleared on death/evade | call `creature:RemoveEvents()` in `ON_DIED` (4) and `ON_LEAVE_COMBAT` (2) |
| **Mail never arrives** / wrong character gets it | passed a name or full GUID instead of low GUID | pass `player:GetGUIDLow()` (or the integer `guid` from `characters`) as arg 3 of `SendMail` |
| **`unknown column 'modelid1'`** or faction error in SQL | TC schema differs from AC | use `creature_template_model` for model on newer TC; verify `faction` column name |
| Changes to a `.lua` **don't take effect** | edited the wrong copy, or build not run | in the ModKit, edit `20-source/lua/` and run `build.ps1`; for Docker AC, edit the **host-mounted** `lua_scripts/`, not the in-container path; then `.reload eluna` |
| Reward can be **claimed repeatedly** | no server-side guard, or guard checks client-trusted data | gate on a DB flag / `GetQuestStatus` / `HasItem` **before** granting, like the walkthrough's `char_wolf_bounty` check |

---

## Common mistakes & gotchas

- **Forgetting `npcflag = 1`.** The #1 "my gossip NPC won't talk" bug. Gossip events only fire on NPCs flagged
  for gossip. And remember an *already-spawned* creature caches the flag — `.npc del` + `.npc add` (or `.reload eluna` won't help) after changing it.
- **`.reload eluna` vs server restart.** `.reload eluna` re-runs every script and is all you need for Lua
  changes — **but it does not reload SQL.** New `creature_template` rows or column changes need the SQL run
  *and* the affected creature re-spawned; conf changes (`Eluna.Enabled`) need a worldserver restart.
- **`.reload eluna` wipes `CreateLuaEvent` timers.** Global timers restart their clock on every reload. Fine in
  dev; on a live realm a "top of the hour" event should check wall-clock time, not trust the timer's internal
  countdown.
- **Branching on `icon`/`sender` instead of `intid`.** Only `intid` is your "which line" id. `icon` is
  cosmetic; `sender` is an optional tag you choose.
- **Capturing a stale `creature`/`player` in a timer.** By the time the timer fires the unit may have despawned
  or logged out. Use the `worker` argument the callback hands you and guard with `if c and c:IsInWorld()`.
- **Per-tick logic.** Hooking `ON_AIUPDATE` (7) or `WORLD_ON_UPDATE` (18) runs dozens of times a second. Use the
  slowest timer that looks right (2–8 s for boss abilities). This is *the* Eluna performance killer
  ([Performance](#34-performance)).
- **Blocking DB queries in hot paths.** `*DBQuery` is synchronous on the world thread. Never put one in a
  per-tick timer or a high-frequency event; query once and cache in a Lua table.
- **Trusting the client.** Keying a reward off a chat message or client command without re-checking server-side
  lets a forged packet farm it. Re-validate every payout ([Security](#33-security)).
- **Hard-coding the database name** (`acore_world.creature_template`) in queries — breaks the script on TC. Use
  the bare table name and let `WorldDBExecute` route it.
- **Signed vs unsigned / copper not gold.** Money everywhere is **copper** (`100000` = 10g), and GUID columns
  are `INT UNSIGNED`. Passing gold-as-gold or a signed value gives wrong amounts or overflow.
- **Custom-id collisions.** Always pick custom `entry`/`item`/`quest` ids from a high reserved range (e.g.
  900000+) so a core or DB update never overwrites your content.

---

## FAQ

**Q: Do I need to restart the server every time I change a Lua script?**
No — that's the whole point of Eluna. Save the file and type `.reload eluna` (console or in-game GM). It re-runs
every script in seconds. You only restart for `worldserver.conf` changes (like turning Eluna on) or core
updates.

**Q: My NPC won't open a gossip menu. What's wrong?**
99% of the time the creature isn't flagged for gossip. Set `npcflag = 1` on its `creature_template`, then
**re-spawn** it (`.npc del`, `.npc add ENTRY`) — an existing spawn caches the old flag. Also confirm your
`RegisterCreatureGossipEvent` uses the correct entry and that the script actually loaded (look for your `print`
or errors after `.reload eluna`).

**Q: How do I give an item or gold safely when the player's bags might be full?**
Use `player:SendMail(...)` instead of `AddItem`/`ModifyMoney`. Mail works even with full bags or an offline
player, and you can attach gold and up to 12 items. See the SendMail arg table above — arg 3 must be the
recipient's **low GUID**.

**Q: Can Eluna do everything C++ scripts and SmartAI can?**
Almost — for utility NPCs, custom commands, timed events, and most boss AI, Eluna is plenty and far faster to
iterate on. For deeply integrated raid encounters, instance scripts, or anything performance-critical at scale,
compare with [SmartAI](#08-smartai) (data-driven, no code) and [C++ ScriptedAI](#12-dungeons-bosses) /
[C++ scripting](#20-cpp).

**Q: Will the same `.lua` run on both AzerothCore and TrinityCore?**
Yes, as long as Eluna is installed on both — the API is identical. The only portability trap is hard-coding a
database name in a raw SQL query (use bare table names) and minor schema differences in tables you `INSERT`
into. See the AC vs TC table above.

**Q: How do I find the right event id or the exact method name?**
The authoritative reference is the [Eluna API docs](https://elunaluaengine.github.io/) — it lists every
`PLAYER_EVENT_*`/`CREATURE_EVENT_*` constant and every object method, and notes which core each method is
available on. Prefer the named constant (`RegisterPlayerEvent(PLAYER_EVENT_ON_LOGIN, fn)`) over the bare number
where your build exposes it.

**Q: My script throws an error mid-game and stops working. Did I break the whole server?**
No. A *runtime* Lua error aborts only that one callback and prints to the console; other scripts keep running. A
*syntax* error, though, prevents the entire file from loading — so always watch the console right after
`.reload eluna` for load errors.

**Q: How do I store custom per-character data that survives logout and restarts?**
Create a table in the **characters** DB and read/write it with `CharDBQuery`/`CharDBExecute`, keyed on the
character's low GUID (see the `char_wolf_bounty` table in the walkthrough). Keep hot state in a Lua table for
speed and persist to the DB on claim/save/logout.

---

## Things to try

- **Quest-accept escort** — on `ON_QUEST_ACCEPT` (31), `SummonCreature` an NPC that `MoveTo`s through
  waypoints and despawns at the end.
- **PvP bounty** — on `ON_KILL_PLAYER`, `SendWorldMessage` a kill announce and `ModifyMoney` a bounty to the
  killer.
- **Level-up reward** — on `ON_LEVEL_CHANGE` (26), `SendMail` a small gold reward at every 10th level.
- **Achievement title** — on `ON_ACHIEVEMENT` (30), grant a custom title or mail a mount.
- **Hidden GM honeypot** — a `RegisterGameObjectEvent(entry, 14, ...)` on an object only a cheater would reach,
  flagging anyone who uses it (a [security](#33-security) tell).
- **Buff-zone** — a short `CreateLuaEvent` timer that buffs any player standing in a custom area
  (`GetPlayersInWorld`/area check) — but keep the interval coarse.
- **Daily reset announce** — `WORLD_ON_STARTUP` (server event 19) sets a timer that `SendWorldMessage`s when
  dailies reset.

---

## Gotchas & best practices

- ⚠️ **Be server-authoritative.** Eluna runs on the server, which is good — but if you key a reward off a chat
  message or a client-driven command, a forged packet can spam it. Re-check conditions (`HasItem`,
  `GetQuestStatus`, `IsAlive`, a DB flag) **before** granting anything. See [Security](#33-security).
- ⚠️ **No heavy work per tick.** Avoid `ON_AIUPDATE`/`WORLD_ON_UPDATE`. Use the slowest timer that looks
  right. DB queries and big loops every tick will tank your TPS ([Performance](#34-performance)).
- ⚠️ **Guard your handles.** A `creature`/`player` may become invalid (despawn/logout) by the time a timer
  fires. Use the `worker` argument the timer hands you, and `if c and c:IsInWorld()` before acting.
- ⚠️ **One bad script breaks others?** A Lua *error* is isolated to that callback (it prints to console and
  aborts that call), but a *syntax error* can stop a file from loading. Watch the console after `.reload
  eluna` for load errors.
- 💡 **Use named constants** (`PLAYER_EVENT_ON_LOGIN`) over magic numbers where your build exposes them.
- 💡 **`print()` everything while developing**, then strip it for production — console spam costs time.
- 💡 **Store state in Lua tables** for speed; persist to the DB only on `ON_SAVE`/`ON_LOGOUT`/shutdown.

---

## Tools

| Tool | Use |
|---|---|
| **mod-eluna** (AzerothCore) / integrated Eluna (TrinityCore) | the Lua engine itself |
| **[Eluna API docs](https://elunaluaengine.github.io/)** | every event id + every method, with core availability |
| **A code editor with Lua syntax** (VS Code + Lua extension) | catch typos before reload |
| **The worldserver console** | `print()` output and load/syntax errors |
| **`.reload eluna`** | hot-reload your scripts in seconds |
| **`Eluna.AutoReload`** (`worldserver.conf`) | auto-reload on file change while developing |
| **HeidiSQL / MySQL Workbench** | inspect tables your scripts read/write |

---

## Your Eluna checklist
- [ ] Eluna installed (`mod-eluna` on AC / integrated on TC) and `Eluna.Enabled` on
- [ ] Scripts live in `lua_scripts/` (authored in `20-source/lua/`, built to `server-deploy/lua/`)
- [ ] You can `.reload eluna` and see "scripts loaded" with no errors in console
- [ ] Each script uses the **right register function** + correct **event id**
- [ ] Gossip NPCs have `npcflag = 1`; creature/object scripts use the real `entry`
- [ ] Boss AI uses **`creature:RegisterEvent`** and **`RemoveEvents()`** on death/evade
- [ ] No logic in `ON_AIUPDATE`/`WORLD_ON_UPDATE`; timers at coarse intervals
- [ ] Every reward/payout is **re-validated server-side** before granting
- [ ] DB queries are rare and never inside per-tick timers
- [ ] Rewards delivered by **mail** when bags might be full / player offline

---

## ✅ You learned
- **What Eluna is** and where `lua_scripts/` lives on AzerothCore vs TrinityCore, plus the **hot-reload loop**
  (`.reload eluna`).
- The **full event catalogue** — Player, Creature, Creature-Gossip, GameObject, and Server/World events — each
  with its id, what it fires on, and a why/example.
- The **register functions** (`RegisterPlayerEvent`/`RegisterCreatureEvent`/`RegisterGameObjectEvent`/
  `RegisterCreatureGossipEvent`/`RegisterServerEvent`) and **timers** (`CreateLuaEvent`, `unit:RegisterEvent`).
- The **most-used object methods** for players, creatures, and the world.
- Five **worked scripts** — gossip teleporter+buffer, chat command, timed event + login welcome, boss AI, and
  mailed rewards — all extracted as downloadable files.
- The **gotchas**: be server-authoritative, never work per-tick, guard your handles.

Next: [Quests & Story](#06-story) — tie NPCs, kills, and gossip into a questline that tells a story on your realm.
