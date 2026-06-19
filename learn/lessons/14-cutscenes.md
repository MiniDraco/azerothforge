<!-- pass2-complete -->
# Cutscenes & Cinematics

The dramatic payoff of a quest line is the moment the player stops *playing* and starts *watching* — the
camera takes over, an NPC steps forward, a spell goes off, the music swells, and the story **plays**. WoW
3.3.5 gives you two completely different machines for this, and a serious mod uses both. The first is a
fully scripted **"director" sequence** written in [Eluna](#05-lua): you lock the player into a cinematic
frame, then puppeteer NPCs in real time — no client files, infinitely flexible, reactive to game state. The
second is a **true Blizzard-style camera cutscene** baked into client data (`.dbc` + a camera `.m2`): the
swooping pre-rendered-feel flights you see at zone intros, triggered with a single server call. This lesson
is the *complete* guide to both — every method, every DBC column, when to reach for which, how to combine
them, how to verify them, and the mistakes that leave players rooted in place forever.

> **The one-sentence model:** a cutscene is just **"take control → play beats on a timeline → give control
> back."** Approach A does all three in Lua on the server; Approach B hands the *camera* to the client and
> does nothing else. Everything below is detail on those three steps.

![Two roads to a cutscene: a trigger in Eluna can either drive Approach A — take control with cinematic mode, choreograph NPCs with movement, yells, spells and sounds, then release — or fire Approach B, a baked DBC camera flight that chains CinematicSequences.dbc to CinematicCamera.dbc to a camera .m2](assets/14-cutscenes.svg)

⬇ Downloadable examples (full, commented, ready to apply):
[director finale scene](files/14-cutscenes-director-finale.lua) ·
[DBC camera trigger + combo](files/14-cutscenes-dbc-trigger.lua) ·
[end-to-end walkthrough (Lua)](files/14-cutscenes-walkthrough.lua) ·
[walkthrough DB rows (SQL)](files/14-cutscenes-walkthrough.sql)

> 💡 **Tip:** start with **Approach A (Eluna director)** for almost everything. It needs zero client edits,
> reloads instantly with `.reload eluna`, and reacts to live game state. Reach for **Approach B (DBC camera)**
> only when you specifically want a *fixed camera flight* with that official, on-rails feel — and even then,
> you'll usually chain the two.

> ⚠️ **The golden safety rule of cutscenes:** if you take control away from the player, you **must** give it
> back — on every path, including failure. A scene that roots the player and then errors before the release
> event leaves them **frozen in place with letterbox bars until relog**. Every example here ships a timed
> *safety-net* release. Build that habit now.

Read [Eluna scripting](#05-lua), [Creatures](#04-creature), [Phasing & Conditions](#13-phasing-conditions),
and [Sounds (lesson 10)](#10-mounts-pets-sounds) first — director scenes lean on all four.

---

## Approach A — "Director" cutscenes in Eluna

This is the technique most custom servers use for in-engine story beats. You **lock the player into a
cinematic frame**, then drive NPCs with movement, dialogue, spells, and sounds on a timeline of delayed
events, and finally release. It is 100% server-side, hot-reloadable, and can read and change live game state
(who's nearby, the player's class, quest progress, the time of day). This is how Wrathgate-style staged
moments are built on a 3.3.5 core.

### Step 1 — Take control (the cinematic frame)

"Taking control" means three independent things, and you usually want all three:

| Call | What it does | Why / example |
|---|---|---|
| `player:SetCinematicMode(true)` | draws the black **letterbox bars** top & bottom and hides most of the UI | the visual signal "a cutscene is playing"; pass `false` to remove |
| `player:SetRooted(true)` | freezes the unit in place (can't walk/turn) | stops the player wandering out of frame mid-scene |
| `player:SetClientControl(player, 0)` | revokes the **client's authority** over the unit (`0` = off, `1` = on) | the deepest lock — the client can't even send movement; prevents desync/cheating. (Some Eluna builds name it `SetClientControl`; guard with `if player.SetClientControl then`) |
| `player:SetInCombatWith` / `player:RemoveFromWorld` | *avoid* during a scene | a player in combat can't be cleanly rooted; clear combat first if needed |

> 💡 The three lock layers are independent. `SetCinematicMode` alone gives bars but the player can still
> walk; `SetRooted` alone freezes movement but leaves the UI. For a clean scene, set all three, and remember
> the symmetric `false` / `1` calls to undo each.

### Step 2 — Choreograph the beats (the timeline)

The whole "movie" is a list of **(time → do this)** built with `player:RegisterEvent(fn, delayMs, repeats)`.
Each beat — a step, a line, a spell, a sound — is one delayed, single-shot event (`repeats = 1`). The
director methods you'll combine:

| Method | What it does | Why / example |
|---|---|---|
| `creature:MoveTo(id, x, y, z, run)` | sends the actor to a point (`run=true` runs, `false` walks) | the villain strides toward the player; `id` is a tag you choose for the move |
| `creature:MovePoint(id, x, y, z)` | TC-style point move (same idea) | use whichever your Eluna build exposes |
| **Waypoints** (`creature_addon` / `waypoint_data`, lesson [08](#08-smartai)) | a pre-authored path the actor walks | longer or curved actor routes than a single `MoveTo` |
| `creature:SendUnitYell(text, lang)` | the actor **yells** a line (red, wide radius); `lang 0` = universal | the big dramatic lines everyone nearby reads |
| `creature:SendUnitSay(text, lang)` | the actor **says** a line (white, short radius) | quieter dialogue beats |
| `creature:SendUnitWhisper(text, lang, player)` | whispers to one player | private narration to the watcher |
| **`creature_text`** + `creature:SendCreatureText(groupId, target)` | plays a pre-defined, optionally **localized** line set | the *right* way for shipped content — text lives in DB, supports sound/emote per line (lesson [08](#08-smartai)/[35](#localization)) |
| `creature:Emote(emoteId)` | one-shot animation (e.g. `25` roar, `5` exclaim, `15` shout) | body language: a roar on the threat line |
| `creature:SetEmoteState(emoteId)` | a *held* animation (e.g. `9` kneel) | an actor kneeling for the whole scene |
| `creature:CastSpell(target, spellId, triggered)` | the actor casts a spell (`triggered=true` = instant, no cost) | the visible magic of the moment; great for big visual spell ids (lesson [09](#09-spells)) |
| `creature:SetFacing(orientation)` / `creature:SetFacingToObject(obj)` | turn the actor to an angle / toward someone | make the villain face the player before speaking |
| `player:PlayDirectSound(soundId, player)` | plays a **DBC SoundEntries** id to one player only | a sound *sting* heard by the watcher, not the whole zone (lesson [10](#10-mounts-pets-sounds)) |
| `creature:PlayDistanceSound` / `map:PlayDirectSound` | sound to everyone in range / on a map | shared ambient stings for group scenes |
| `player:SummonCreature(entry, x, y, z, o, spawnType, despawnMs)` | spawns an **actor** for the scene | bring the villain in; see spawn types below |
| `creature:DespawnOrUnsummon(delayMs)` | removes the actor | clean up when the scene ends |
| `player:SetData(k, v)` / `player:GetData(k, v)` | per-session flags | gate "play once" so a scene doesn't re-trigger |

**Summon spawn types** (the `spawnType` arg to `SummonCreature`) — pick one so your actor cleans itself up:

| Value | Constant | Behavior |
|---|---|---|
| `1` | `TEMPSUMMON_TIMED_DESPAWN` | despawns after `despawnMs`, regardless of combat |
| `3` | `TEMPSUMMON_TIMED_DESPAWN_OUT_OF_COMBAT` | despawns after the timer **once out of combat** |
| `4` | `TEMPSUMMON_CORPSE_DESPAWN` | stays until its corpse decays |
| `8` | `TEMPSUMMON_DEAD_DESPAWN` | **recommended for actors** — timed, but a safe auto-clean backstop |
| `0` | `TEMPSUMMON_MANUAL_DESPAWN` | you must `DespawnOrUnsummon` it yourself |

> 💡 Always give scene actors a despawn timer (e.g. `8` with 30000 ms). If your release event never fires
> (a bug, a logout), the engine still removes the actor instead of leaving a confused NPC standing in the
> world forever.

### Step 3 — Make it private with phasing

By default everyone nearby sees your summoned villain and hears the yells — which ruins a *personal* story
beat and causes chaos in a busy hub. The fix is [phasing](#13-phasing-conditions): put the watcher into a
private phase, summon the actors into the **same** phasemask, and only that player sees the show.

```lua
local scenePhase    = 2
local originalPhase = player:GetPhaseMask()
player:SetPhaseMask(scenePhase, true)            -- watcher steps into a private phase
local villain = player:SummonCreature(VILLAIN, x, y, z, o, 8, 30000)
villain:SetPhaseMask(scenePhase, true)           -- actor joins the same phase
-- ... scene ...
player:SetPhaseMask(originalPhase, true)         -- ALWAYS restore at the end
```

> ⚠️ Restoring the phase is part of "give control back." A player stranded in phase `2` will see an empty
> world (no other players, no normal NPCs). Restore `originalPhase` on the release event **and** on the
> safety-net event.

### Step 4 — Release control (and clean up)

The mirror of step 1, run as the final timeline beat:

```lua
player:SetRooted(false)
if player.SetClientControl then player:SetClientControl(player, 1) end  -- control back ON
player:SetCinematicMode(false)                                          -- bars away
player:SetPhaseMask(originalPhase, true)                                -- back to the world
villain:DespawnOrUnsummon(0)                                            -- remove the actor
player:SendBroadcastMessage("|cffffd700The battle begins!|r")          -- payoff text
```

### A full worked finale scene

This is the complete, applyable script (also in
[14-cutscenes-director-finale.lua](files/14-cutscenes-director-finale.lua)). On accepting the finale quest
it privately phases the player, letterboxes and freezes them, summons a villain, runs a five-beat timeline
(walk → taunt + roar → sound sting → threat + spell → release), then restores everything — with a longer
safety-net release in case anything desyncs.

```lua
local FINALE      = 800012     -- quest that starts the scene (lesson 06)
local VILLAIN     = 900400     -- creature_template entry of the actor (lesson 04)
local DOOM_SPELL  = 12654      -- a visible spell the villain casts
local STING_SOUND = 8585       -- a SoundEntries.dbc id played to the watcher (lesson 10)

local function ReleasePlayer(player)
    if not player then return end
    player:SetRooted(false)
    if player.SetClientControl then player:SetClientControl(player, 1) end
    player:SetCinematicMode(false)
end

RegisterPlayerEvent(31, function(event, player, quest)   -- 31 = ON_QUEST_ACCEPT
    if quest ~= FINALE then return end

    -- private phase so only this player sees the scene
    local scenePhase    = 2
    local originalPhase = player:GetPhaseMask()
    player:SetPhaseMask(scenePhase, true)

    -- take control
    player:SetCinematicMode(true)
    player:SetRooted(true)
    if player.SetClientControl then player:SetClientControl(player, 0) end

    local px, py, pz, po = player:GetX(), player:GetY(), player:GetZ(), player:GetO()
    local villain = player:SummonCreature(VILLAIN, px + 15, py, pz, po + 3.14, 8, 30000)
    if villain then villain:SetPhaseMask(scenePhase, true); villain:SetFacing(po + 3.14) end

    -- timeline
    player:RegisterEvent(function() if villain then villain:MoveTo(1, px+4, py, pz, true) end end, 500, 1)
    player:RegisterEvent(function()
        if villain then villain:SendUnitYell("So... you've come at last.", 0); villain:Emote(25) end
    end, 2500, 1)
    player:RegisterEvent(function() player:PlayDirectSound(STING_SOUND, player) end, 4500, 1)
    player:RegisterEvent(function()
        if villain then villain:SendUnitYell("This ends now!", 0); villain:CastSpell(player, DOOM_SPELL, true) end
    end, 6000, 1)
    player:RegisterEvent(function()
        ReleasePlayer(player)
        player:SetPhaseMask(originalPhase, true)
        if villain then villain:DespawnOrUnsummon(0) end
        player:SendBroadcastMessage("|cffffd700The battle for the village begins!|r")
    end, 9000, 1)

    -- safety net: never leave the player rooted, even if the scene desyncs
    player:RegisterEvent(function() ReleasePlayer(player); player:SetPhaseMask(originalPhase, true) end, 15000, 1)
end)
```

> 📸 *Screenshot slot: the finale scene mid-play — letterbox bars visible, villain mid-yell in front of the
> rooted player -> save as assets/shots/14-cutscenes-director-scene.png*

### Useful Eluna methods for director cutscenes (reference)

| Method | Object | What it does |
|---|---|---|
| `SetCinematicMode(bool)` | Player | letterbox bars on/off |
| `SetRooted(bool)` | Unit/Player | freeze/unfreeze movement |
| `SetClientControl(unit, 0/1)` | Player | revoke/grant client authority over a unit |
| `RegisterEvent(fn, ms, repeats)` | Player/Creature/global | the timeline scheduler (`repeats=1` = one-shot, `0` = forever) |
| `RemoveEventById` / `RemoveEvents` | Player/Creature | cancel scheduled beats (e.g. if the player dies mid-scene) |
| `SummonCreature(entry,x,y,z,o,type,ms)` | Player/WorldObject | spawn an actor |
| `DespawnOrUnsummon(ms)` | Creature | remove an actor |
| `MoveTo(id,x,y,z,run)` / `MovePoint` | Creature | move an actor to a point |
| `SetFacing(o)` / `SetFacingToObject(obj)` | Unit | turn an actor |
| `SendUnitYell/Say/Whisper(text,lang[,target])` | Unit | spoken lines |
| `SendCreatureText(group,target)` | Creature | play a `creature_text` line set (localizable) |
| `Emote(id)` / `SetEmoteState(id)` | Unit | one-shot / held animation |
| `CastSpell(target,spell,triggered)` | Unit | cast a spell for visual effect |
| `PlayDirectSound(id,player)` | Player | sound to one player |
| `PlayDistanceSound(id[,target])` | WorldObject | sound to everyone in range |
| `SetPhaseMask(mask,update)` / `GetPhaseMask()` | WorldObject | private-scene phasing |
| `SetData/GetData(key[,default])` | Object | "play once" flags |
| `SendBroadcastMessage(text)` | Player | chat-frame text (use `|cAARRGGBB...|r` colour codes) |
| `Teleport(map,x,y,z,o)` | Player | reposition the watcher for a better camera angle before starting |

> 💡 **AzerothCore vs TrinityCore:** the Eluna API is shared, so the same script generally runs on both. The
> usual gaps are naming (`MoveTo` vs `MovePoint`, presence of `SetClientControl`) and event-id numbers. When
> a method is missing, check the [Eluna API docs](https://elunaluaengine.github.io/) and substitute the
> equivalent. Phasing semantics are identical on both for 3.3.5.

### Player event ids that trigger scenes (reference)

`RegisterPlayerEvent(<id>, fn)` is how most director scenes start. These are the ids you'll actually use as
cutscene triggers (full list in the [Eluna docs](https://elunaluaengine.github.io/)):

| Id | Event | Handler args | Why / example for cutscenes |
|---|---|---|---|
| `31` | `PLAYER_EVENT_ON_QUEST_ACCEPT` | `(event, player, quest)` | start the scene the moment a quest is **accepted** (`quest` is the quest id) |
| `32` | `PLAYER_EVENT_ON_QUEST_COMPLETE` | `(event, player, quest)` | start it on **turn-in** — the most common payoff trigger |
| `27` | `PLAYER_EVENT_ON_MAP_CHANGE` | `(event, player)` | fire a zone-intro DBC flight on first entry (gate with `GetData`) |
| `3` | `PLAYER_EVENT_ON_ENTER_COMBAT` | `(event, player, enemy)` | pre-boss cinematic when combat begins (use carefully — don't root in combat) |
| `4` | `PLAYER_EVENT_ON_LEAVE_COMBAT` | `(event, player)` | post-fight beat once combat clears |
| `25` | `PLAYER_EVENT_ON_KILL_CREATURE` | `(event, player, creature)` | a victory cutscene when a named NPC dies |
| `8` | `PLAYER_EVENT_ON_DELETE` *(varies)* | — | **verify ids on your build** — the enum order can differ slightly between Eluna versions; `print()` to confirm before shipping |

> ⚠️ The exact numbers come from your build's `LuaEngine` Player-hook enum. `31`/`32` are stable across
> mainstream AzerothCore and TrinityCore Eluna, but if a hook never fires, confirm the id with a `print()` at
> the top of the handler and watch the worldserver console. You can also bind on the creature side with
> `RegisterCreatureEvent` (e.g. on-spawn, on-reach-waypoint) to drive beats from the actor instead of the player.

---

## Approach B — true Blizzard-style camera cutscenes (DBC)

These are the swooping, on-rails camera flights — zone intros, the death-knight starting cinematic, login
flights. The camera's motion is **keyframed animation baked into a camera `.m2` model**, anchored in the
world by two **DBC** (client database) files. Crucially this is **client-side**: the flight plays entirely
on the player's machine from their MPQ data. The server's only job is to say *"play sequence N."*

> **DBC** = DataBaseClient: read-only tables the client loads from `DBFilesClient\*.dbc` inside its MPQs.
> See [Engine Setup](#01-engine) and [Packaging](#18-packaging) for how DBCs are edited and shipped.

### The data chain

```
player:SendCinematicStart(seqId)
        │
        ▼
CinematicSequences.dbc   row #seqId   ── Camera[0..7] ──►   CinematicCamera.dbc
                                                                    │
                                                  model column ─────┼──►  camera .m2 (keyframed flight path)
                                                  root X/Y/Z  ──────┘     (anchored at these world coords)
```

### CinematicSequences.dbc — columns

| Column | Type | What it holds | Why / example |
|---|---|---|---|
| `ID` | uint | the **sequence id** you trigger | this is the number `SendCinematicStart` takes; pick a high unused id like `9001` |
| `SoundID` | uint (SoundEntries.dbc) | a sound played for the whole sequence | the cinematic's music/voiceover; `0` for none |
| `Camera[0]` | uint (CinematicCamera.dbc) | the **first** camera leg | the main link out to your camera definition |
| `Camera[1..7]` | uint (CinematicCamera.dbc) | up to 8 chained camera legs | multi-shot flights; leave `0` to end the chain |

### CinematicCamera.dbc — columns

| Column | Type | What it holds | Why / example |
|---|---|---|---|
| `ID` | uint | the camera id referenced by `CinematicSequences.Camera[n]` | the id you put in the sequence row |
| `Model` (a.k.a. `FileDataID`/filename) | string/uint | path to the **camera `.m2`** that holds the flight animation | e.g. `Cameras\\MyIntro.m2`; this is the keyframed path |
| `SoundID` | uint (SoundEntries.dbc) | optional per-camera sound | layered audio per leg |
| `OriginX` / `OriginY` / `OriginZ` | float | the **root world coordinates** the camera path is anchored to | the path inside the `.m2` is relative; these place it in your zone |
| `OriginFacing` | float | rotation of the anchored path (radians) | aim the whole flight in the right direction |

> ⚠️ **Root coordinates are the #1 gotcha.** The camera path baked in the `.m2` is *relative to the origin*.
> If `OriginX/Y/Z` don't match the spot in your zone where the action happens, the camera flies through empty
> sky or underground. Stand at the target location in-game, read your coordinates (`.gps` as a GM), and put
> them in the `Origin*` columns.

> 💡 **`Model` storage detail.** In 3.3.5 `CinematicCamera.dbc`, the model is referenced by a **path string**
> to the camera `.m2` under `DBFilesClient`-relative model paths (e.g. `Cameras\\MyIntro.m2`), unlike Cataclysm+
> which uses a numeric `FileDataID`. Use backslashes and match the case/path exactly as packed in the MPQ, or
> the client loads no flight and the cinematic silently does nothing.

> 💡 **Coordinate system.** The `Origin*` columns use **server/world coordinates** (the same X/Y/Z `.gps`
> reports), not client map-relative coordinates — paste `.gps` output directly. `OriginFacing` is in **radians**
> (`0`–`2π`), not degrees.

### The camera `.m2` (the flight path)

The actual motion is animation data inside an `.m2` model that has a *camera* attached. You have three
options, easiest first:

1. **Reuse an existing cinematic camera** — point `CinematicCamera.Model` at a stock camera `.m2` already in
   the client and just retarget it with new `Origin*` coords. Fastest; limited to existing flight shapes.
2. **Edit an existing camera `.m2`** in a model tool to retime/retarget keyframes. Medium effort.
3. **Author a new camera path** from scratch (keyframe position + target over time). Advanced model-editing
   work; this is the only way to get a bespoke flight.

### Building and triggering one — step by step

1. **Author/borrow the camera `.m2`** with the flight you want.
2. **Add a `CinematicCamera.dbc` row**: new `ID`, `Model` = your camera `.m2`, `Origin*` = the world coords
   where the action sits, `OriginFacing` = the aim.
3. **Add a `CinematicSequences.dbc` row**: new `ID` (your **sequence id**), `Camera[0]` = the camera id from
   step 2 (chain more in `Camera[1..7]` if multi-shot), optional `SoundID`.
4. **Ship the DBCs + the `.m2`** inside the **client** `patch-MOD.MPQ` (lesson [18](#18-packaging)). Camera
   cutscenes are client-side — **no server DBC is needed to play**, but the sequence id must exist in *every*
   player's MPQ or it silently does nothing for them. After swapping DBCs, **delete the client's `Cache\WDB`
   folder** so it doesn't serve a stale cached table, and make sure the MPQ name sorts **after** the base
   patches (e.g. `patch-Z.MPQ` / `patch-MOD.MPQ`) so your rows win.
5. **Trigger it** from Eluna or a quest:
   ```lua
   player:SendCinematicStart(9001)   -- the CinematicSequences.dbc ID
   ```

Full trigger patterns (quest accept, a `.playcine` GM command, first zone entry, and the A+B combo) are in
[14-cutscenes-dbc-trigger.lua](files/14-cutscenes-dbc-trigger.lua):

```lua
local MY_SEQUENCE = 9001
RegisterPlayerEvent(31, function(event, player, quest)   -- ON_QUEST_ACCEPT
    if quest == 800020 then player:SendCinematicStart(MY_SEQUENCE) end
end)
```

> 💡 **Movies vs cinematics.** 3.3.5 also has `Movie.dbc` (pre-rendered video files, `.avi`), triggered with
> `player:SendMovieStart(movieId)`. That's for shipping an actual video clip, not an in-engine camera flight —
> mentioned for completeness; the DBC *camera* chain above is what people mean by "custom cutscene."

> 📸 *Screenshot slot: a custom DBC camera flight in progress over your zone -> save as assets/shots/14-cutscenes-dbc-flight.png*

---

## Which approach — and combining them

| You want… | Use | Why |
|---|---|---|
| Reactive story beats tied to game state | **A — Eluna director** | reads/changes live state; no client edits; instant reload |
| NPCs that move, speak, cast, react | **A — Eluna director** | the only one that can puppeteer units |
| A personal scene only the questing player sees | **A + phasing** | private phase hides it from the hub |
| A grand fixed camera flight (zone intro feel) | **B — DBC camera** | on-rails, "official" swoop the engine renders |
| The same intro flight for everyone, every time | **B — DBC camera** | client-side, deterministic, no server load |
| A shipped pre-rendered video | `Movie.dbc` + `SendMovieStart` | plays an actual `.avi` |

**Combine them** for the best result: fire a **DBC camera flight (B)** to set the scene, then after its known
duration hand off to an **Eluna director (A)** for the live action and dialogue. There's no "cinematic
finished" event in 3.3.5 Eluna, so you wait the flight's measured run-time with a `RegisterEvent` timer, then
start the director beats — exactly the combo pattern in the downloadable trigger file.

---

## Complete worked example — "The Betrayal at Goldshire" (start to finish)

The finale snippet above is Lua-only and assumes the actor and quest already exist. Here is the **entire
pipeline** for one realistic scene, in the exact order you'd actually do it, with every DB row, every command,
and the in-game result. Full files: [walkthrough Lua](files/14-cutscenes-walkthrough.lua) and
[walkthrough SQL](files/14-cutscenes-walkthrough.sql).

**Goal:** when the player turns in quest `800050` to the Goldshire Innkeeper, a private cinematic plays — a
hooded villain walks up, yells a localized line, roars, casts a visible spell, a music sting plays for the
watcher only — then control is returned cleanly.

**1. Create the actor** (`creature_template` entry `900400`, [lesson 04](#04-creature)). Mind the AC/TC split:
on TrinityCore the model is `modelid1` on `creature_template`; on AzerothCore it lives in
`creature_template_model`. Both inserts are in the SQL file — run the one for your core. Apply, then
`.reload creature_template`.

**2. Author the localized line** as a `creature_text` row (group `0`, [lesson 08](#08-smartai) /
[lesson 35](#localization)) so the yell ships in the DB and can be translated, instead of a hard-coded string:

```sql
INSERT INTO creature_text
  (CreatureID, GroupID, ID, Text, Type, Language, Probability, Emote, Duration, Sound, BroadcastTextId, comment)
VALUES
  (900400, 0, 0, 'So... you came alone. How predictable.', 1, 0, 100, 0, 0, 0, 0, 'Betrayal greeting yell');
-- creature_text.Type: 0=SAY 1=YELL 2=TEXT_EMOTE 3=BOSS_EMOTE 4=WHISPER 5=BOSS_WHISPER  (NOT chat-msg ids)
```

Apply, then `.reload creature_text`.

**3. Make the turn-in quest** `800050` with the Innkeeper (entry `6741`) as its **ender** ([lesson 06](#06-story)).
Apply, then `.reload quest_template`.

**4. Drop the script** ([walkthrough Lua](files/14-cutscenes-walkthrough.lua)) into your `lua_scripts/` folder.
It hooks `PLAYER_EVENT_ON_QUEST_COMPLETE` (event id **32** = turn-in; `31` is accept), guards with
`GetData("scene_betrayal")` so it can't double-fire, takes all three control locks, summons the villain into
private phase `2`, runs the timeline, then releases — with a 15 s safety net. Apply with `.reload eluna`.

**5. Run it.** Pick up and complete quest `800050`, then click **Complete Quest** on the Innkeeper.

**Expected in-game result, beat by beat:**

| t (s) | What you see |
|---|---|
| 0.0 | Black letterbox bars slide in; you can no longer move or turn the camera with the keyboard |
| 0.5 | The hooded villain (only you can see him — he's in your private phase) starts walking toward you |
| 2.5 | He yells in red: *"So... you came alone. How predictable."* and plays the roar animation |
| 4.5 | A music sting plays — **only you** hear it (it's `PlayDirectSound`, not zone-wide) |
| 6.0 | He yells *"This ends now!"* and casts a visible spell on you |
| 9.0 | Bars vanish, control returns, the villain despawns, chat prints `A shadow falls over Goldshire...` |
| 15.0 | (Invisible) the safety net fires; harmless because everything is already released |

If the bars never go away, jump straight to the troubleshooting table below — that is the signature failure
of this whole topic.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| **Player stuck with letterbox bars, can't move, even after the scene** | A timeline beat threw a Lua error **before** the release event ran, so `SetCinematicMode(false)`/`SetRooted(false)` never fired | Add the **safety-net** `RegisterEvent` release (every example here has one). To free a currently-stuck player live: `.reload eluna` won't help — have them relog, or run a GM command that calls the release on them |
| **Nothing happens at all on quest turn-in** | Wrong event id — you used `31` (ON_QUEST_ACCEPT) when you wanted `32` (ON_QUEST_COMPLETE), or the hook id differs on your build | Verify the id against your core's `LuaEngine` Player-hook enum; test by adding `print()` at the top of the handler and watching the worldserver console |
| **Script edits don't take effect** | You changed the `.lua` but didn't reload, or there's a syntax error so the file failed to load | Run `.reload eluna`; **read the worldserver console** — Eluna prints the file + line of any load error. A broken file is silently skipped |
| **DB changes (creature, text, quest) don't take effect** | `.reload eluna` does **not** reload DB tables; you only reloaded scripts | Reload the right table: `.reload creature_template`, `.reload creature_text`, `.reload quest_template` — or restart worldserver |
| **`SendCinematicStart(9001)` plays nothing for some/all players** | The `CinematicSequences.dbc` row (id 9001) and/or the camera `.m2` isn't in **that client's** MPQ; client-side cutscenes fail **silently** | Ship the DBCs **and** the camera `.m2` in `patch-MOD.MPQ` to every client; clear `Cache\WDB` after DBC changes; confirm the id is unused in the base DBC |
| **DBC camera flies through empty sky / underground** | `OriginX/Y/Z` in `CinematicCamera.dbc` don't match the in-world target; the baked path is **relative to the origin** | Stand on the action spot, `.gps` to read coords, paste them into the `Origin*` columns; adjust `OriginFacing` (radians) to aim the flight |
| **`SendCreatureText` errors or yells nothing** | No `creature_text` row for that `(CreatureID, GroupID)`, or you passed a `GroupID` that doesn't exist | Insert the row, `.reload creature_text`; confirm `Type` is `0..5` (not a chat-msg id), and `CreatureID` matches the **summoned entry** |
| **Villain is visible to everyone / scene seen by the whole hub** | You phased the player but **not** the summoned actor (or vice-versa) | Call `SetPhaseMask(scenePhase, true)` on **both** the player and the summoned creature; restore the player's original phase on release |
| **Player ends scene in an empty world (no NPCs, no players)** | The release path didn't restore `originalPhase` (left in phase `2`) | Restore `SetPhaseMask(originalPhase, true)` on **both** the normal release and the safety net |
| **Villain casts but no visible effect** | `triggered=false` and the actor lacks mana/range, or the spell id has no visual | Use `CastSpell(target, spellId, true)` (triggered = instant & free); pick a spell with an obvious visual ([lesson 09](#09-spells)) |
| **Actor stays standing in the world after the scene** | Summoned with manual despawn (`0`) and your `DespawnOrUnsummon` never ran | Always summon with a timed type (e.g. `8`, `30000`) so the engine cleans up even if your code path fails |

---

## Common mistakes & gotchas

- **Reload vs restart.** `.reload eluna` reloads **Lua scripts only**. DB rows (creature_template,
  creature_text, quest_template, smart_scripts) need their own `.reload <table>` or a worldserver restart.
  Mixing these up is the #1 "but I changed it!" trap.
- **The release must run on every path — including errors.** A scene that takes control and then throws
  before releasing leaves the player **frozen until relog**. The safety-net timer is not optional polish; it
  is the difference between a bug and a bricked character.
- **Phase **both** sides.** Phasing the player but not the summoned actor (or the reverse) breaks privacy in
  one direction. And always restore the original phasemask — a player left in phase `2` sees an empty world.
- **`creature_text.Type` is `0..5`, not chat-message ids.** `0=SAY, 1=YELL, 2=TEXT_EMOTE, 3=BOSS_EMOTE,
  4=WHISPER, 5=BOSS_WHISPER`. Putting a `CHAT_MSG_*` number here yells the wrong way or nothing.
- **AC vs TC model placement.** On TrinityCore the creature model is `modelid1..4` on `creature_template`;
  AzerothCore moved it to the `creature_template_model` table. The same INSERT fails on the other core.
- **Event id confusion.** `ON_QUEST_ACCEPT` = `31`, `ON_QUEST_COMPLETE` (turn-in) = `32`. They are one apart
  and easy to swap, producing "scene fires at the wrong time" or "never fires."
- **Client-side cutscenes fail silently.** A `SendCinematicStart` for a sequence id the client doesn't have
  in its MPQ does **nothing** — no error, no log. The DBCs **and** the camera `.m2` must be in *every*
  player's `patch-MOD.MPQ`, and the WDB cache cleared after DBC edits.
- **Root coords are relative.** The flight baked in the camera `.m2` is anchored by `CinematicCamera.Origin*`.
  Forget to set them to your zone and the camera films the sky.
- **Custom-id ranges.** Keep custom `CinematicSequences.dbc` / quest / creature ids in a high, reserved band
  (e.g. sequences `9000+`, quests `800000+`, creatures `900000+`) so a future client patch or core DB import
  never collides with them.
- **Don't root a player in combat.** A unit in combat resists a clean root and can desync. Clear combat
  before the scene, or design the scene to start out of combat.
- **`SendUnitYell` is not localizable; `creature_text` is.** Hard-coded strings are fine for prototyping, but
  shipped content should use `creature_text`/`SendCreatureText` so [lesson 35](#localization) can translate it.

---

## FAQ

**Q: A tester got stuck with the black bars and can't move. How do I fix them *right now* without relog?**
Run a GM-only command (or a `.lua` snippet) that calls `SetRooted(false)`, `SetClientControl(player,1)`, and
`SetCinematicMode(false)` on the target player. If you have no such command, relog clears all three locks
because they're session state, not persisted. Going forward, add the safety-net timer so this never happens.

**Q: Is there a "cinematic finished" event I can hook to start my dialogue after a DBC flight?**
No. 3.3.5 Eluna has no camera-finished callback. You **measure** the flight's run-time once, then start your
director beats with a `RegisterEvent` timer of that duration. That's exactly the A+B combo pattern in
[14-cutscenes-dbc-trigger.lua](files/14-cutscenes-dbc-trigger.lua).

**Q: Do I need to edit any server-side DBC for a camera cutscene?**
No. `CinematicSequences.dbc` and `CinematicCamera.dbc` are **client** files. The server only sends "play
sequence N." But N must exist in **every** client's MPQ or it silently does nothing for that player. (Contrast
with things like spell or item DBCs, which often need a matching server-side copy — cinematics don't.)

**Q: Can I play a real pre-rendered video instead of an in-engine camera flight?**
Yes — that's `Movie.dbc` + `player:SendMovieStart(movieId)`, which plays an actual `.avi` shipped in the
client. Use it for cutscene *videos*; use the `CinematicSequences`→`CinematicCamera` chain for in-engine
camera flights. Both are client-side.

**Q: My scene works solo but is chaos when two players are near each other.**
Run it in a **private phase** per player ([lesson 13](#13-phasing-conditions)): phase the watcher and summon
the actors into that same phasemask, so each player gets their own copy. Use `PlayDirectSound` (per-watcher)
instead of zone-wide `PlayDistanceSound`. Group scenes that *should* be shared are much harder to time and
are best reserved for instanced content.

**Q: Same Lua on AzerothCore and TrinityCore — will it just work?**
The Eluna API is shared, so director scripts are largely portable. The gaps are (1) method naming —
`MoveTo` vs `MovePoint`, and `SetClientControl` may be absent (guard with `if player.SetClientControl then`);
(2) event-id numbers in rare cases; and (3) **DB column names** for the supporting rows (notably model
placement: `creature_template.modelid1` on TC vs `creature_template_model` on AC). Phasing and
`SendCinematicStart` behave identically on both for 3.3.5.

**Q: Which custom id ranges are safe for my sequence/quest/creature ids?**
There's no enforced rule, but pick high reserved bands and stick to them: e.g. camera sequences `9000–9999`,
quests `800000+`, creatures `900000+`, custom spells `800000+` ([lesson 09](#09-spells)). This avoids
collisions with Blizzard data and with core DB re-imports.

---

## Tools

| Tool | Use |
|---|---|
| **Eluna** | writes and hot-reloads Approach A director scenes ([lesson 05](#05-lua)) |
| **Keira3 / HeidiSQL** | edit `creature_template`, `creature_text`, quests the scenes hang off ([04](#04-creature)/[06](#06-story)) |
| **WDBX Editor / DBC Editor** | open and edit `CinematicSequences.dbc` & `CinematicCamera.dbc` |
| **MPQ Editor / Ladik's MPQ Editor** | pack the DBCs + camera `.m2` into `patch-MOD.MPQ` ([18](#18-packaging)) |
| **A model tool (e.g. M2 editors)** | author/retime the camera `.m2` flight path (Approach B option 3) |
| **In-game GM commands** | `.gps` to read root coords; `.reload eluna` to apply scene scripts; a `.playcine` test command |

---

## Things to try
- **A simple greeting scene:** on entering a town, phase the player, summon a herald who walks up, yells a
  welcome line with an emote, and walks off — then release. The smallest complete director scene.
- **A "play once" gate:** wrap any scene in `SetData`/`GetData` so a replaying quest doesn't re-trigger it.
- **A sound-led sting:** trigger a `PlayDirectSound` music sting at the dramatic beat so only the watcher
  hears it — compare it to a zone-wide `PlayDistanceSound`.
- **Group scene:** instead of phasing, run the scene for everyone in range and use shared sounds — note how
  much harder timing becomes with multiple watchers.
- **A real DBC flight:** retarget a stock camera `.m2` to your zone via `Origin*` coords and trigger it with
  `.playcine`; iterate on the coordinates until the camera frames the action.
- **The full combo:** DBC flight → wait its duration → Eluna director action, as one quest payoff.
- **Failure drill:** deliberately remove your release event, watch yourself get stuck, then add a safety-net
  timer — internalise why it's mandatory.

---

## Your cutscene checklist
- [ ] Director scene takes control with **all three** locks (`SetCinematicMode` + `SetRooted` + `SetClientControl`)
- [ ] Every scene has a **release** beat that undoes each lock, restores phase, and despawns actors
- [ ] A **safety-net** timed release exists in case the main release never fires
- [ ] Scene actors are summoned with a **despawn timer** (e.g. spawn type `8`, 30000 ms)
- [ ] Personal scenes use **phasing** and **restore the original phasemask** at the end
- [ ] Dialogue uses `creature_text`/`SendCreatureText` where it should be **localizable**
- [ ] Sounds use valid **SoundEntries.dbc** ids; per-watcher stings via `PlayDirectSound`
- [ ] DBC camera: `CinematicCamera` **root coords** match the in-game target (verified with `.gps`)
- [ ] DBC camera: DBCs **and** the camera `.m2` shipped in the **client** `patch-MOD.MPQ`; sequence id is unused
- [ ] Triggered and **verified** on a private test realm before going live

---

## ✅ You learned
- **Approach A — Eluna "director" cutscenes:** the three control locks (`SetCinematicMode`, `SetRooted`,
  `SetClientControl`), choreographing NPCs with `MoveTo`/waypoints, `SendUnitYell`/`creature_text`,
  `CastSpell`, `Emote`, and `PlayDirectSound`, summoning actors with the right **spawn type**, making scenes
  **private via phasing**, then releasing control — plus a full worked finale script and a safety net.
- **Approach B — true DBC camera cutscenes:** the `CinematicSequences.dbc → CinematicCamera.dbc → camera .m2`
  chain, every column in those DBCs, the **root-coordinate** gotcha, that they're **client-side**, and
  triggering with `player:SendCinematicStart(seqId)` (and `Movie.dbc`/`SendMovieStart` for video).
- **When to use each** and how to **combine** a DBC flight with an Eluna director scene.
- The full method reference, tools, and the mistakes (stuck-rooted players, wrong root coords, missing
  client DBCs) that break cutscenes.

Next: [World Editing — Noggit & WMO](#15-world-editing) — build the places these stories happen.
