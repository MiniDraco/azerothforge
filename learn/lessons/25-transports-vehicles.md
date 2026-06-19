<!-- pass2-complete -->
# Transports & Vehicles

Two of WoW's most "magical-feeling" systems are, under the hood, just **data + a path**. A **transport** is a
boat, zeppelin, or elevator that physically carries players along a route the server replays from a waypoint
table. A **flight path** ("taxi") is the same waypoint machinery, but the player *clicks a flightmaster* and
rides solo on a fixed curve. A **vehicle** is a creature you *control* — a siege engine, a steerable drake, a
turret — given to you by a special aura that seats you and swaps your action bar. This lesson is the complete
field manual for all three: every table, every DBC, every column you'll actually touch, with what it does and a
worked example for each.

⬇ Downloadable examples (full, commented, ready to apply):
[reuse an elevator](files/25-transports-vehicles-elevator.sql) ·
[a boat on a route](files/25-transports-vehicles-boat.sql) ·
[a siege vehicle](files/25-transports-vehicles-siege.sql) ·
[a full round-trip flight path](files/25-transports-vehicles-flightpath.sql)

![Three rows showing how transports, flight paths and vehicles each wire a model/creature to a path or seat definition: transports use gameobject_template type 11/15 plus the transports table plus TaxiPath/TaxiPathNode; flight paths use TaxiNodes plus TaxiPath plus TaxiPathNode plus a flightmaster NPC; vehicles use creature_template.VehicleId plus Vehicle.dbc/VehicleSeat.dbc plus the control-vehicle aura plus vehicle_template_accessory](assets/25-transports-vehicles.svg)

> **The one idea behind all three:** *a thing that moves you* = a model (GameObject or creature) + a definition
> of where it goes or where you sit. Transports and flight paths share the **TaxiPath / TaxiPathNode** DBCs;
> vehicles use **Vehicle / VehicleSeat** DBCs. Learn those four files and the rest is plumbing.

> 💡 **The golden shortcut for this whole lesson: reuse.** Every model, path, and seat layout you need already
> ships in a stock 3.3.5a client. Editing DBCs means shipping the edited file to *both* the server **and every
> player's client** (see [Engine Setup](#01-engine) and [UI & Addons / patches](#16-modules)). Reusing an
> existing path or vehicle id means **zero DBC edits and zero client patch** — always start there.

---

## Where everything lives (cheat sheet)

| Layer | File / table | Lives on | Edit how |
|---|---|---|---|
| Transport model & behaviour | `gameobject_template` | World DB (server) | SQL |
| Moving-transport registration | `transports` | World DB (server) | SQL |
| Transport/flight route | `TaxiPath.dbc`, `TaxiPathNode.dbc` | **client + server** `Data\dbc` | DBC editor |
| Flight node (clickable point) | `TaxiNodes.dbc` | **client + server** | DBC editor |
| Flightmaster's known routes | `npc_taxi_nodes` (AC) / scripted | World DB | SQL |
| Vehicle definition | `Vehicle.dbc`, `VehicleSeat.dbc` | **client + server** | DBC editor |
| Creature → vehicle link | `creature_template.VehicleId` | World DB | SQL |
| Auto-seated passengers | `vehicle_template_accessory` | World DB | SQL |

> ⚠️ **DBC golden rule:** any `*.dbc` you change must be **byte-identical on the client and the server**. If
> they disagree, players rubber-band, see no movement, or get disconnected. SQL-only changes (the `transports`,
> `creature_template`, `vehicle_template_accessory` tables) need **no client patch** — that's why reuse is so
> much cheaper.

---

## Part 1 — Transports

A transport is a special **GameObject** (full GameObject reference: [GameObjects](#11-gameobjects)). Two
GameObject **types** matter here:

| GO `type` | Name | What it is | Path source |
|---|---|---|---|
| **11** | `MO_TRANSPORT` | A *moving* transport: boats & zeppelins that travel across a map (or between maps) carrying players who stand on them | A `TaxiPath` (its `Data0`) |
| **15** | `MO_TRANSPORT` (elevator) | An *in-place* lift/elevator: rises, falls, or slides on a short loop without crossing the map | Its own baked model animation (no waypoints to author) |

> 💡 In 3.3.5a's `gameobject_template`, the same `MO_TRANSPORT` concept covers both — what makes one an
> elevator vs a sailing boat is the **model's baked animation** and whether you give it a long `TaxiPath`.
> Practically: **type 15 = the simple in-place lift, type 11 = the model that follows a path.**

### 1a. The transports table

This SQL table registers a type-11 GameObject as a live moving transport at server startup.

| Column | What it does | Why / example |
|---|---|---|
| `entry`(=`guid` on some forks) | The `gameobject_template.entry` to spawn as a transport | Must already exist as a type-11 GO |
| `name` | Display/admin name | "The Cheeky Pearl" |
| `ScriptName` | Optional C++ script hook | Attach custom on-board logic ([C++](#20-cpp)); usually blank |

The **path** isn't in this table — it comes from the GameObject template's `Data0` (the `taxiPathId`). The
`transports` table just says "make this GO a real, moving, player-carrying transport."

> 💡 **Where the timing lives.** AzerothCore's `transports` table has *only* `entry`/`name`/`ScriptName` — the
> total loop time is computed from the path length and per-node `Delay` in `TaxiPathNode.dbc`. Some older
> TrinityCore forks added a `period` column (milliseconds for one full loop) on `gameobject_template.Data1` or
> on the transport row; AzerothCore ignores it and derives the period instead. If your fork has it and the boat
> arrives early/late, the period and your waypoint spacing disagree — fix the `Delay` values, not a magic
> number. **The two relevant `gameobject_template` columns for a type-11 transport are `Data0` = taxiPathId and
> `Data1` = moveSpeed (often left 0 to use the path's implicit speed).**

> ⚠️ Transports load **at worldserver startup**. `.reload` does **not** respawn or re-route them — you must
> **restart the worldserver** after changing a transport's template, table row, or path.

### 1b. TaxiPath.dbc and TaxiPathNode.dbc — the route

These two DBCs define every boat route, zeppelin route, *and* every player flight path (they're shared).

**`TaxiPath.dbc`** — one row = one whole path:

| Col | Field | What it does |
|---|---|---|
| 1 | `ID` | The path id. This is what you put in a transport GO's `Data0`, or what `TaxiPath.dbc` flight rows reference |
| 2 | `FromTaxiNode` | Start `TaxiNodes.dbc` id (use `0` for transports) |
| 3 | `ToTaxiNode` | End node id (`0` for transports) |
| 4 | `Cost` | Flight cost in copper (player taxi only; `0` for transports) |

**`TaxiPathNode.dbc`** — one row = one waypoint, in travel order:

| Col | Field | What it does | Why / example |
|---|---|---|---|
| 1 | `ID` | Unique row id | Any unused number |
| 2 | `PathID` | Which `TaxiPath` this node belongs to | Groups the waypoints |
| 3 | `NodeIndex` | Order along the path: 0, 1, 2… | The travel sequence; loops wrap last→0 |
| 4 | `MapID` | Map the waypoint sits on | `0` = Eastern Kingdoms, `1` = Kalimdor |
| 5–7 | `LocX/Y/Z` | World position of the waypoint | Where the boat/flier passes |
| 8 | `Flags` | `0` = pass through, `1` = **arrival event / stop** | Use `1` at docks |
| 9 | `Delay` | Seconds to **pause** at this node | Docking time at a port |
| 10 | `ArrivalEventID` | Fire a `game_event` on arrival | Optional ambience/cinematics |
| 11 | `DepartureEventID` | Fire a `game_event` on departure | Optional |

> 💡 The boat's **speed** is implicit: the engine moves it node-to-node and the spacing of your waypoints plus
> the per-node `Delay` set the timing. Tighter waypoints around curves = smoother turns.

### 1c. Worked example — an elevator (the easy entry)

The fastest possible transport: reuse a stock elevator model with **no DBC editing**. Full file:
[25-transports-vehicles-elevator.sql](files/25-transports-vehicles-elevator.sql). The essentials:

```sql
-- type 15 elevator, reusing a known-good animated lift display (7079)
INSERT INTO `gameobject_template`
  (`entry`,`type`,`displayId`,`name`,`size`,`Data0`, ...)
VALUES (990150, 15, 7079, 'Cheeky Cargo Lift', 1, 0, ...);

-- spawn it at the bottom of your shaft; the model animates itself
INSERT INTO `gameobject` (`id`,`map`,`position_x`,`position_y`,`position_z`, ...)
VALUES (990150, 0, -8830.0, 620.0, 93.0, ...);
```

Apply, then in-game:

```
.reload gameobject_template
.go xyz -8830 620 95 0
```

The lift rises and falls on its own; stand on the platform to ride it. If it doesn't move, the chosen
`displayId` has no baked animation — swap to a different known-good lift display (e.g. `195`, `7004`).

> 📸 *Screenshot slot: a player standing on the spawned elevator mid-rise -> save as
> assets/shots/25-transports-vehicles-elevator.png*

### 1d. Worked example — a boat on a route

Full file: [25-transports-vehicles-boat.sql](files/25-transports-vehicles-boat.sql). The cheap path is to
**reuse an existing ship `TaxiPath`** so you skip DBC editing entirely:

```sql
-- type 11 transport using the Booty Bay/Ratchet ship model + an existing path (Data0 = 2)
INSERT INTO `gameobject_template`
  (`entry`,`type`,`displayId`,`name`,`size`,`Data0`,`flags`, ...)
VALUES (990111, 11, 3015, 'The Cheeky Pearl', 1, 2, 40, ...);

-- register it as a live moving transport
INSERT INTO `transports` (`entry`,`name`,`ScriptName`)
VALUES (990111, 'The Cheeky Pearl', '');
```

Source it, then **restart worldserver** (transports load at boot). Your custom-named ship now sails the
existing route.

**For a brand-new route** you author `TaxiPath.dbc` (one row, your path id e.g. `9000`) and `TaxiPathNode.dbc`
(one row per waypoint). A minimal two-dock loop:

| ID | PathID | NodeIndex | Map | X | Y | Z | Flags | Delay |
|---|---|---|---|---|---|---|---|---|
| 701 | 9000 | 0 | 0 | -8400 | 1200 | 5 | 1 | 20 |
| 702 | 9000 | 1 | 0 | -8600 | 1000 | 5 | 0 | 0 |
| 703 | 9000 | 2 | 0 | -8900 | 700 | 5 | 0 | 0 |
| 704 | 9000 | 3 | 0 | -9100 | 400 | 5 | 1 | 20 |
| 705 | 9000 | 4 | 0 | -8900 | 700 | 5 | 0 | 0 |
| 706 | 9000 | 5 | 0 | -8600 | 1000 | 5 | 0 | 0 |

Then set the GO's `Data0 = 9000`, ship both edited DBCs to client `Data\dbc` **and** server `data/dbc`, and
restart. (The loop auto-wraps from the last index back to index 0.) Grab the dock/waypoint coordinates by
standing where you want them and reading `.gps` in-game (see [World Editing](#15-world-editing) for placing piers
and reading positions; [Debugging](#19-debugging) for chasing a path that won't move).

> ⚠️ A boat with a custom path that players can't see moving is almost always a **DBC mismatch** — the client's
> `TaxiPathNode.dbc` doesn't have your path id. Re-ship the exact same file you put on the server.

> 📸 *Screenshot slot: the named boat docked at a custom pier with players aboard -> save as
> assets/shots/25-transports-vehicles-boat.png*

---

## Part 2 — Player flight paths (taxi)

Flight paths reuse the same `TaxiPath` / `TaxiPathNode` machinery, plus two more pieces: the **clickable node**
and the **flightmaster NPC** that sells it.

### 2a. The pieces

| Piece | File / table | What it does |
|---|---|---|
| Clickable point | `TaxiNodes.dbc` | One row per flightmaster location: its name, map, and world position (the dot on your flight map) |
| The leg | `TaxiPath.dbc` | One row per *connection*: From node → To node, plus the gold `Cost` |
| The curve | `TaxiPathNode.dbc` | The actual waypoints the gryphon flies along that leg |
| The vendor | flightmaster NPC | A creature with `npcflag 8192` that opens the flight map and knows which nodes are unlocked |

**`TaxiNodes.dbc`** columns you care about:

| Col | Field | What it does |
|---|---|---|
| 1 | `ID` | Node id (referenced by `TaxiPath` From/To and by `npc_taxi_nodes`) |
| 2 | `MapID` | Which map the dot is on |
| 3–5 | `X/Y/Z` | Where the flightmaster stands / the dot appears |
| 6 | `Name` (localized, 16 string cols + flags) | "Cheekyport, Westfall" — must be set in the locale slot your client uses (column 0 = enUS) or the dot shows blank |
| 7 | `MountCreatureID[A]` | Alliance flight mount display (a `CreatureDisplayInfo` id, **not** a creature entry) |
| 8 | `MountCreatureID[H]` | Horde flight mount display |
| 9 | `Flags` | `1` = Alliance can use, `2` = Horde can use, `3` = both. **A `0` here makes the node invisible/unusable** — a common "my flightmaster does nothing" cause |
| 10 | `X/Y/Z (map-2)` | A second optional position used when the node sits on a transitioning map; leave matching the main coords unless you know you need it |

### 2b. The flightmaster NPC

The flightmaster is just a creature with one flag set:

| Field | Value | What it does |
|---|---|---|
| `creature_template.npcflag` | `8192` (`UNIT_NPC_FLAG_FLIGHTMASTER`) | Right-clicking opens the taxi map |
| `creature_template.gossip_menu_id` | optional | A greeting before the map |

**AzerothCore** also reads **`npc_taxi_nodes`** (a small table linking a creature to the `TaxiNodes` ids it
offers). **TrinityCore** historically discovers a flightmaster's node by proximity (the nearest `TaxiNodes`
entry) — check your core's docs, but on both you ultimately just place the flightmaster at the node's
coordinates.

### 2c. How players unlock and fly

1. A player walks up to a flightmaster → that node is **discovered** (added to the character's known taxi
   nodes; the dot turns from grey to available).
2. Clicking a destination node charges `TaxiPath.Cost` and flies them along the matching `TaxiPathNode` curve.
3. You connect two of your custom nodes by adding a `TaxiPath` row (From=A, To=B) **and** the
   `TaxiPathNode` waypoints for that path. Usually you add **two** paths (A→B and B→A).

> 💡 **Reuse shortcut:** to add a flightmaster at an *existing* node (say you built a town near Sentinel Hill),
> you may not need any DBC edit at all — place a `npcflag 8192` creature there and (AC) point `npc_taxi_nodes`
> at the existing `TaxiNodes` id. Brand-new destinations are what require DBC work.

> ⚠️ Forgetting the **return path** (B→A) is the classic mistake — players can fly *to* your zone but get
> stranded with no way back. Always author both directions.

> 📸 *Screenshot slot: the flight map with a newly-added custom node highlighted -> save as
> assets/shots/25-transports-vehicles-flightmap.png*

---

## Part 3 — Vehicles

A vehicle lets a player **control a creature** with a custom ability bar: siege engines, steerable drakes,
demolishers, turrets, even the cannons on a transport. Build creatures first in [Creatures](#04-creature);
the abilities a seat grants are [Spells](#09-spells).

### 3a. The chain

```
creature_template.VehicleId  ──► Vehicle.dbc (lists up to 8 SeatIDs)
                                     └──► VehicleSeat.dbc (one row per seat)
player gains SPELL_AURA_CONTROL_VEHICLE (aura 236) ──► seated + action bar swapped
vehicle_template_accessory ──► auto-seats other creatures (turrets/passengers)
```

### 3b. Vehicle.dbc

One row defines a *kind* of vehicle and which seats it has.

| Col | Field | What it does | Why / example |
|---|---|---|---|
| 1 | `ID` | The vehicle id (goes in `creature_template.VehicleId`) | `117` = WG Siege Engine |
| 2 | `Flags` | Behaviour bitmask | e.g. "no strafe", "fixed position" (turret), "disable pitch" |
| 3 | `TurnSpeed` / `PitchSpeed` | How fast it turns/pitches | Drakes pitch; tanks don't |
| 4 | `PitchMin` / `PitchMax` | Vertical aim limits | For aimable guns/flyers |
| 5 | `SeatID[0..7]` | The 8 seat slots → `VehicleSeat.dbc` ids | Slot 0 is usually the driver |
| … | power/camera/effect columns | Camera offsets, power display, etc. | Mostly leave at the cloned values |

> 💡 A vehicle has **up to 8 seats** (`SeatID[0]`–`SeatID[7]`). A solo siege might use only slot 0; a Naxxramas
> abomination-style vehicle uses several (driver + multiple gunners).

### 3c. VehicleSeat.dbc

One row per seat — this is where "driver vs passenger" and "what can this seat do" live.

| Col | Field | What it does | Why / example |
|---|---|---|---|
| 1 | `ID` | Seat id (referenced by `Vehicle.dbc.SeatID[n]`) | — |
| 2 | `Flags` | Seat behaviour bitmask | "can control", "can attack", "can exit", "shoulder mount" |
| 3 | `AttachmentID` | Which model attachment point the rider snaps to | Where the player visually sits |
| 4–6 | `AttachmentOffset X/Y/Z` | Fine-tune the seat position | Nudge a rider onto the saddle |
| 7 | `EnterPreDelay` / animations | Mount/dismount anims & timing | Smooth board/exit |
| 8 | `PassengerYaw/Pitch/Roll` | How the rider is oriented | Lying gunner vs upright driver |
| 9 | `ExitParam` columns | How/where you're ejected on exit | Don't dump players in geometry |

> 💡 The **driver** is whichever seat has the "can control" flag — that seat steers and gets the vehicle's
> action bar (the abilities come from the vehicle's spells, set up like any other [spell](#09-spells)). Other
> seats are passengers/gunners with their own (or no) abilities.

**The seat flags you actually set** (`VehicleSeat.dbc` Flags field is a bitmask — OR the values together):

| Bit value | Name | Why / example |
|---|---|---|
| `0x01` | `HAS_LOWER_ANIM_FOR_ENTER` | Plays an entry animation; cosmetic |
| `0x08` | `SHOULD_USE_VEH_SEAT_EXIT_ANIM_ON_VOLUNTARY_EXIT` | Smooth dismount |
| `0x800` | `CAN_CONTROL` | **The driver bit** — this seat steers and gets the action bar |
| `0x2000` | `CAN_ATTACK` | Passenger can use their own attacks/abilities from the seat |
| `0x4000000` | `ALLOW_TURNING` | Gunner seats that aim independently |
| `0x40` | `CAN_EXIT` | Player may leave voluntarily (right-click the buff). **Omit this for forced-ride boss/quest vehicles** |

> ⚠️ This is a **bitmask, not an enum** — `CAN_CONTROL | CAN_EXIT` = `0x800 + 0x40 = 0x840` (`2112` decimal). A
> seat with `CAN_CONTROL` but no `CAN_EXIT` traps the driver until the script ejects them — exactly what you want
> for a forced boss phase, exactly what you *don't* want for a parked siege engine.

**Vehicle.dbc Flags** (the per-vehicle bitmask, col 2) values worth knowing:

| Bit value | Name | Why / example |
|---|---|---|
| `0x02` | `NO_STRAFE` | Tanks/boats that can't slide sideways |
| `0x04` | `NO_JUMPING` | Most ground vehicles |
| `0x10` | `FIXED_POSITION` | A turret that rotates but never moves |
| `0x20` | `DISABLE_PITCH` | Ground vehicle that shouldn't tilt on slopes |
| `0x40000` | `IS_SEA_VEHICLE` / accepts passengers in combat | Used by some boat-style vehicles |

### 3d. creature_template fields that make a vehicle

| Field | What it does | Example |
|---|---|---|
| `VehicleId` | Links this creature to a `Vehicle.dbc` row — **this is what makes it a vehicle** | `117` |
| `npcflag` | `16777216` = `SPELLCLICK` so right-click boards it | board by clicking |
| `InhabitType` | `1` ground / `4` air / `7` anywhere | flying drake = include air |
| `faction` | Who it's friendly to | `35` = friendly-to-all for testing |
| `HealthModifier` etc. | Durability of the vehicle | siege engines are tanky |
| `unit_flags` | Add `UNIT_FLAG_PLAYER_CONTROLLED` behaviour as needed; many vehicles set `flags_extra` `0x80` (`CREATURE_FLAG_EXTRA_NO_TAUNT`) so they aren't yanked off course | keep the driver in control |
| `AIName` / `ScriptName` | Often `SmartAI` (empty `AIName`+`ScriptName` is fine for a plain rideable) | scripted vehicles use [SmartAI](#08-smartai) |
| `speed_walk` / `speed_run` | The vehicle's movement speed when driven | a fast drake vs a slow siege tank |
| `scale` (`size`) | Visual size | match the model so the camera sits right |

### 3e. Boarding: SPELL_AURA_CONTROL_VEHICLE

A player gets *into* a vehicle by receiving an aura whose effect is **`SPELL_AURA_CONTROL_VEHICLE` (aura type
236)**. That aura seats the caster in a specified seat and swaps their action bar to the vehicle's. Three common
ways to apply it:

| Method | How | When to use |
|---|---|---|
| **Spell click** | `npc_spellclick_spells` ties the `SPELLCLICK` npcflag to a control-vehicle spell (e.g. `46598` "Ride Vehicle (Hardcoded)") | The standard "right-click the siege engine to drive it" |
| **Cast a spell** | A spell with a `SPELL_AURA_CONTROL_VEHICLE` effect (quest item, ability) | Quest "use the harpoon gun", boss mind-control |
| **Script** | Eluna/C++ calls the board API | Scripted encounters ([Lua](#05-lua) / [C++](#20-cpp)) |

### 3f. vehicle_template_accessory — attached passengers & turrets

This World-DB table **auto-spawns a creature into a seat** when the vehicle spawns — for fixed turrets, mounted
cannons, gunner NPCs, or decorative riders.

| Column | What it does | Why / example |
|---|---|---|
| `entry` | The vehicle creature (the `creature_template.entry`) | `990170` |
| `accessory_entry` | The creature to auto-seat | a turret/gunner creature |
| `seat_id` | Which `Vehicle.dbc` seat slot (0–7) to fill | `7` for a rear turret |
| `mindifficulty`/`maxdifficulty` | Apply only on certain difficulties | normal vs heroic dungeon |
| `summontype` | How it's summoned (e.g. `6`/`8` = despawn with vehicle) | keep them tied to the vehicle |
| `summontimer` | Re-summon delay (ms) | replace destroyed turrets |
| `description` | Admin note | "rear turret gunner" |

> 💡 **`vehicle_template_accessory` vs `vehicle_accessory`.** The `_template_` table keys on the
> `creature_template.entry`, so **every** spawn of that creature gets the accessory — use this for siege engines,
> generic mounts, anything you `.npc add` repeatedly. The plain `vehicle_accessory` table keys on a specific
> spawn's **GUID** (`guid`, `accessory_entry`, `seat_id`, …) — use it when only *one* particular spawn (a named
> boss's chariot) should carry a passenger. Both exist on AzerothCore **and** TrinityCore with the same columns.

**`summontype` values** (the `TempSummonType` enum — pick one that despawns with the vehicle):

| Value | Meaning | Why / example |
|---|---|---|
| `6` | `TEMPSUMMON_CORPSE_TIMED_DESPAWN` | Common for turrets; corpse lingers then clears |
| `8` | `TEMPSUMMON_DEAD_DESPAWN` | Removed when the accessory dies |
| `7` | `TEMPSUMMON_CORPSE_DESPAWN` | Despawns on corpse removal |
| `3` | `TEMPSUMMON_TIMED_DESPAWN` | Fixed lifespan via `summontimer` |

### 3g. Worked example — a siege vehicle

Full file: [25-transports-vehicles-siege.sql](files/25-transports-vehicles-siege.sql). It **reuses Vehicle.dbc
id 117** (Wintergrasp Siege Engine — already has driver + gunner seats + ram/cannon abilities), so **no DBC
editing**. The core of it:

```sql
-- a creature that IS a vehicle: VehicleId 117, SPELLCLICK to board
INSERT INTO `creature_template`
  (`entry`,`name`,`modelid1`,`faction`,`npcflag`,`VehicleId`, ...)
VALUES (990170, 'Cheeky Siege Engine', 28312, 35, 16777216, 117, ...);

-- right-click -> cast "Ride Vehicle (Hardcoded)" -> you become the driver
INSERT INTO `npc_spellclick_spells` (`npc_entry`,`spell_id`,`cast_flags`,`user_type`)
VALUES (990170, 46598, 1, 0);

-- OPTIONAL: auto-seat a turret gunner in seat 7
INSERT INTO `vehicle_template_accessory`
  (`entry`,`accessory_entry`,`seat_id`,`summontype`,`summontimer`,`description`)
VALUES (990170, 990171, 7, 6, 30000, 'Cheeky Siege turret gunner');
```

Apply and test:

```
.reload creature_template
.reload npc_spellclick_spells
.npc add 990170
```

Right-click the war machine → you're the driver with the siege engine's bar. `.npc info` on it confirms the
`VehicleId`.

> 💡 **Want your own seats/abilities?** Then you *must* edit `Vehicle.dbc` (add a row with your `SeatID`s) and
> `VehicleSeat.dbc` (define each seat's flags/attachment/abilities), ship both to client **and** server, and
> restart. Reusing id `117` (or `160` Demolisher, etc.) avoids all of it — start there, customise later.

> ⚠️ A "vehicle" you can right-click but **can't board** is almost always a missing `npc_spellclick_spells`
> row, a wrong `npcflag`, or a `VehicleId` that doesn't exist in the DBC. Check all three.

> 📸 *Screenshot slot: a player driving the spawned siege engine with the vehicle action bar visible -> save as
> assets/shots/25-transports-vehicles-vehicle.png*

---

## Part 4 — A complete worked example, start to finish

The three examples above are deliberately "reuse-only" (no DBC editing). Here is the **hard, end-to-end case** —
a brand-new round-trip flight path between two custom towns — done in full, in order, so you see every DBC edit,
every SQL row, every command, and the exact in-game result. This is the workflow you'll repeat for any "real"
transport or flight path. Full server SQL: [25-transports-vehicles-flightpath.sql](files/25-transports-vehicles-flightpath.sql).

**Goal:** a player at *Cheekyport* (Eastern Kingdoms, `-9000 300 60`) can pay a flightmaster, ride a gryphon to
*Pearl Harbor* (`-8400 1500 10`), and fly back the other way.

### Step 1 — Pick non-colliding ids first
Stock 3.3.5a uses `TaxiNodes` ids up to ~250, `TaxiPath` ids up to ~700s, and `TaxiPathNode` ids into the tens
of thousands. Choose ranges that won't clash on a future client patch:
- TaxiNodes: `600`, `601`
- TaxiPath: `9100` (out), `9101` (back)
- TaxiPathNode: `70000+` block
- Creatures: `990600`, `990601` (the `990xxx` custom range used across this course)

### Step 2 — Edit the DBCs (the client+server half)
Open `TaxiNodes.dbc`, `TaxiPath.dbc`, `TaxiPathNode.dbc` in your DBC editor and add:

`TaxiNodes.dbc`:

| ID | MapID | X | Y | Z | Name(enUS) | MountA | MountH | Flags |
|---|---|---|---|---|---|---|---|---|
| 600 | 0 | -9000 | 300 | 60 | Cheekyport | 541 | 2224 | 3 |
| 601 | 0 | -8400 | 1500 | 10 | Pearl Harbor | 541 | 2224 | 3 |

`TaxiPath.dbc`:

| ID | FromTaxiNode | ToTaxiNode | Cost |
|---|---|---|---|
| 9100 | 600 | 601 | 1000 |
| 9101 | 601 | 600 | 1000 |

`TaxiPathNode.dbc` (note **NodeIndex 0 of each path sits on the source flightmaster's coords** — otherwise the
gryphon spawns in the wrong place):

| ID | PathID | NodeIndex | Map | X | Y | Z | Flags | Delay |
|---|---|---|---|---|---|---|---|---|
| 70000 | 9100 | 0 | 0 | -9000 | 300 | 60 | 0 | 0 |
| 70001 | 9100 | 1 | 0 | -8700 | 900 | 80 | 0 | 0 |
| 70002 | 9100 | 2 | 0 | -8400 | 1500 | 12 | 0 | 0 |
| 70010 | 9101 | 0 | 0 | -8400 | 1500 | 12 | 0 | 0 |
| 70011 | 9101 | 1 | 0 | -8700 | 900 | 80 | 0 | 0 |
| 70012 | 9101 | 2 | 0 | -9000 | 300 | 60 | 0 | 0 |

### Step 3 — Ship the DBCs to BOTH sides, byte-identical
- Server: copy all three edited DBCs into the worldserver's `data/dbc/` (or your MPQ-extracted dbc folder).
- Client: pack the **exact same files** into a patch MPQ (e.g. `patch-4.MPQ`) under `DBFilesClient\` and put it
  in every player's `Data\` (see [Engine Setup](#01-engine) and [Modules & patches](#16-modules); for building
  and shipping that patch to players via your updater, [Packaging & distribution](#18-packaging)). The most
  reliable check is a byte/hash compare of the server copy vs the one inside the patch.

### Step 4 — Add the server SQL
Run [25-transports-vehicles-flightpath.sql](files/25-transports-vehicles-flightpath.sql). It creates the two
flightmaster creatures (`npcflag 8192`), links them to nodes `600`/`601` via `npc_taxi_nodes` (AzerothCore), and
spawns them on the node coordinates.

### Step 5 — Load it
```
.reload creature_template
.reload npc_taxi_nodes        -- AC; skip on TC
```
Then **restart the worldserver** once so the new DBCs are read (a `.reload` does **not** re-read DBC files).

### Step 6 — Test in-game
```
.tele to your test town, or:
.go xyz -9000 300 61 0       -- stand at Cheekyport
```
Right-click *Wing Commander Cheeky* → the flight map opens, *Cheekyport* is already discovered, *Pearl Harbor* is
a selectable dot. Click it → 10 silver is deducted, a gryphon spawns under you and flies the `9100` curve. At
Pearl Harbor, right-click *Skipper Pearl* → select *Cheekyport* → you ride `9101` home.

**Expected result:** smooth flight both directions, no rubber-banding (proof your client+server DBCs match), gold
deducted per leg. If the destination dot is grey or missing, jump to the troubleshooting table below.

> 📸 *Screenshot slot: the flight map mid-route with both custom nodes visible -> save as
> assets/shots/25-transports-vehicles-roundtrip.png*

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Boat/zeppelin never moves, or other players see it parked while you see it move | `TaxiPath`/`TaxiPathNode.dbc` differ between client and server | Re-ship the **exact same** DBC files to client `Data\dbc` (in your patch MPQ) and server `data/dbc`; hash-compare them |
| Custom transport doesn't appear at all after restart | GO is `type 11` but not registered in the `transports` table, or `Data0` points at a non-existent `TaxiPath` id | Add the `transports` row; confirm the `TaxiPath.dbc` id in `Data0` exists; **restart** (not `.reload`) |
| Transport appears but you fall through / can't stand on it | Wrong/animation-less `displayId`, or the GO collision model doesn't match | Use a known-good transport `displayId`; verify the model has a deck (boats/zeppelins do, decorative props don't) |
| Flightmaster gossip opens but the destination dot is **grey** (un-clickable) | `TaxiNodes.dbc` `Flags` is `0` for that faction, or there's no `TaxiPath` connecting the two nodes | Set `TaxiNodes.Flags` to `3` (both factions); add the `TaxiPath` From→To row |
| Right-click the flightmaster does nothing | `npcflag` missing `8192`, or (AC) no `npc_taxi_nodes` link, or (TC) flightmaster not standing close enough to its node | Add `8192` to `npcflag`; add the `npc_taxi_nodes`/proximity link; place it on the node coords |
| You take off but the gryphon flies from the wrong spot / teleports | `TaxiPathNode` NodeIndex 0 isn't on the source node's coordinates | Make node index 0 of the path equal the `TaxiNodes` X/Y/Z |
| Vehicle can be right-clicked but you never board | Missing `npc_spellclick_spells` row, wrong `npcflag` (need `16777216` SPELLCLICK), or `VehicleId` not present in `Vehicle.dbc` | Add the spellclick row (spell `46598`); set the npcflag; verify the `VehicleId` exists in the DBC |
| Boarded but no action bar / can't steer | The seat you land in lacks the `CAN_CONTROL` (`0x800`) flag, or the vehicle has no spells assigned | Edit `VehicleSeat.dbc` so seat 0 has `CAN_CONTROL`; assign the vehicle's abilities ([spells](#09-spells)) |
| Can't get *out* of the vehicle | Driver seat lacks `CAN_EXIT` (`0x40`) | Add `CAN_EXIT` to the seat flags (or, for a forced phase, script the eject) |
| Auto-seated turret/gunner never spawns | `vehicle_template_accessory.seat_id` references an empty `Vehicle.dbc` `SeatID` slot, or `accessory_entry` creature doesn't exist | Point `seat_id` at a real populated slot; create the accessory creature first |
| Everything is correct but changes don't show | You ran `.reload` for a DBC change (DBCs are read at boot) | **Restart the worldserver**; `.reload` only re-reads SQL tables |

---

## Common mistakes & gotchas

- **`.reload` vs restart.** SQL tables (`transports`, `creature_template`, `npc_spellclick_spells`,
  `vehicle_template_accessory`, `npc_taxi_nodes`) take a `.reload`. **DBC files are only read at worldserver
  startup** — and the `transports` table itself is processed at boot, so changing a transport row *also* needs a
  restart, not a reload.
- **DBC must be on the client too.** Editing `TaxiPath`/`TaxiPathNode`/`TaxiNodes`/`Vehicle`/`VehicleSeat` only
  on the server gives you rubber-banding, invisible movement, or "node greyed out." The client needs the
  byte-identical file in a patch MPQ.
- **Forgetting the return path.** A `TaxiPath` is one-directional. You need A→B **and** B→A (two paths, two sets
  of `TaxiPathNode` rows) or players get stranded.
- **NodeIndex 0 not on the node.** The first waypoint of a flight path must equal the source `TaxiNodes` coords
  or the mount spawns in the wrong place / teleports.
- **Bitmask vs single value.** `VehicleSeat.Flags` and `Vehicle.Flags` are **bitmasks** — OR the bits, don't
  pick one. `CAN_CONTROL | CAN_EXIT` = `0x840`, not `0x800` or `0x40` alone.
- **`MountCreatureID` is a display id, not a creature entry.** `TaxiNodes` mount columns want a
  `CreatureDisplayInfo.dbc` id; a creature_template entry there shows the wrong/no model.
- **Wrong npcflag for the job.** Flightmaster = `8192` (`FLIGHTMASTER`); rideable vehicle = `16777216`
  (`SPELLCLICK`). Mixing them up is a classic "nothing happens on right-click."
- **Custom-id collisions.** Use a reserved range (this course uses `990xxx` for creatures/GOs and high
  `TaxiPath`/`TaxiPathNode` ids) so a future official-content client patch never overwrites your rows.
- **Reusing a vehicle id means reusing its seats AND its abilities.** `VehicleId 117` already has a ram and a
  cannon; if you want different abilities you must author your own `Vehicle.dbc`/`VehicleSeat.dbc` rows — you
  can't "tweak just the spells" of a reused id without forking the DBC.
- **Signed vs unsigned coords.** WoW world coordinates are signed floats; Eastern Kingdoms is mostly large
  *negative* X. Dropping a minus sign drops your boat across the map.
- **Type 11 vs type 15.** A moving boat is `type 11` (needs a `TaxiPath` in `Data0` + a `transports` row); an
  in-place elevator is `type 15` (self-animating, no path, no `transports` row). Using the wrong type is why a
  "boat" sits still or an "elevator" demands a path.

---

## FAQ

**Q: Can I make a custom transport/flight path with no DBC editing at all?**
A: For flight paths and moving boats with a *new route*, no — the route lives in `TaxiPath`/`TaxiPathNode.dbc`.
But you can reuse an **existing** route (point a type-11 GO's `Data0` at a stock ship path, or place a
flightmaster at an existing `TaxiNodes` id) and do it entirely in SQL. Elevators (type 15) and rideable vehicles
that reuse a stock `VehicleId` (e.g. 117) also need **zero** DBC edits.

**Q: My DBC edit works for me but not for other players. Why?**
A: You almost certainly only updated the server copy (or your own client). DBCs must be byte-identical on the
server *and inside a patch MPQ in every player's `Data\` folder*. Distribute the patch via your launcher/updater
(see [Modules & patches](#16-modules)).

**Q: How do I set how fast a boat travels?**
A: Speed is implicit — the engine moves the transport waypoint-to-waypoint, so **waypoint spacing + per-node
`Delay`** set the pace. Tighter waypoints on curves = smoother, slower turns; widely spaced points = faster
straights. AzerothCore derives the loop period from this; don't look for a single "speed" field on the
`transports` row.

**Q: Can a transport carry players between two different maps (continents)?**
A: Yes — `TaxiPathNode` rows include a `MapID` per waypoint, and the engine handles the map transition when the
`MapID` changes along the path (this is exactly how the stock Theramore↔Menethil boat works). Both maps' nodes
just live in the same `PathID`.

**Q: How do I give a vehicle its *own* abilities instead of the reused ones?**
A: The abilities come from the seat: the driver seat (with `CAN_CONTROL`) exposes the vehicle's spell bar, which
is built like any creature's spell list. To change them you generally author your own `Vehicle.dbc` +
`VehicleSeat.dbc` rows (so you own the seat layout) and assign the desired [spells](#09-spells). Reusing
`VehicleId 117` inherits its ram/cannon — you can't repoint just the spells without forking the DBC.

**Q: What's the difference between `vehicle_template_accessory` and `vehicle_accessory`?**
A: `_template_` is keyed by `creature_template.entry`, so **every** spawn of that creature auto-seats the
accessory — use it for generic siege engines. `vehicle_accessory` (no `_template_`) is keyed by a specific
spawn's **GUID**, so only that one placed creature gets the passenger — use it for a unique scripted/boss
vehicle. Same columns on AzerothCore and TrinityCore.

**Q: A player logged out / disconnected while in a vehicle and came back stuck. How do I prevent that?**
A: Make sure the controlling seat has `CAN_EXIT` (`0x40`) so they can always voluntarily leave, and that the
vehicle creature despawns cleanly (sane `spawntimesecs` / accessory `summontype` like `6` or `8`). For scripted
encounters, eject occupants in your [SmartAI](#08-smartai)/[Eluna](#05-lua) script on reset/evade.

**Q: Why does my flight map dot show up but the name is blank?**
A: `TaxiNodes.dbc` has a localized name across multiple string columns; the client reads the slot for its locale.
Fill the enUS column (and the locale you actually run) — a name only in an unused locale slot renders empty.

---

## AzerothCore vs TrinityCore differences

| Topic | AzerothCore | TrinityCore (3.3.5) |
|---|---|---|
| Moving-transport table | `transports` (entry, name, ScriptName) | `transports` (same key columns; older forks had a `period` column AC omits) |
| Flightmaster nodes | `npc_taxi_nodes` table links creature → node ids | Often discovered by nearest `TaxiNodes` proximity; check fork |
| Spell-click boarding | `npc_spellclick_spells` | `npc_spellclick_spells` (same) |
| Vehicle accessories | `vehicle_template_accessory` (+ `vehicle_accessory` per-spawn) | Same two tables |
| DBC handling | identical — both load `data/dbc`; client must match | identical |
| `creature` spawn key | Recent AC uses `id1`/`id2`/`id3` (random-spawn pool) — use `id1` | TC uses a single `id` column |
| Transport extra timing | No `period` column; loop time derived from path + `Delay` | Some forks keep `gameobject_template.Data1`/a `period`; if present it can override derived timing |
| Flightmaster discovery | `npc_taxi_nodes` table is authoritative | Nearest-`TaxiNodes` proximity from the flightmaster's spawn position |
| `.npc add` / `.gobject add` | identical command syntax | identical |
| DB layout | World DB schema lives in `acore_world` | Default `world` (3.3.5 branch); column meanings match |
| Spawn DELETE-before-INSERT | AC SQL convention is `DELETE` then `INSERT` for idempotent patches | TC same convention |

> Both cores share the **DBC files** (TaxiPath, TaxiPathNode, TaxiNodes, Vehicle, VehicleSeat) — those are the
> client's data format, not a core invention. Only the **SQL tables** differ slightly.

---

## Tools

| Tool | Use |
|---|---|
| **DBC editor** (WDBX Editor, MyDbcEditor, or a CSV round-trip) | Read/edit `TaxiPath/TaxiPathNode/TaxiNodes/Vehicle/VehicleSeat.dbc` |
| **A GameObject/creature display browser** (WoW Model Viewer, listfile) | Find a transport/elevator/vehicle `displayId` to reuse |
| **HeidiSQL / MySQL Workbench** | Edit `transports`, `creature_template`, `vehicle_template_accessory` |
| **In-game GM commands** | `.npc add`, `.go xyz`, `.npc info`, `.gobject add`, `.reload …` |
| **Existing DBC dumps / wowdev wiki** | Look up real path ids, vehicle ids, and seat layouts to clone |

---

## Things to try

- **Elevator first** — spawn the reuse-an-elevator example and ride it; change `displayId` to test which lift
  models animate.
- **Rename a real boat** — point a type-11 GO at an existing ship path (`Data0`), register it in `transports`,
  and watch your custom-named ship sail a real route (no DBC).
- **A two-dock ferry** — author a small `TaxiPathNode` loop between two of your custom piers with `Delay` 20 at
  each dock.
- **A round-trip flight** — add two flightmasters and the A→B *and* B→A `TaxiPath` rows so players can return.
- **Clone a siege engine** — run the vehicle example, then swap `VehicleId` to `160` (Demolisher) to feel a
  different seat/ability layout.
- **Add a turret** — make a simple turret creature and auto-seat it via `vehicle_template_accessory`.
- **A boss vehicle phase** — script a [SmartAI](#08-smartai)/[Eluna](#05-lua) encounter that puts players into
  a vehicle for a [dungeon/boss](#12-dungeons-bosses) mechanic.

---

## Build & verify checklist

- [ ] Decide **reuse vs new**: reusing an existing path/vehicle id = **no DBC edit, no client patch**
- [ ] **Elevator**: type-15 GO with an animated `displayId`; spawned; rises/falls
- [ ] **Boat**: type-11 GO with `Data0` = a path id; row in `transports`; **worldserver restarted**
- [ ] New route: `TaxiPath.dbc` row + ordered `TaxiPathNode.dbc` rows; **same DBCs on client + server**
- [ ] **Flight path**: `TaxiNodes` point(s) + `TaxiPath` A→B **and** B→A + flightmaster `npcflag 8192`
- [ ] Flightmaster linked to its node(s) (AC: `npc_taxi_nodes`)
- [ ] **Vehicle**: creature with `VehicleId` pointing at a real `Vehicle.dbc` row
- [ ] Boarding works: `npc_spellclick_spells` (or a control-vehicle spell) applies `SPELL_AURA_CONTROL_VEHICLE`
- [ ] Optional turrets/passengers via `vehicle_template_accessory`
- [ ] Tested in-game (`.npc add`, `.go xyz`, `.npc info`); no rubber-banding (= DBCs match)

---

## ✅ You learned

- **Transports** are GameObjects: **type 15** elevators (self-animating, easiest) and **type 11** moving
  boats/zeppelins, registered in the **`transports`** table and routed by **`TaxiPath.dbc` / `TaxiPathNode.dbc`**
  (with full column meanings).
- **Player flight paths** reuse the same path DBCs plus **`TaxiNodes.dbc`** clickable points and a flightmaster
  creature (`npcflag 8192`) — and you always author **both directions**.
- **Vehicles** = a creature with a **`VehicleId`** → **`Vehicle.dbc`** (up to 8 seats) → **`VehicleSeat.dbc`**
  (driver vs passenger, abilities), boarded via **`SPELL_AURA_CONTROL_VEHICLE`**, with passengers/turrets from
  **`vehicle_template_accessory`**.
- The **reuse-first** strategy that avoids DBC editing and client patches entirely, three worked SQL examples,
  the tools, the AC vs TC differences, and how to verify each one.

Next: [Battlegrounds & Arenas](#26-pvp) — the most replayable content on a realm.
