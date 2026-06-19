<!-- pass2-complete -->
# Game Events & Area Triggers

> **The one idea:** a living realm is a *timed* realm and a *reactive* realm — **game events** make
> content turn itself on and off on a schedule (holidays, festivals, double-XP weekends, world-boss
> windows), and **area triggers** make invisible lines in the world *do something* the instant a player
> crosses them (teleport, buff, ambush, quest credit, cutscene). Master these two and your world stops
> feeling static.

![Top half: a scheduler clock (game_event) drives event-only content tables which appear in the live world; bottom half: a player crosses an AreaTrigger.dbc volume, the server looks up the id, and fires a teleport, script, or Eluna hook](assets/27-events-triggers.svg)

These are two separate systems that share one theme — *the world doing things on its own*. The first is
driven by **time** (a clock in the worldserver), the second by **player position** (the client tells the
server "I crossed volume N"). This lesson is the complete tour: every table, every column, every GM
command, the DBC fields behind them, the Eluna hooks, the AzerothCore-vs-TrinityCore gotchas, and a pile
of experiments to try. Read [Engine Setup](#01-engine) for where the files live and [Server Config &
Rates](#30-server-config) for the surrounding tuning, and keep [Eluna Scripting](#05-lua) and
[SmartAI](#08-smartai) open — both show up constantly here.

> 💡 **Where everything lives:** every table below is in the **world** database (`acore_world` /
> `world`). The DBC files (`AreaTrigger.dbc`, `Holidays.dbc`) live in your extracted `dbc/` folder
> server-side and inside the client's MPQs. Eluna scripts live in `lua_scripts/`.

---

## Part 1 — Game Events (timed / seasonal / holiday content)

A **game event** is a named window of time. While it's "active," extra content exists; while it's
inactive, that content is simply not spawned. The worldserver checks the clock and flips events on and off
for you — Hallow's End, Winter Veil, the Darkmoon Faire, and Children's Week are all just `game_event`
rows shipped with the core. You make your own the exact same way.

### The `game_event` table — every column

This one row is the **schedule**. Get the units right and everything else falls into place.

| Column | What it sets | Why / example |
|---|---|---|
| `eventEntry` | unique event id | the handle you pass to `.event` and to every `game_event_*` table. Pick a high custom id (90+) to avoid clashing with vanilla holidays |
| `start_time` | first-ever run (datetime) | the *anchor* of the recurrence. `'2026-10-25 00:00:00'` = first run is that night |
| `end_time` | stop scheduling after this | set far in the future (`'2035-01-01'`) for a "forever" recurring event |
| `occurence` | **minutes** between the start of one run and the next | `10080` = weekly (7×24×60). This is recurrence, not duration |
| `length` | **minutes** the event stays active each run | `1440` = active for one full day; `2880` = a weekend |
| `holiday` | DBC `Holidays.dbc` id, or `0` | non-zero ties it to a real holiday so the in-game **Calendar** UI and holiday-gated quests recognize it; `0` = pure custom event |
| `description` | human label | shows in `.event list` — name it clearly |
| `world_event` | (TrinityCore) `0`/`1` flag | marks a "world event" vs a holiday; usually leave default |
| `announce` | (some builds) `0`/`1`/`2` | whether to auto-broadcast start/end to the world |

> ⚠️ **The #1 mistake:** `occurence` and `length` are in **minutes**, and `occurence` must be **≥**
> `length`. If `length` ≥ `occurence` the event never ends (it restarts before it stops). For a once-only
> non-repeating event, set `occurence` to a huge number and `end_time` to just after the single run.

**How the scheduler actually thinks.** At startup and on a timer, the worldserver walks every `game_event`
row and asks: *given `start_time` and `occurence`, is "now" inside an active `length` window?* If yes and
the event isn't already running, it **spawns** everything bound to that id; if no and it is running, it
**despawns** it. That's why everything is GUID/entry-linked rather than flagged — the core literally adds
and removes the spawns. A few consequences worth internalizing:

- An event with `occurence = 10080, length = 1440` is "on" for the first day of every 7-day cycle measured
  from `start_time`. Change `start_time` to slide the whole schedule earlier or later.
- Setting `start_time` in the **past** is fine and common — the scheduler computes the current cycle from
  it, so an event anchored in 2026 still runs correctly in 2030.
- Editing a row while the world is up does nothing until `.reload event` (or restart); the in-memory
  schedule is only re-read then.
- A force-started event (`.event start`) is held active out-of-band and ignores the math entirely until you
  `.event stop` it — perfect for testing, dangerous to forget.

### The `game_event_*` content tables — bind content to the window

Each of these says "this thing only exists while event X is active." This is the heart of the system.

| Table | Binds | Why / example |
|---|---|---|
| `game_event_creature` | a spawned creature **GUID** to an event | the festival herald only appears during the festival. Spawn the NPC first, read its GUID, then link it |
| `game_event_gameobject` | a spawned GO **GUID** to an event | bonfires, banners, decorations that appear only during the holiday |
| `game_event_npc_vendor` | extra vendor items for the duration | the herald sells the holiday hat only now (`item`, `maxcount`, `incrtime`, `ExtendedCost`) |
| `game_event_model_equip` | swaps a creature's model/equipment | reskin an existing NPC into a costume during the event (e.g. a guard in festive gear) |
| `game_event_seasonal_questrelation` | a quest to an event | the seasonal quest is only offered/turn-inable during the window |
| `game_event_creature_quest` | creature→quest offered during event | (TrinityCore) event-only quest givers |
| `game_event_gameobject_quest` | GO→quest during event | event-only quest objects |
| `game_event_pool` | a **spawn pool** to an event | spawn a *random* subset of decorations each run (pairs with the `pool_*` system) |
| `game_event_condition` | sub-conditions to "complete" an event | world-event progress (e.g. the gates of Ahn'Qiraj style staged unlocks) |
| `game_event_quest_condition` | quest turn-ins that advance an event | community-effort events that progress as players turn in items |
| `game_event_prerequisite` | an event that must finish first | chain events: stage 2 only runs after stage 1 completes |
| `game_event_battleground_holiday` | a BG to an event | the weekend "Call to Arms" BG bonus (see [PvP](#26-pvp)) |

> 💡 **GUID vs entry:** `game_event_creature`/`gameobject` link by **GUID** (one specific spawn), while
> vendor/quest tables work by **entry**. Spawn the object with `.npc add` / `.gobject add`, then
> `.npc info` / `.gobject info` to read its GUID, then paste that into the SQL.

A complete, copy-pasteable festival (recurring event + event-only NPC, GO, vendor item, and quest) plus a
double-XP weekend flag is in **[files/27-events-triggers-game-event.sql](files/27-events-triggers-game-event.sql)**.

### Holiday & seasonal events (the DBC link)

Vanilla holidays are `game_event` rows whose `holiday` column points at a **`Holidays.dbc`** id. The DBC
defines the *calendar metadata* — name, icon, the exact recurrence the client's **Calendar** window draws,
and which quests/achievements the client considers "holiday content."

| Piece | Role |
|---|---|
| `game_event.holiday` | links the server-side schedule to a DBC holiday id |
| `Holidays.dbc` | client + server: the holiday's name, icon, duration, looping pattern shown in the Calendar |
| `HolidayNames.dbc` | the localized display names |
| Holiday-gated quests | quests with a `RequiredHoliday`/condition referencing the holiday only show during it |

**Real `Holidays.dbc` ids you'll actually reference** (paste straight into `game_event.holiday`):

| Holiday id | Holiday | Notes |
|---|---|---|
| `141` | Hallow's End | the classic one to re-time as a test |
| `341` | Winter Veil (Feast of Winter Veil) | December |
| `181` | Noblegarden | spring egg hunt |
| `201` | Children's Week | |
| `301` | Brewfest | the seasonal-quest + vendor showcase |
| `321` | Harvest Festival | |
| `374`/`375`/`376` | Darkmoon Faire (Elwynn / Mulgore / Terokkar variants) | three rows, one per location |
| `404` | Day of the Dead | |
| `409` | Pilgrim's Bounty | |
| `423` | Love is in the Air | |
| `181`/`283`/`285`/`353`/`420` | other seasonal/PvP weekends | look the rest up on wowdev.wiki `Holidays.dbc` |

> 💡 Use `0` for a pure custom festival (no Calendar entry). Use a **real** id only if you want the client
> Calendar to draw it — and then the client's `Holidays.dbc` recurrence must agree with your `game_event`
> timing or the UI and the spawns disagree.

For a **purely custom** event (your own festival), leave `holiday = 0`: it still works perfectly for
spawning content and running on a schedule — you just don't get the built-in Calendar entry unless you add
a new `Holidays.dbc` row and ship it to clients (an MPQ patch — see [Textures](#02-texture) and
[World Editing](#15-world-editing) for the patch workflow). To *re-time* an existing holiday (e.g. run
Hallow's End in summer), edit that holiday's `game_event` row's `start_time`/`occurence` — but note the
client Calendar still draws from `Holidays.dbc`, so the UI and the actual spawns can disagree unless you
patch the DBC too.

### Controlling events live — the `.event` command family

You don't restart to test an event. The `.event` GM commands flip windows instantly:

| Command | Does | Example |
|---|---|---|
| `.event` | syntax help | — |
| `.event list` | list events + active state | spot which ids exist |
| `.event info <id>` | schedule, length, next start | sanity-check your math |
| `.event start <id>` | **force-start now** (testing) | `.event start 90` to see your festival immediately |
| `.event stop <id>` | force-stop now | `.event stop 90` |
| `.event activelist` | only currently-active events (some builds) | quick "what's on right now" |

After SQL edits, reload without a restart: `.reload event`, then `.event start 90`. The full command
cheat-sheet (spawning, finding GUIDs, reloads) is in
**[files/27-events-triggers-gm-commands.txt](files/27-events-triggers-gm-commands.txt)**.

> 📸 *Screenshot slot: `.event start 90` then your festival herald + bonfire appearing in-game, with the
> chat showing the event-start broadcast → save as assets/shots/27-events-triggers-1.png*

> ⚠️ **`.event start` is for testing.** A force-started event runs until you `.event stop` it or the
> server restarts — it does **not** respect `length`. Don't force-start a content-heavy event on a live
> realm and forget about it.

### AzerothCore vs TrinityCore — event differences

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| Core tables | Same `game_event` / `game_event_*` layout | Same, with a few extra columns (`world_event`) |
| `game_event` extra columns | recent rev has `world_event`, `announce` | `world_event` present; `announce` not standard |
| `game_event_npc_vendor` keying | by spawn **guid** | historically by guid too; check your schema |
| Reading "is active" in script | via Eluna start/stop hooks or DB | C++ `IsHolidayActive()` / `IsEventActive()` available natively |
| Calendar/holiday DBC | identical DBC dependency | identical |
| Modules | event-spawner modules exist on the catalog | DB-driven only by default |
| `.event` subcommands | `list / info / start / stop / activelist` | same; `activelist` present on most rev |

### AzerothCore vs TrinityCore — area-trigger differences

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| `areatrigger_teleport` id column | **`ID`** (capital) | older 3.3.5: **`id`** (lowercase) |
| Teleport requirement gating | almost entirely via the **`conditions`** table | exposes `RequiredLevel` / `RequiredItem` / `RequiredQuestDone` / `failed_text` columns directly |
| `creature` entry column | **`id1`** (+ `id2`,`id3` for random spawns) | **`id`** (single) on classic 3.3.5 rev |
| Creature model | **`creature_template_model`** table | `creature_template.modelid1..4` on classic rev |
| Scripted trigger name | `areatrigger_scripts.ScriptName = 'SmartTrigger'` | identical — `'SmartTrigger'` routes to SmartAI on both |
| C++ trigger registration | `OnAreaTrigger` in an `AreaTriggerScript` (module-friendly) | `OnAreaTrigger` in `AreaTriggerScript` (core-tree) |
| Conditions source-type for triggers | `SourceTypeOrReferenceId = 10` (`CONDITION_SOURCE_TYPE_AREATRIGGER`-style) — verify in your `conditions` enum | same concept; verify the enum value on your build |

---

## Part 2 — Area Triggers (walk-in zones)

An **area trigger** is an invisible volume — a sphere or a box — placed in the world by
**`AreaTrigger.dbc`**. When a player's position enters that volume, the *client* sends the server a packet:
"I entered trigger id N." The server then decides what to do. There are **three** independent ways to make
a trigger id do something, and you can stack them.

### The three reaction systems

| System | Table / hook | Use it for |
|---|---|---|
| **Teleport** | `areatrigger_teleport` (SQL) | dungeon portals, custom zone entrances, "fall off the world" rescue pads |
| **Scripted** | `areatrigger_scripts` → SmartAI / C++ | buffs, ambushes, traps, scripted scenes, sub-zone effects |
| **Eluna** | `PLAYER_EVENT_ON_AREATRIGGER` hook | anything in Lua: quest credit, conditional teleport, custom logic |

All three start from the same thing: a **trigger id** that exists in `AreaTrigger.dbc`. Reusing an existing
id needs **no client patch**; a brand-new volume needs a new DBC row shipped to client and server.

**The data flow, step by step:** (1) the volume exists in `AreaTrigger.dbc`, which both the client and the
server have. (2) The player's body enters the volume. (3) The *client* — not the server — notices and sends
an `AREATRIGGER` opcode naming the id. (4) The server receives it and runs its checks in order: is there an
`areatrigger_teleport` row? an `areatrigger_scripts` binding? a registered Eluna handler? It dispatches to
whichever exist. (5) The chosen handler verifies conditions and acts. Because step 3 originates on the
client, a tampered client can lie about *which* trigger it crossed — which is exactly why every reaction
must re-check state server-side before doing anything meaningful. The one thing the server can mostly trust
is the player's broad position (it tracks movement), so "is the player actually near this volume" is a
reasonable sanity gate for high-value triggers.

### `areatrigger_teleport` — every column

The simplest and most common use: cross the line, get sent somewhere.

| Column | What it sets | Why / example |
|---|---|---|
| `ID` | the `AreaTrigger.dbc` trigger id | which invisible volume this rule applies to. **AzerothCore names this column `ID`; older TrinityCore 3.3.5 names it `id`** — match your schema |
| `Name` | label (comment) | "Cheeky Dungeon Entrance" — for your sanity. AzerothCore only; not present on every TC rev |
| `target_map` | destination map id | `0` = Eastern Kingdoms, `1` = Kalimdor, `530` = Outland, `571` = Northrend, `269` = Caverns of Time, your custom map id |
| `target_position_x/y/z` | destination coords | get them with `.gps` while standing at the spot you want |
| `target_orientation` | facing on arrival | radians; `0` faces north, `3.14159` = south, `1.5708` = west, `4.7124` = east |
| `PortLocID`* | TaxiPathNode-style port-loc id (some TC builds) | newer TrinityCore replaces the literal coords with a `points_of_interest`/port-loc reference; on AzerothCore you give raw coords |
| `RequiredLevel`* | min level to use (TrinityCore) | gate a heroic portal behind level 80 |
| `RequiredItem` / `RequiredItem2`* | item(s) needed in bags (TrinityCore) | a key item to use the portal |
| `RequiredQuestDone` / `RequiredQuestDoneA/H`* | quest that must be complete (TrinityCore) | attunement gate; faction-split variants on some builds |
| `failed_text`* | message if requirement unmet (TrinityCore) | "You must be level 80." |
| `condition_id`* | a `conditions` row to satisfy (varies) | require a quest/item/aura — the flexible gate. **On AzerothCore this is the preferred gate** (the requirement columns above mostly don't exist) |

\*Gating columns vary by core and version. AzerothCore tends to gate via the **`conditions`** table
([Phasing & Conditions](#13-phasing-conditions)); TrinityCore exposes some requirement columns directly.
When in doubt, gate with a `conditions` row keyed to the area trigger.

### `areatrigger_scripts` — run a named script

Bind a trigger id to a **script name**. The special name `SmartTrigger` routes it into the SmartAI system
(`source_type 2`); any other name maps to a registered C++ script ([C++](#20-cpp)).

| Column | What it sets |
|---|---|
| `entry` | the `AreaTrigger.dbc` id |
| `ScriptName` | `'SmartTrigger'` for SmartAI, or a C++ script name |

Then in `smart_scripts` with `source_type = 2`, the trigger fires SmartAI actions. The key event is
**`SMART_EVENT_AREATRIGGER_ONTRIGGER` (event_type 46)**: on enter, cast a spell, summon adds, say a line,
give quest credit, start a timed action list — the full SmartAI toolbox. A worked example (teleport +
scripted buff-on-cross via SmartAI) is in
**[files/27-events-triggers-areatrigger.sql](files/27-events-triggers-areatrigger.sql)**.

**The `smart_scripts` row, field by field (for a `source_type 2` trigger):**

| Field | Value for a trigger script | Why / example |
|---|---|---|
| `entryorguid` | the **AreaTrigger.dbc id** (positive) | not a creature guid — for triggers this is the trigger id itself |
| `source_type` | `2` | the magic number that says "this row belongs to an areatrigger" |
| `id` | `0,1,2…` | multiple actions per trigger; chain with `link` |
| `event_type` | `46` | `SMART_EVENT_AREATRIGGER_ONTRIGGER` — the only event that fires for triggers |
| `event_param1..4` | `0` | event 46 takes no parameters — the crossing *is* the trigger |
| `action_type` | e.g. `11` (cast), `12` (summon), `33` (quest credit), `1` (say) | the SmartAI action toolbox, same as creature scripts |
| `target_type` | usually **`7` (ACTION_INVOKER)** | the player who crossed the line is the invoker — almost always what you want |
| `comment` | a clear label | shows in SmartAI editors and error logs |

> 💡 **`target_type 7` = the crosser.** For triggers, the "invoker" is the player whose body entered the
> volume. Use `7` to cast on / credit / teleport *them*; use `1` (SELF) only for trigger-as-source effects,
> which rarely make sense.

### `AreaTrigger.dbc` — the volume itself

If you need a *new* invisible zone (not reuse an existing one), you add a row here. These are the fields:

| DBC field | Meaning |
|---|---|
| `ID` | the trigger id everything else references | column index 0; this is the only handle SQL/Eluna/SmartAI ever sees |
| `ContinentID` (a.k.a. `MapID`) | the map the volume sits on | `0`/`1`/`530`/`571`/custom — must match the player's actual map or the crossing never registers |
| `x`, `y`, `z` | the center of the volume (world coords) | capture with `.gps` standing on the spot. Wrong `z` is the usual reason a trigger "won't fire" — you're above/below it |
| `radius` | sphere radius (use this **or** the box fields) | a hard floor of ~2.0 is wise; sub-1.0 spheres are easy to walk straight through between position updates |
| `box_length`, `box_width`, `box_height` | box dimensions (use these **or** radius) | for doorways/corridors. Set `radius = 0` when using these |
| `box_yaw` | box rotation around Z (radians) | align the box to a slanted doorway |
| **3.3.5 field count** | the WotLK `AreaTrigger.dbc` has **10 columns** | if your DBC editor shows a different count you're on the wrong client version — a mismatched column layout corrupts every row |

Use a **sphere** (radius > 0, box = 0) for a circular pad, or a **box** (radius = 0, box_* > 0) for a
doorway/corridor. After editing the DBC you must (1) ship the patched `AreaTrigger.dbc` to clients in an
MPQ patch and (2) place the same DBC where the server reads it, then restart. **Prefer reusing an existing
id while prototyping** — it skips the whole client-patch dance.

> 💡 **Finding a trigger id fast:** turn on `.debug areatrigger` and walk through the world — the console
> prints the id of every volume you cross. Or open `AreaTrigger.dbc` in a DBC editor and read coordinates.
> Use `.gps` to capture the exact destination coords for your `areatrigger_teleport` row.

### Area triggers in Eluna

The most flexible route for custom logic: register a Lua handler for the area-trigger event. Your function
receives the player and the trigger id, and you do whatever you want — *after* re-checking conditions
server-side (the client reported the trigger; never trust anything else it claims). A complete script
(area-trigger reaction, plus game-event start/stop hooks and an active-event tracker) is in
**[files/27-events-triggers-eluna-hooks.lua](files/27-events-triggers-eluna-hooks.lua)**.

> ⚠️ **Trust nothing but position.** The client *can* be made to report a trigger it didn't cross. Before
> a trigger grants a reward, teleport, or quest credit, re-verify alive/level/quest-state server-side.
> This is the [Security](#33-security) "server-authoritative" rule applied to triggers.

### Relevant Eluna hooks for events & triggers

| Hook (PlayerEvent / ServerEvent) | When it fires | Use |
|---|---|---|
| `PLAYER_EVENT_ON_AREATRIGGER` (≈53) | player crosses an `AreaTrigger.dbc` volume | the core area-trigger reaction |
| `PLAYER_EVENT_ON_UPDATE_ZONE` (≈27) | player changes zone | coarse "entered region" logic |
| `PLAYER_EVENT_ON_MAP_CHANGE` | player changes map/instance | per-instance setup |
| `GAME_EVENT_ON_START` / `_ON_STOP` | a `game_event` window opens/closes | announce, boost, spawn extra |
| `PLAYER_EVENT_ON_LOGIN` (3) | player logs in | grant event-only bonus auras |
| `CreateLuaEvent(fn, ms, repeats)` | pure-Lua timer (no DB) | quick recurring "events" without a `game_event` row |

> 💡 **Eluna enum numbers differ between builds.** The numbers above are typical, but **confirm against
> your core's `PlayerEvents` / `ServerEvents` enum** (in the Eluna headers) before shipping. The example
> file notes this inline.

---

## Complete worked example — "The Summer Bonfire Festival"

Everything above, carried end-to-end in one coherent scenario: a **recurring weekend event** that, while
active, spawns a **festival herald NPC** and a **bonfire GO**, and a **walk-in area trigger** beside the
bonfire that **buffs** anyone who steps in. It reuses an existing `AreaTrigger.dbc` id, so **no client
patch is needed** — you can do the whole thing from SQL + GM commands. The full annotated script (with
TrinityCore column swaps noted inline) is **[files/27-events-triggers-walkthrough.sql](files/27-events-triggers-walkthrough.sql)**.

**Step 0 — pick your ids.** Custom event `90`, NPC entry `700000`, GO entry `700001`, buff spell `700002`
(or reuse an existing buff such as `26035` if you have no custom spell DBC). Spawn GUIDs `7000000` /
`7000001`. Staying in the 700000+ / 90+ ranges keeps you clear of vanilla rows so a core update never
clobbers your work.

**Step 1 — the event window.** Weekly cycle, two-day window:

```sql
INSERT INTO `game_event`
  (`eventEntry`,`start_time`,`end_time`,`occurence`,`length`,`holiday`,`description`,`world_event`,`announce`)
VALUES
  (90, '2026-06-06 00:00:00', '2035-01-01 00:00:00', 10080, 2880, 0, 'Summer Bonfire Festival', 0, 0);
```

`occurence = 10080` (7 days in minutes) ≥ `length = 2880` (2 days). The `start_time` is the anchor of the
first Saturday — being in the past is fine and expected.

**Step 2 — the herald template.** Minimal `creature_template` (entry `700000`, level 80, gossip flag).
On **AzerothCore** the model goes in `creature_template_model` (display `21484`); on older **TrinityCore**
3.3.5 set `creature_template.modelid1 = 21484` instead.

**Step 3 — spawn the herald.** Insert a `creature` row with a fixed GUID `7000000` at Stormwind
(`-8841, 624, 94`). AzerothCore names the entry column `id1`; TrinityCore 3.3.5 uses `id`. (Or do it
in-game with `.npc add 700000` then `.npc info` to read the auto-assigned GUID.)

**Step 4 — spawn the bonfire.** A `gameobject_template` reusing campfire display `1339`, plus a
`gameobject` row at GUID `7000001` a few yards from the herald.

**Step 5 — bind both to the event.** This is the line that makes them seasonal — they link by **GUID**:

```sql
INSERT INTO `game_event_creature`   (`eventEntry`,`guid`) VALUES (90, 7000000);
INSERT INTO `game_event_gameobject` (`eventEntry`,`guid`) VALUES (90, 7000001);
```

**Step 6 — the walk-in buff.** Find the trigger id beside the bonfire with `.debug areatrigger` (the
script uses `4079` as a placeholder), bind it to SmartAI, and cast on the player who entered:

```sql
INSERT INTO `areatrigger_scripts` (`entry`,`ScriptName`) VALUES (4079, 'SmartTrigger');
-- smart_scripts: source_type 2, event_type 46 (OnTrigger), action 11 (cast), target 7 (invoker)
```

**Step 7 — apply and test, in order:**

```
.reload event
.reload smart_scripts
.reload areatrigger_scripts
.event start 90
```

**Expected in-game result:** fly to Stormwind — the Festival Herald and the Bonfire are now spawned
(they were not before `.event start`). Walk onto trigger `4079` and you gain the festival buff every time
you enter. Run `.event stop 90` and the herald + bonfire despawn within seconds, and stepping on the
trigger still buffs (the trigger is independent of the event — that's intentional; if you want the buff
*only* during the festival, gate it with a [conditions](#13-phasing-conditions) row or an
`IsEventActive` check in [Eluna](#05-lua)).

---

## How events + triggers + the rest of the world combine

The real magic is composition. A few patterns worth stealing:

- **Seasonal dungeon:** a `game_event` spawns a portal GO (via `game_event_gameobject`) only during the
  festival; the portal sits on an `areatrigger_teleport` that drops players into a custom map
  ([Dungeons & Bosses](#12-dungeons-bosses)). The dungeon vanishes when the event ends.
- **Story threshold:** an area trigger starts a [Cutscene](#14-cutscenes) the first time a player enters a
  zone, then sets a flag so it never replays.
- **Phased festival town:** a `game_event` swaps NPC models (`game_event_model_equip`) and an area trigger
  shows event-only decor via [Phasing & Conditions](#13-phasing-conditions).
- **Holiday vendor & quest:** `game_event_npc_vendor` + `game_event_seasonal_questrelation` ([Vendors &
  Loot](#07-vendors-loot)) unlock a holiday hat and a holiday quest together.
- **PvP weekend:** `game_event_battleground_holiday` lights up a BG bonus ([PvP](#26-pvp)) on a schedule.
- **Custom-spell festival buff:** an area trigger casts your own [Spell](#09-spells) on everyone who walks
  into the festival grounds.
- **Holiday achievement & title:** a `game_event_seasonal_questrelation` quest that, on completion during
  the window, awards a seasonal [achievement and title](#23-achievements-titles-factions) — "Bonfire
  Champion".
- **Event-only currency vendor:** the herald's `game_event_npc_vendor` items cost a festival
  [token currency](#29-currencies) that only drops while the event is active.

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **HeidiSQL / MySQL Workbench** | edit `game_event*` / `areatrigger_*` tables, read GUIDs | heidisql.com / mysql.com |
| **Keira3** | AzerothCore's web DB editor — friendly forms for events, smart_scripts, conditions | github.com/azerothcore/Keira3 |
| **WoW.tools / WDBX Editor** | open & edit `AreaTrigger.dbc`, `Holidays.dbc`, `HolidayNames.dbc` | wow.tools / github WDBX |
| **DBC editor (Ladik's MPQ / Taliis-era)** | inspect/extract DBC rows for trigger volumes | community archives |
| **`.debug areatrigger`** | prints the trigger id you cross, live | built into the core (GM command) |
| **`.gps`** | exact x/y/z/map/zone where you stand | built-in GM command |
| **Eluna (mod-eluna)** | Lua hooks for triggers + event start/stop | github.com/ElunaLuaEngine/Eluna |
| **SmartAI (`smart_scripts`)** | no-code scripted triggers via `source_type 2` | built into the core |
| **MPQ patch tooling (your `_HD-Tools`)** | ship a new `AreaTrigger.dbc`/`Holidays.dbc` to clients | your ModKit build pipeline |
| **WoWHead / WoWDev wiki** | look up real holiday ids, vanilla event ids, trigger ids | wowhead.com / wowdev.wiki |

---

## Things to try

- **Run the full walkthrough:** apply `27-events-triggers-walkthrough.sql`, run the five reloads/commands
  in order, and confirm the herald + bonfire appear and the trigger buffs you — the complete end-to-end
  loop in one go.
- **Force-test the festival:** apply `27-events-triggers-game-event.sql`, `.reload event`, then
  `.event start 90` and watch your bound NPC + GO appear. `.event stop 90` and watch them vanish.
- **A one-minute event:** set `length = 1` on a throwaway event and `.event start` it — confirm it
  auto-stops after a minute (proves the scheduler works).
- **Reuse a real trigger:** point `areatrigger_teleport` at an existing low id near a city gate and walk
  into it — instant proof you don't need a DBC patch to prototype.
- **Trap room:** `areatrigger_scripts` → SmartAI event 46 that summons two adds and casts a snare on the
  player who entered. Great for a custom dungeon corridor.
- **Explore quest credit:** an Eluna area-trigger handler that completes a "discover the hidden grove"
  quest objective the first time a player crosses the line.
- **Gated heroic portal:** a teleport trigger plus a `conditions` row requiring a quest complete — players
  without the attunement get the failure message instead of the teleport.
- **Double-XP weekend:** use the `91` event + the Eluna start/stop hooks to broadcast and grant a bonus
  aura on login while it's active.
- **Re-time a holiday:** change an existing holiday's `game_event` `start_time`/`occurence` so Hallow's End
  runs this weekend, then `.event info` to confirm the next start.

> 📸 *Screenshot slot: `.debug areatrigger` console output showing trigger ids as you walk, next to the
> in-game position → save as assets/shots/27-events-triggers-2.png*

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Event content **never appears**, even after `.event start` | wrong GUID in `game_event_creature/gameobject`, or wrong `eventEntry`, or you forgot `.reload event` | confirm the GUID matches the `creature`/`gameobject` row, the `eventEntry` matches the `game_event` row, then `.reload event` and `.event start <id>` again |
| Event content **shows all the time** (even when stopped) | the spawn exists in `creature`/`gameobject` but isn't linked in the `game_event_*` table — so it's a normal permanent spawn | add the `game_event_creature`/`gameobject` row for that GUID, `.reload event` |
| Event **never ends / never starts on schedule** | `length` ≥ `occurence` (restarts before it stops), or you left it force-started | make `occurence` ≥ `length`; run `.event stop <id>` to clear a forced state, then `.event info <id>` to read the next computed start |
| Wrong items/quests during event | linked the wrong table (`game_event_npc_vendor` is by **entry**, `game_event_creature` is by **GUID**) | match the keying: GUID tables for specific spawns, entry tables for vendor/quest content |
| Teleport trigger **does nothing** when you walk in | the `areatrigger_teleport.ID` doesn't match the id you're actually crossing, or the column case is wrong (`ID` vs `id`) | turn on `.debug areatrigger`, walk the volume, use the printed id; verify your column name matches your core |
| Teleport drops you **in the wrong place / inside terrain** | bad `target_map` or `target_position_z` (captured `.gps` on a different surface) | re-capture all four with `.gps` while standing exactly where you want to arrive; nudge `z` up ~1 unit |
| Brand-new volume **invisible to players** (works for you only) | you patched `AreaTrigger.dbc` server-side but didn't ship it to clients | build an MPQ patch with the same DBC and distribute it; the **client** must know the volume to report crossing it |
| SmartAI trigger **never fires** | missing `areatrigger_scripts` binding, wrong `source_type` (must be `2`), or wrong `event_type` (must be `46`), or you didn't `.reload areatrigger_scripts` | add the `ScriptName='SmartTrigger'` row, set `source_type 2` / `event_type 46`, then `.reload smart_scripts` **and** `.reload areatrigger_scripts` |
| SmartAI fires but **affects the trigger, not the player** | `target_type` is `1` (SELF) instead of `7` (ACTION_INVOKER) | set `target_type = 7` so the action targets the player who crossed |
| Eluna handler **never runs** | wrong event enum number for your build, script not in `lua_scripts/`, or not reloaded | confirm the enum in your `PlayerEvents` header, drop the file in `lua_scripts/`, `.reload eluna` |
| Holiday **Calendar UI** shows the wrong dates | you changed the `game_event` schedule but the client still draws from `Holidays.dbc` | patch `Holidays.dbc` to match (and re-ship it), or accept that only spawns moved and set `holiday = 0` |
| Gating column "doesn't exist" error on import | you used a TrinityCore-only column (`RequiredLevel`, `failed_text`) on AzerothCore | gate via the `conditions` table instead — see [Phasing & Conditions](#13-phasing-conditions) |

---

## Common mistakes & gotchas

- **`.reload event` updates the schedule, not the live spawns of a *running* event.** If you edit a
  `game_event_creature` link while the event is active, `.reload event` re-reads the schedule but won't
  retroactively spawn into an already-open window — `.event stop` then `.event start` to re-evaluate.
- **`occurence` and `length` are MINUTES, not seconds or hours.** `1440` = one day, `10080` = one week.
  And `occurence` must be **≥** `length` or the event re-opens before it closes.
- **Force-start ignores `length`.** `.event start` holds the event open until `.event stop` or a restart —
  great for testing, a footgun on a live realm.
- **GUID vs entry is not interchangeable.** `game_event_creature/gameobject` use the **spawn GUID**;
  vendor/quest event tables use the **entry**. Mixing them silently links nothing.
- **A brand-new DBC volume needs BOTH client and server copies.** The client detects the crossing and the
  server reacts — patch one without the other and the trigger is dead. **Reuse an existing id while
  prototyping** to skip the client patch entirely.
- **AC vs TC column names bite constantly:** `creature.id1` (AC) vs `creature.id` (TC), `areatrigger_teleport.ID`
  (AC) vs `id` (TC), model in `creature_template_model` (AC) vs `modelid1` (TC). Copy SQL from the wrong
  core and the import errors — or worse, imports into the wrong column.
- **Gating belongs in `conditions` on AzerothCore.** Don't reach for TrinityCore's `RequiredLevel` /
  `failed_text` columns on AC — they aren't there; key a `conditions` row to the area trigger instead.
- **Trigger volumes are tiny.** A sub-2.0 sphere can be skipped between movement packets at run/mount
  speed. Make pads at least ~3–5 units, or use a box across the whole doorway.
- **Eluna enum numbers drift between forks/revisions.** The `≈53` for `ON_AREATRIGGER` is typical, not
  guaranteed — confirm against your build's `PlayerEvents` enum before shipping.
- **Never trust the client's trigger report for anything valuable.** A hacked client can claim it crossed
  any id. Re-check alive/level/quest/position server-side before a teleport, reward, or quest credit —
  the [Security](#33-security) server-authoritative rule.
- **Custom id hygiene:** keep events at `90+`, creatures/GOs/spells at `700000+` (or your own reserved
  band) so a core update or imported module never overwrites your rows.

---

## FAQ

**Q: Do I have to restart the server to test an event or trigger change?**
No. For events: edit SQL, then `.reload event` and `.event start <id>`. For SmartAI triggers:
`.reload smart_scripts` + `.reload areatrigger_scripts`. For Eluna: `.reload eluna`. You only need a full
restart for **new `AreaTrigger.dbc`/`Holidays.dbc` rows** (DBCs load at startup) and for core/C++ changes.

**Q: Can I make a custom event repeat every day forever without a DBC?**
Yes — that's the normal case. Set `holiday = 0`, `occurence` to your cycle (e.g. `1440` for daily),
`length` to the active window, and `end_time` far in the future. No DBC needed; DBC is only for the client
Calendar UI.

**Q: How do I find the trigger id of a specific spot in the world?**
Stand near it, enable `.debug areatrigger`, and walk through — the console prints every id you cross.
Use `.gps` at the same time to capture coordinates. For destinations, `.gps` where you want to *arrive*.

**Q: My teleport works for me (a GM) but not for normal players — why?**
Two usual causes: (1) you added a brand-new `AreaTrigger.dbc` volume but only your local client has the
patched DBC — ship it to players in an MPQ patch; or (2) a `conditions`/`RequiredLevel` gate is filtering
them out. Check the gate and the client DBC distribution.

**Q: What's the difference between an area trigger and `PLAYER_EVENT_ON_UPDATE_ZONE`?**
An area trigger is a precise invisible **volume** (sphere/box) at exact coordinates — good for "this
doorway", "this pad". `ON_UPDATE_ZONE`/`ON_MAP_CHANGE` fire on coarse **region** boundaries — good for
"entered Elwynn". Use triggers for spots, zone hooks for whole areas.

**Q: Can one trigger id do a teleport AND a script AND an Eluna action?**
Yes — the three systems are independent and all fire for the same id. The server checks
`areatrigger_teleport`, `areatrigger_scripts`, and any registered Eluna handler and dispatches to each
that exists. Order isn't guaranteed, so don't make one depend on another running first.

**Q: How do I make a buff/effect only happen during a specific game event?**
Gate the trigger's effect. In Eluna, check `IsEventActive(eventId)` (TC) or track start/stop via
`GAME_EVENT_ON_START`/`_ON_STOP` (see the Eluna file) before acting. In SmartAI/SQL, attach a
[conditions](#13-phasing-conditions) row, or only **spawn** the trigger's source NPC/GO during the event
so the script can't fire when it's gone.

**Q: Why does my event show in `.event list` but content still doesn't spawn?**
The event exists but nothing is **bound** to it. `.event list` only reads `game_event`; you also need
rows in `game_event_creature`/`game_event_gameobject`/etc. linking real spawn GUIDs to that `eventEntry`.

---

## Your events & triggers checklist

- [ ] `game_event` row created with correct **minutes** for `occurence` (≥ `length`) and `start_time` anchor
- [ ] Event content linked via the right `game_event_*` table **by GUID/entry**
- [ ] `.reload event` then `.event start <id>` shows the content; `.event stop <id>` removes it
- [ ] Holiday events have a valid `Holidays.dbc` id in `holiday` (or `0` for pure custom)
- [ ] Teleport triggers in `areatrigger_teleport` with coords captured via `.gps`, verified by walking in
- [ ] Scripted triggers via `areatrigger_scripts` → SmartAI event 46 (or C++), tested
- [ ] Any reward/teleport/credit **re-checks conditions server-side** (never trusts the client)
- [ ] New DBC volumes shipped to **both** client (MPQ patch) and server, then restarted
- [ ] Eluna hooks use the correct enum numbers for your core; `.reload eluna` works
- [ ] AzerothCore vs TrinityCore schema/column differences accounted for

---

## ✅ You learned

- **Game events** (`game_event` + the full `game_event_*` family) for scheduled seasonal/holiday/recurring
  content — every column, the minutes-based scheduler, and the `Holidays.dbc` link for real holidays.
- The **`.event`** GM command family for force-testing windows live, plus the spawn/GUID/reload commands
  that feed your SQL.
- **Area triggers** end-to-end: the `AreaTrigger.dbc` volume, `areatrigger_teleport` for portals,
  `areatrigger_scripts` → **SmartAI event 46** for scripted reactions, and the **Eluna**
  `ON_AREATRIGGER` hook for custom logic.
- The **server-authoritative** rule applied to triggers, the **AzerothCore vs TrinityCore** differences,
  the **full tool list**, concrete **experiments**, and a complete checklist.

Next: [Item Sets, Gems & Enchants](#28-item-sets-gems) — gear that's more than the sum of its stats.
