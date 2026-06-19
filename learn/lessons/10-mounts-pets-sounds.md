<!-- pass2-complete -->
# Mounts, Pets & Sounds

These are three of the most *loved* things you can hand a player — a rare mount, a goofy companion, a boss
that **roars** when it pulls. The wonderful secret is that they're not new systems at all: a mount and a
companion pet are the **exact same chain** you already built for [items](#03-item), [spells](#09-spells),
and [creatures](#04-creature) — an **item** teaches a **spell**, and the spell's effect summons either a
**creature display** (mount) or a **creature** (pet). Sound is its own small system that lives almost
entirely client-side in `SoundEntries.dbc`, and once you understand that one table you can give voices to
creatures, music to zones, and effects to spells. This lesson is the *complete* field-by-field reference
for all three, with three worked examples you can paste and run.

> **The one idea behind everything here:** *a mount, a pet, and a sound are all just **references**.* An
> item references a spell; a spell references a model or a creature; a creature, zone, or Lua line
> references a `SoundEntries.dbc` id. Master "what points at what" and you've mastered the whole lesson.

![Mount, pet, and sound reuse chains: a mount item teaches a spell (SummonMount + speed aura) that points at a CreatureDisplayInfo model; a pet item teaches a spell (SummonCritter effect) that summons a creature_template critter; a sound file plus a SoundEntries.dbc row gets a SoundEntry id that creature_text, ZoneMusic, Eluna, and spells all reference by id](assets/10-mounts-pets-sounds.svg)

⬇ Downloadable examples (full, commented, ready to apply):
[custom mount](files/10-mounts-pets-sounds-mount.sql) ·
[companion pet](files/10-mounts-pets-sounds-pet.sql) ·
[custom yell sound](files/10-mounts-pets-sounds-sound.sql) ·
[**full worked walkthrough (all three at once)**](files/10-mounts-pets-sounds-walkthrough.sql) ·
[boss theme + restore music (Eluna)](files/10-mounts-pets-sounds-bosstheme.lua)

> 💡 **Tip:** Read [Creating Items](#03-item) and [Creating Spells](#09-spells) first — this lesson assumes
> you know how to clone an `item_template` row and how a Spell.dbc entry is structured. Everything below is
> just those two skills aimed at a new target.

> ⚠️ **Client + server split, every time.** Mounts and pets need a **Spell.dbc** edit in the *client* MPQ;
> sounds need an **.ogg file + SoundEntries.dbc** in the *client* MPQ. The SQL half (`item_template`,
> `creature_text`, etc.) lives in the *server* world DB. If you forget the client half, `/use` does nothing
> and yells play silent. See [Packaging & Distribution](#18-packaging) for building the MPQ.

---

## How a mount actually works

A mount is a four-link chain. Read it left to right:

```
item_template (the reins item)
   --spellid_1, spelltrigger 0 (on use)-->  Spell.dbc (the "summon mount" spell)
        --Effect 78 SummonMount + a speed aura-->  CreatureDisplayInfo (the model you ride)
```

1. **The model** — every rideable creature has a row in `CreatureDisplayInfo.dbc` with a **DisplayID**.
   Pick an existing one (a horse, a drake, a custom reskin from [Creating Creatures](#04-creature)) and
   write down its DisplayID — the spell will point at it.
2. **The spell** — this is a **Spell.dbc** edit (not SQL). The cleanest method is to **duplicate an existing
   mount spell row** in your DBC editor and change only a few fields (name, icon, the mount effect's
   DisplayID, and the speed aura). Building a mount spell from blank fields is a 230-column nightmare —
   *always clone.*
3. **The item** — an `item_template` row that **teaches the spell on use** (the SQL half, below).
4. **Learn & ride** — `.additem`, `/use` the item to learn the spell, then cast it from the spellbook.

> 💡 **Why clone, never author from scratch:** Spell.dbc has ~230 columns and the mount behavior depends on
> a precise combination of `Effect`, `EffectApplyAuraName`, and `EffectBasePoints`. Duplicating a known-good
> mount spell guarantees the un-obvious fields (attributes, cast time, range, facing) are already correct.

### The mount-spell effects you must set

When you clone the spell row, these are the fields that *make it a mount*. Spell.dbc effect arrays are
0-indexed (`Effect[0]`, `Effect[1]`, `Effect[2]`):

| Field | Set to | What it does / why |
|---|---|---|
| `Effect[0]` | **78** = `SPELL_EFFECT_SUMMON_MOUNT` | the core "you are now mounted" effect; applies the model + the Mounted state |
| `EffectMiscValue[0]` | the **mount/display reference** | which model you ride — a `CreatureDisplayInfo` id (or a Mount creature id, depending on how the cloned spell wired it). Copy the structure from the spell you cloned |
| `Effect[1]` | **6** = `SPELL_EFFECT_APPLY_AURA` | the slot that carries the *speed* — without it you'd be mounted but move at walking pace |
| `EffectApplyAuraName[1]` | a **mounted-speed aura** (see next table) | this is what makes the mount faster than running |
| `EffectBasePoints[1]` | the **speed %** (e.g. `99` for "100%") | DBC base points store *value − 1*, so a 100% boost is `99`. Clone an existing mount and you inherit the right number |
| `SpellName` | e.g. `Cheeky Charger` | the spellbook name |
| `SpellIconID` | an icon id | the spellbook/action-bar icon |
| `Attributes` / `AttributesEx*` | **leave as cloned** | mount spells carry "only outdoors / cancel on stand / not while shapeshifted" flags — don't hand-edit these |

> ⚠️ **The DisplayID vs Mount-creature gotcha.** Some 3.3.5 mount spells point `EffectMiscValue[0]` straight
> at a `CreatureDisplayInfo` id; others (and Cataclysm+ logic) point at a *mount creature* whose model is
> read indirectly. On 3.3.5 the direct-DisplayID route is normal. **Whatever the spell you cloned does,
> match it** — don't mix the two styles.

### The mounted-speed auras (copy these exact %s)

The *speed* of a mount is just an aura on `Effect[1]`. These are the canonical 3.3.5 values — clone a mount
that already has the speed you want and you inherit them automatically:

| Speed | Aura name | `EffectApplyAuraName` | BasePoints (% − 1) | Typical use |
|---|---|---|---|---|
| **+60% ground** | `SPELL_AURA_MOD_INCREASE_MOUNTED_SPEED` | 32 | 59 | slow ("apprentice") ground mount |
| **+100% ground** | `SPELL_AURA_MOD_INCREASE_MOUNTED_SPEED` | 32 | 99 | standard epic ground mount |
| **+150% fly** | `SPELL_AURA_MOD_INCREASE_MOUNTED_FLIGHT_SPEED` | 207 (`MOD_FLIGHT_SPEED_MOUNTED`) | 149 | slow flying mount |
| **+280% fly** | `SPELL_AURA_MOD_INCREASE_MOUNTED_FLIGHT_SPEED` | 207 | 279 | standard epic flying mount |
| **+310% fly** | `SPELL_AURA_MOD_INCREASE_MOUNTED_FLIGHT_SPEED` | 207 | 309 | "very fast" flying (310% drakes) |

> 💡 **Mixed ground+fly mounts** (the kind that auto-pick speed based on whether you can fly) carry *both* a
> ground-speed and a flight-speed aura across `Effect[1]` and `Effect[2]`. Clone a "flying mount usable on
> the ground" spell and you get the dual-aura setup for free — far easier than wiring two auras by hand.

> ⚠️ **Flying only works where flying is allowed.** A 280% fly mount in a no-fly zone (all of Eastern
> Kingdoms / Kalimdor on a vanilla-rules realm, or any zone without the "can fly here" flag) will fall back
> to ground speed or refuse to lift off. That's map data, not your spell — see [World Editing](#15-world-editing).

### The mount item (the SQL half)

Now the easy part. An `item_template` row teaches the spell **on use**:

```sql
DELETE FROM item_template WHERE entry = 90050;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType,
   spellid_1, spelltrigger_1, spellcharges_1, spellcooldown_1,
   bonding, description)
VALUES
  (90050, 15, 5, 'Reins of the Cheeky Charger', 18238, 4, 0,
   800600, 0, 0, -1,
   1, 'Teaches you how to summon the Cheeky Charger.');
```

The "teach on use" fields are the heart of both mounts and pets — here is **every one that matters**:

| `item_template` field | Value here | What it does / why |
|---|---|---|
| `class` | **15** = Miscellaneous | the category mounts/pets live in |
| `subclass` | **5** = Mount (pets use **2** = Companion) | makes it sort correctly in the inventory/AH filters |
| `spellid_1` | **800600** (your spell id) | *the* link — the spell this item casts/teaches |
| `spelltrigger_1` | **0** = On Use | "right-click to learn." (`6` = "Learn Spell" also works on most cores; `0` is the classic mount-item trigger) |
| `spellcharges_1` | **0** | `0` = unlimited; a positive number consumes the item after N uses; negative also consumes — keep `0` to *teach permanently* |
| `spellcooldown_1` | **-1** (or `0`) | per-item cooldown in ms; `-1`/`0` = none (the spell's own cast/GCD governs it). Set e.g. `3000` only if you want a use cooldown |
| `bonding` | **1** = Binds on Pickup | so the rare mount can't be re-sold after learning |
| `Quality` | **4** = Epic | the name color; cosmetic |
| `displayid` | item-icon model id | the icon shown in bags (not the mount model — that's the spell's job) |
| `description` | flavor text | the yellow "Use:" line players read |
| `InventoryType` | **0** = not equipped | mounts/pets aren't equipment; leave 0 so they sit as bag items |
| `Material` | **0** | the "tink" sound class when handled; cosmetic, 0 is fine for misc items |
| `BuyPrice` / `SellPrice` | **0** / **0** | money; set `SellPrice 0` so a rare mount can't be vendored for cash |
| `stackable` | **1** | mounts/pets must not stack; never raise this for a learn-item |
| `maxcount` | **1** (optional) | "unique" — caps how many a player can own; 1 stops duplicate reins in bags |
| `AllowableClass` / `AllowableRace` | **-1** | -1 = all; restrict only if a mount is faction/class-locked |
| `RequiredLevel` | **0** (or e.g. 20) | gate the *item*; the spell may also have its own level/skill req |
| `Flags` | **0** (bitmask) | item flags; leave 0 unless you need e.g. "not refundable." It's a bitmask, not a value |
| `ItemLevel` | **1** | cosmetic for misc items; no gameplay effect on a mount/pet |
| `spellid_2..5` / `spelltrigger_2..5` | unused here | extra on-use spells; a single learn-spell only needs slot 1 |

> 💡 **"Teach permanently" vs "consumable summon."** With `spelltrigger 0` + `spellcharges 0`, using the item
> *learns the spell forever* and the item stays. If you instead want a single-use "summon and the item is
> gone" trinket, set `spellcharges_1` to `-1` (consumes on use). Mounts/pets almost always want the
> learn-forever behavior.

> 📸 *Screenshot slot: the finished mount item tooltip in-game showing the "Use: Teaches you…" line -> save as assets/shots/10-mounts-pets-sounds-mount-tooltip.png*

### AzerothCore vs TrinityCore: where the spell lives

- **TrinityCore:** there is no `spell_dbc` world table by default. The spell is defined **only** in
  `Spell.dbc` — edit it, place the patched DBC in both the **client MPQ** *and* the server's `data/dbc/`,
  and restart. The server reads spell data from its `data/dbc/` at startup.
- **AzerothCore:** ships a **`spell_dbc` world-DB table** that is loaded at startup and *overrides/augments*
  the DBC. You can define spell 800600 there with SQL — but the **client still needs a matching
  `Spell.dbc` row** with the same id, or the player sees no icon/tooltip and the cast won't fire
  client-side. So on AzerothCore you usually do *both*: `spell_dbc` (server) + `Spell.dbc` (client).

> ⚠️ **The id must match on both sides.** If your client `Spell.dbc` row is id 800600, the item's `spellid_1`
> and any `spell_dbc` row must also be 800600. A mismatch is the #1 cause of "I /use it and nothing
> happens."

#### Exact AC vs TC differences for this lesson

| Concern | AzerothCore | TrinityCore |
|---|---|---|
| Server spell storage | `spell_dbc` **world-DB table** (SQL-editable) | none — `Spell.dbc` only |
| Apply a spell change | edit `spell_dbc`, then `.reload spell_dbc` (restart for safety) | edit `Spell.dbc`, copy to `data/dbc/`, **restart worldserver** |
| Client still needs `Spell.dbc`? | **yes**, same id | yes |
| `creature_text` key columns | `CreatureID`, `GroupID`, `ID`, `Text`, `Type`, `Sound` | same on modern TC (older dumps used `entry`/`groupid`/`text`) |
| SmartAI sound-with-no-text | action **75** `SMART_ACTION_PLAY_SOUND`, `action_param1 = SoundEntry` | identical |
| Eluna availability | bundled in most AC builds via the Eluna module | Eluna is a separate fork/build on TC |
| All-Mount / vendor convenience | mature **mod-** modules ([Modules](#16-modules)) | C++ scripts or DB-only vendors; fewer drop-in modules |
| `item_template` mount/pet columns | identical (`class`, `subclass`, `spellid_1`, `spelltrigger_1`…) | identical |

> 💡 **One-line rule:** the **item, creature, creature_text, and SmartAI SQL is the same on both cores.** Only
> the **spell's server-side storage** differs (AC `spell_dbc` table vs TC DBC-only). If something behaves
> differently between cores in this lesson, it's almost always the spell-storage step.

---

## How a companion pet works

A companion (vanity / non-combat) pet is the **same chain as a mount**, with two differences:

1. the spell effect is **42** (Summon Critter) instead of **78** (Summon Mount), and
2. the summoned thing is a **creature** (`creature_template` row), not a display id.

```
item_template  --spellid_1 (on use)-->  Spell.dbc (Effect 42 = SummonCritter)
     --EffectMiscValue = creature entry-->  creature_template (the little buddy)
```

### Step 1 — the critter creature

Make a tiny, harmless creature ([Creating Creatures](#04-creature)). The fields that make it a *companion*:

| `creature_template` field | Value | What it does / why |
|---|---|---|
| `type` | **8** = Critter | marks it non-combat; players/mobs ignore it, it never fights |
| `npcflag` | **0** | not a vendor/quest-giver/gossip — just follows you |
| `family` | **0** | no hunter-pet family (true vanity pet, not tameable) |
| `faction` | **35** = Friendly | the standard "friendly to everyone" companion faction |
| `scale` | small (e.g. **0.5**) | companions are usually shrunk versions of a model |
| `unit_class` | **1** | a sane default; companions don't really fight |
| `ModelId1` | a display id | the model the buddy wears |
| `MovementType` | **0** (idle) | the summon logic makes it follow; no patrol needed |
| `minlevel` / `maxlevel` | **1** / **1** | keep it level 1 — a companion has no combat stats to scale |
| `RegenHealth` | **1** | harmless default; the critter never takes damage anyway |
| `flags_extra` | **0** (bitmask) | leave 0; the `type 8` Critter handling already makes it non-combat |
| `family` | **0** | non-zero = a hunter-pet family (tameable); 0 keeps it a pure vanity pet |
| `InhabitType` | **3** (ground+water) or **1** | where it can move; a flying companion uses 4 (air). 3 is the safe default |
| `HoverHeight` | **1** | model-dependent float height; leave at the model's default |
| `ScriptName` / `AIName` | **empty** | a companion needs no AI; the summon engine handles follow |

### Step 2 — the summon spell (Spell.dbc)

Clone an existing vanity-pet spell ("Summon &lt;pet&gt;") and change:

| Field | Set to | Why |
|---|---|---|
| `Effect[0]` | **42** = `SPELL_EFFECT_SUMMON_PET` (critter on 3.3.5) | the summon-companion effect |
| `EffectMiscValue[0]` | your **creature entry** (e.g. 900310) | which creature pops out |
| `SpellName` / `SpellIconID` | name + icon | spellbook display |

### Step 3 — the item (teach on use)

Identical to the mount item, with `subclass 2` (Companion Pets):

```sql
DELETE FROM item_template WHERE entry = 90060;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType,
   spellid_1, spelltrigger_1, spellcharges_1, spellcooldown_1, bonding, description)
VALUES
  (90060, 15, 2, 'Cheeky Cub', 6649, 1, 0, 800610, 0, 0, -1, 1,
   'Teaches you how to summon the Cheeky Cub.');
```

`.additem 90060` → `/use` to learn → cast from the spellbook → a Cheeky Cub follows you.

> 💡 **Combat pets, hunter pets, guardians** are different effects (`SPELL_EFFECT_SUMMON` with various
> summon *properties*, or the hunter pet system). This lesson covers **non-combat companions**; for a pet
> that fights, see [Creating Spells](#09-spells) (summon-guardian) and [SmartAI](#08-smartai).

> 📸 *Screenshot slot: the Cheeky Cub companion following the player character -> save as assets/shots/10-mounts-pets-sounds-pet.png*

---

## Sounds & music: the SoundEntries.dbc system

Every sound the client plays — a creature's yell, a spell's whoosh, a zone's music — is a row in
**`SoundEntries.dbc`**. A row bundles **up to ten audio files** (the client picks one at random for variety)
plus playback settings like volume and falloff distance. Other data then references the row **by its id**.

> **The mental model:** `SoundEntries.dbc` is a *named bundle of sound files + settings*. You never reference
> an .ogg directly — you reference a **SoundEntry id**, and the row knows which file(s) to play and how loud.

### Step 1 — add the audio file(s)

Drop `.ogg`/`.wav` (sound effects) or `.mp3` (music) into the client patch under `Sound\`:

```
20-source/client/Sound/Custom/cheeky_roar.ogg
```

> ⚠️ **Format & path rules.** 3.3.5 reliably plays **Ogg Vorbis** (`.ogg`) for effects and **MP3** for music.
> Paths inside the MPQ are **case- and slash-sensitive in practice** — `Sound\Custom\cheeky_roar.ogg` must
> match `DirectoryBase` + `File[0]` *exactly*. A wrong slash or capital letter = silent.

### Step 2 — add a SoundEntries.dbc row

Add one row in your DBC editor and note the new **SoundEntry id** (pick a high, unused number like 40050).
Here is the **full column list**:

| `SoundEntries.dbc` field | What it does / example |
|---|---|
| `ID` | the SoundEntry id everything else references (e.g. **40050**) |
| `Name` | internal label, e.g. `CheekyRoar` — for your own sanity; not shown to players |
| `SoundType` | category id — tells the client which volume slider/mixing rules apply (see table below); e.g. **11** for NPC sounds |
| `File[0]` … `File[9]` | up to **10** filenames (no path), e.g. `File[0] = cheeky_roar.ogg`. Multiple files → the client plays a **random** one each time (variety) |
| `Freq[0]` … `Freq[9]` | per-file pitch/frequency weighting; leave at the cloned defaults (usually `1`) |
| `DirectoryBase` | the folder the files live in, e.g. `Sound\Custom` — **prepended** to each `File[n]` |
| `Volumefloat` (Volume) | playback volume `0.0`–`1.0`; `1.0` = full |
| `Flags` | playback flags (looping/streaming/etc.); `0` for a normal one-shot |
| `MinDistance` | distance (yards) at which the sound is at full volume; e.g. `8` |
| `DistanceCutoff` | distance beyond which it's silent; e.g. `100` (positional falloff) |
| `EAXDef` | environmental-audio/reverb preset id; `0` is fine |
| `SoundEntriesAdvancedID` | optional link to `SoundEntriesAdvanced.dbc` for advanced randomization; `0` if unused |
| `Flags` (bit values) | `0` one-shot · `0x1` = looping · `0x10` = 2D/non-positional (UI/music) · combine bits for a looping streamed track. For a boss roar leave `0`; for a music/ambient loop set the loop bit |
| `Pitch` / `Freq` defaults | leave at `1.0` unless you want randomized pitch per file (subtle variety on multi-file rows) |

> 💡 **Why every field matters in one sentence:** `SoundType` picks the volume slider, `DirectoryBase`+`File[n]`
> resolve the actual file(s), `Volume`+`MinDistance`+`DistanceCutoff` shape how loud/how far, and `Flags`
> decides one-shot vs loop. Get `DirectoryBase`+`File[0]`+`SoundType` right and a basic sound works; the rest
> is polish.

### SoundType values (the category in column `SoundType`)

`SoundType` tells the client *what kind* of sound it is, which affects volume sliders and mixing:

| SoundType | Meaning / example |
|---|---|
| **0** | Unused / none |
| **1** | Spell — cast/impact sounds |
| **2** | UI — button clicks, alerts |
| **3** | Footstep — terrain-aware step sounds |
| **4** | Weapon impact — hit sounds |
| **5** | Weapon miss |
| **6** | Greeting — NPC greet on click |
| **7** | Cast — spell cast vocalizations |
| **8** | Hit — melee/contact |
| **9** | Standing — idle ambient |
| **10** | Death |
| **11** | NPC — generic creature voice/yell (use this for a boss roar) |
| **12** | Loop — looping ambience |
| **13** | Character (player) sounds |
| **14** | Zone music |
| **15** | Error — UI error/warning sounds |
| **16** | Emote — voiced `/emote` lines |
| **17** | NPC loop — looping creature ambience (e.g. a forge, a fountain NPC) |
| **18** | Zone ambience — non-music environmental bed (wind, birds) |

> 💡 **Pick the SoundType that matches use** so it obeys the right in-game volume slider — a boss roar under
> SoundType 11 (NPC) respects the "Sound Effects" slider; a zone track under 14 respects "Music."

### Step 3 — reference the SoundEntry id

Now anything can play your sound by its id. Here is **who can reference a SoundEntry and how**:

| Where | How to reference SoundEntry 40050 | Notes |
|---|---|---|
| **Creature yell/say** | `creature_text.Sound = 40050` | plays alongside a chat line (SmartAI/Eluna TALK). The classic "boss roars on pull." |
| **SmartAI sound action** | SmartAI `action_type` **75** (`PLAY_SOUND`), `action_param1 = 40050` | play a sound with *no* chat text |
| **Spell** | `Spell.dbc` → its `SpellVisual` → sound fields (or the spell's own sound id) | spell SFX (advanced; usually inherited by cloning) |
| **Zone background music** | `ZoneMusic.dbc` row → `Sounds[0]`/`Sounds[1]` = 40050 | the looping music while in a zone (day/night pair) |
| **Zone first-entry sting** | `ZoneIntroMusicTable.dbc` → `SoundID = 40050` | the one-shot fanfare when you *enter* a zone |
| **Ambient / light** | `Light.dbc` / `ZoneIntroMusicTable` chains | environmental ambience tied to lighting |
| **Emote** | the emote's sound field via `EmotesText`/`EmotesTextSound` | voiced `/emotes` |
| **Eluna (server-side, per player)** | `player:PlayDirectSound(40050)` / `player:PlayMusic(40050)` | fire a sound to one player from script |
| **Eluna (broadcast)** | `WorldObject:PlayDirectSound(40050, player)` or area-wide | sound to players near an object |

### creature_text — a boss that roars on pull

`creature_text` is the table of a creature's lines; the `Sound` column attaches a SoundEntry to a line:

| `creature_text` field | What it does |
|---|---|
| `CreatureID` | which creature this line belongs to |
| `GroupID` | a "bucket" of interchangeable lines (SmartAI TALK picks a group) |
| `ID` | line index within the group |
| `Text` | the chat text shown |
| `Type` | **0** Say · **1** Yell · **2** TextEmote · **3** Boss Emote · **4** Whisper |
| `Language` | 0 = Universal (everyone reads it) |
| `Probability` | chance this line is chosen within its group |
| `Sound` | **the SoundEntry id to play with the line** (e.g. 40050) |
| `comment` | your note |

```sql
INSERT INTO creature_text
  (CreatureID, GroupID, ID, Text, Type, Language, Probability, Sound, comment)
VALUES
  (900220, 0, 0, 'You dare challenge the Cheeky one?!', 1, 0, 100, 40050,
   'Cheeky boss - aggro yell + custom roar');
```

Fire it from SmartAI on aggro (event 4 = AGGRO, action 1 = TALK, param1 = GroupID 0). See
[SmartAI](#08-smartai) for the event/action grammar; the full file is linked at the top.

### Eluna: play sounds from script

For dynamic, code-driven audio use [Eluna](#05-lua):

| Eluna call | What it does |
|---|---|
| `player:PlayDirectSound(soundId)` | play a SoundEntry to **one** player (no positional falloff) |
| `player:PlayMusic(soundId)` | start music (a SoundType-14 entry) for that player |
| `WorldObject:PlayDirectSound(soundId[, player])` | play from an object's position; positional for nearby players |
| `WorldObject:PlayDistanceSound(soundId[, player])` | distance-attenuated version |

```lua
-- Play the custom roar to everyone when a boss is engaged.
local CHEEKY_ROAR = 40050
local function OnAggro(event, creature, target)
    creature:PlayDirectSound(CHEEKY_ROAR)        -- positional, heard nearby
end
RegisterCreatureEvent(900220, 1, OnAggro)        -- event 1 = ON_ENTER_COMBAT
```

> 💡 **`PlayDirectSound` vs `PlayMusic`:** `PlayDirectSound` fires a one-shot effect and stops on its own;
> `PlayMusic` *replaces the music channel* and keeps playing until changed — great for a custom boss theme,
> but remember to restore normal music when the fight ends. The ready-to-use pattern (play on combat,
> `PlayMusic(0)` on **both** death and evade) is in the
> [boss-theme Eluna file](files/10-mounts-pets-sounds-bosstheme.lua). See [Lua / Eluna](#05-lua) for the
> event grammar and [SmartAI](#08-smartai) for the no-script alternative.

> 📸 *Screenshot slot: the boss yell chat line appearing in the combat log as the roar plays -> save as assets/shots/10-mounts-pets-sounds-yell.png*

> ⚠️ **Sounds are client-side.** `creature_text.Sound`, SmartAI PLAY_SOUND, and Eluna all just tell the
> client *"play SoundEntry N."* If the player's MPQ doesn't contain that SoundEntries.dbc row + file, they
> hear **nothing** (no error). Custom audio only reaches players who installed your patch — see
> [Packaging & Distribution](#18-packaging).

---

## Picking safe custom ids (so nothing collides)

Every id you invent — item, spell, creature, SoundEntry — must not clash with Blizzard's data **or** with
another modder's. Use these high, conventional ranges and you'll be safe on both AzerothCore and TrinityCore:

| Thing | Blizzard's ceiling (≈ 3.3.5) | Safe custom range to use | Why |
|---|---|---|---|
| `item_template.entry` | ~56000 | **60000–300000** | far above any live item; the examples use 90050/90060 |
| `Spell.dbc` ID | ~80000 | **300000–999999** (or 700000–899999) | spell ids are huge; the examples use 800600/800610 |
| `creature_template.entry` | ~50000 | **200000–900000** | the examples use 900220/900310 |
| `SoundEntries.dbc` ID | ~24000 | **30000–60000** | the example roar is 40050 |
| `CreatureDisplayInfo` ID (new reskins) | ~30000 | **40000+** | only if you *add* a display; reusing an existing one needs no new id |

> ⚠️ **DBC ids are a finite signed/unsigned space — but ids are not "free."** Two patches that both claim
> SoundEntry 40050 will overwrite each other when their MPQs load in sequence (last MPQ wins). If you share
> your patch, publish your id ranges so others avoid them, and check [Packaging & Distribution](#18-packaging)
> for MPQ load order. Within a single realm, just keep a notes file of every custom id you've used.

> 💡 **Reuse beats invent.** You only need a *new* `CreatureDisplayInfo` id when you build a brand-new reskin
> ([Creating Creatures](#04-creature)). For a normal mount you point at an **existing** display id — no new
> DBC row, no collision risk.

---

## Worked example: ship a mount, a pet, AND a boss roar together

Everything above, carried end-to-end as one coherent build — "The Cheeky Set." Every command in order, with
the in-game result you should see at each gate. The full SQL is the
[worked walkthrough file](files/10-mounts-pets-sounds-walkthrough.sql); the steps below are the narrative.

**Goal:** a 100%-ground / 280%-fly mount (item 90050, spell 800600), a vanity cub (item 90060, spell 800610,
critter 900310), and a boss (900220) that yells *and* plays a custom roar (SoundEntry 40050) on pull.

**Step 1 — SQL: the creatures that spells will reference (run first).**
The pet's summon spell points at creature **900310**, so that creature must exist before you cast.

```sql
-- the companion the pet spell summons (type 8 = critter, faction 35 = friendly)
INSERT INTO creature_template
  (entry, name, minlevel, maxlevel, faction, npcflag, type, family,
   unit_class, scale, ModelId1, MovementType, RegenHealth)
VALUES
  (900310, 'Cheeky Cub', 1, 1, 35, 0, 8, 0, 1, 0.5, 811, 0, 1);

-- the boss that will roar (AIName SmartAI so smart_scripts can fire the line)
INSERT INTO creature_template
  (entry, name, subname, minlevel, maxlevel, faction, npcflag, type,
   unit_class, ModelId1, RegenHealth, AIName)
VALUES
  (900220, 'The Cheeky One', 'Roaring Menace', 80, 80, 14, 0, 0,
   1, 17688, 1, 'SmartAI');
```

**Step 2 — DBC (in your editor, not SQL). Three edits, then repack the client MPQ:**

1. **`Spell.dbc` 800600 (mount):** duplicate a 100%-ground/280%-fly mount spell → `ID 800600`,
   `SpellName 'Cheeky Charger'`, `Effect[0] = 78`, `EffectMiscValue[0] =` your display id, keep its
   `Effect[1]`/`Effect[2]` speed auras (32 ground BasePoints 99, 207 flight BasePoints 279).
2. **`Spell.dbc` 800610 (pet):** duplicate a "Summon &lt;companion&gt;" spell → `ID 800610`,
   `Effect[0] = 42`, `EffectMiscValue[0] = 900310`.
3. **`SoundEntries.dbc` 40050 (roar):** place `Sound\Custom\cheeky_roar.ogg` in the patch, add a row
   `ID 40050, SoundType 11, File[0] = cheeky_roar.ogg, DirectoryBase = Sound\Custom, Volume 1.0`.

On **TrinityCore** also copy the patched `Spell.dbc` + `SoundEntries.dbc` into the server's `data/dbc/` and
**restart worldserver**. On **AzerothCore** you may instead define 800600/800610 in the `spell_dbc` table
(SQL) — but the **client still needs the two `Spell.dbc` rows** for icon/tooltip/cast.

**Step 3 — SQL: the items (run after the DBC ids exist).**

```sql
INSERT INTO item_template (entry, class, subclass, name, displayid, Quality, InventoryType,
  spellid_1, spelltrigger_1, spellcharges_1, spellcooldown_1, bonding, description)
VALUES
  (90050, 15, 5, 'Reins of the Cheeky Charger', 18238, 4, 0, 800600, 0, 0, -1, 1,
   'Teaches you how to summon the Cheeky Charger.'),
  (90060, 15, 2, 'Cheeky Cub', 6649, 1, 0, 800610, 0, 0, -1, 1,
   'Teaches you how to summon the Cheeky Cub.');
```

**Step 4 — SQL: the boss line + SmartAI to fire it on aggro.**

```sql
INSERT INTO creature_text (CreatureID, GroupID, ID, Text, Type, Language, Probability, Sound, comment)
VALUES (900220, 0, 0, 'You dare challenge the Cheeky one?!', 1, 0, 100, 40050, 'aggro yell + roar');

INSERT INTO smart_scripts
  (entryorguid, source_type, id, link, event_type, event_phase_mask, event_chance,
   action_type, action_param1, target_type, comment)
VALUES (900220, 0, 0, 0, 4, 0, 100, 1, 0, 1, 'on aggro: TALK group 0 (plays roar 40050)');
```

**Step 5 — apply & verify, in order:**

```
.reload item_template
.reload creature_template
.reload creature_text
.reload smart_scripts
.additem 90050      → /use to learn → cast → you mount up (right model, 100/280 speed)
.additem 90060      → /use to learn → cast → the cub follows, never fights
.npc add 900220     → pull it → it YELLS and you HEAR cheeky_roar.ogg nearby
```

**Expected end state, gate by gate:**

| After | You should see |
|---|---|
| Step 3 + `.additem 90050` | the reins in your bag with a yellow "Use: Teaches you…" tooltip line |
| `/use` the reins | a "Cheeky Charger" entry appears in your Mounts/spellbook |
| cast it | mounted on the chosen model; 100% ground speed, 280% in a fly-enabled zone |
| `/use` the cub item, cast | a half-size friendly cub trots behind you, ignored by all mobs |
| pull creature 900220 | the yell line in chat **and** the roar audio (only if your client has the patch) |

> ⚠️ If the **roar is silent but the yell text shows**, your client doesn't have the patched
> `SoundEntries.dbc` + `.ogg` — that's the single most common outcome on a first run. See the table below.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| `/use` the item does **nothing** (no learn, no error) | client `Spell.dbc` has no row at that id, or the id ≠ the item's `spellid_1` | add/duplicate the `Spell.dbc` row with the **exact** id; confirm `spellid_1` matches; rebuild client MPQ |
| Item learns the spell but **casting does nothing** | server doesn't know the spell (TC: DBC not in `data/dbc/`; AC: no `spell_dbc` row) | TC: copy `Spell.dbc` to `data/dbc/` and **restart**; AC: add the `spell_dbc` row + `.reload spell_dbc` |
| Mounted but moving at **walking pace** | `Effect[1]` speed aura missing or wrong BasePoints | set `EffectApplyAuraName[1] = 32` (ground) and BasePoints `= % − 1` (99 = +100%); always clone a working mount |
| Mount **won't lift off / falls to ground speed** | you're in a no-fly zone, or only a ground aura is present | test in Northrend/Outland; for dual-mode clone a "flying mount usable on ground" spell (auras on `Effect[1]`+`Effect[2]`) |
| Pet spell summons **nothing** or a wrong/blank model | `EffectMiscValue[0]` ≠ the critter entry, or the `creature_template` row doesn't exist yet / has a bad `ModelId1` | create the creature **first**; set `EffectMiscValue[0]` to its entry; verify `ModelId1` is a real display |
| Pet **attacks / is attacked** | creature `type` ≠ 8, or `faction` ≠ 35 | set `type 8` (Critter) and `faction 35` (Friendly); `.reload creature_template` |
| Boss **yells but plays no sound** | client lacks the `SoundEntries.dbc` row or the `.ogg`; or path/case in `DirectoryBase`+`File[0]` is wrong | add the row + file to the client MPQ; match `Sound\Custom\cheeky_roar.ogg` **exactly** (case + backslash) |
| Sound plays but is **the wrong volume / ignored by a slider** | wrong `SoundType` | set `SoundType` to match use (11 NPC, 1 Spell, 14 Music) so it obeys the right volume slider |
| **`.reload` did nothing** for the spell | spell/DBC data is loaded at **startup**, not via `.reload` | a `Spell.dbc`/`data/dbc/` change needs a **server restart**; only world-DB tables hot-reload |
| AC: `spell_dbc` row added but client shows **no icon/tooltip** | the client `Spell.dbc` still has no matching row | `spell_dbc` is **server-side only**; the client always needs its own `Spell.dbc` row at the same id |
| Item exists but **sorts wrong / not a mount in AH filter** | wrong `class`/`subclass` | mounts = `class 15, subclass 5`; companions = `class 15, subclass 2` |

---

## Common mistakes & gotchas

- **Forgetting the client half.** SQL alone never makes a mount, pet, or sound. The spell lives in
  `Spell.dbc` and the audio in `SoundEntries.dbc` + an `.ogg`, both inside the **client MPQ**. If only you
  (the GM with the patch) can see/hear it, everyone else needs the patch too.
- **`.reload` ≠ restart for DBC data.** World-DB tables (`item_template`, `creature_text`, `smart_scripts`)
  hot-reload with `.reload`. Spell/sound DBCs are read at **startup** — you must restart worldserver (TC) or
  `.reload spell_dbc` then often restart (AC). People burn hours "reloading" a DBC change that needs a boot.
- **Id mismatch across the three places a spell can live.** `item_template.spellid_1`, the client
  `Spell.dbc` ID, and (AC) the `spell_dbc` ID must be the **same number**. This is the #1 "I /use it and
  nothing happens."
- **BasePoints is value − 1.** A +100% speed aura stores `99`, not `100`. Hand-typing `100` gives 101%
  (harmless) but hand-typing values for *other* effects this way causes real off-by-one bugs. Clone instead.
- **Effect index confusion.** `Effect[0/1/2]` are 0-indexed; the summon goes on `[0]`, the speed aura on
  `[1]`. Putting the aura on `[0]` overwrites the summon and you mount nothing.
- **Bitmask vs plain value.** `Attributes`/`AttributesEx*` on a spell and `npcflag` on a creature are
  **bitmasks** (add flags together). `type`, `subclass`, `SoundType`, `spelltrigger` are **plain enum
  values**. Don't OR enum columns and don't overwrite a whole bitmask when you only meant to add one flag.
- **Signed columns.** `spellcooldown_1 = -1` means "no cooldown"; `spellcharges_1 = -1` means "consume on
  use" — different columns, same -1, opposite intent. Mounts/pets want `spellcharges_1 = 0` (learn forever).
- **AC vs TC column casing.** Most world-DB columns share names across cores, but capitalisation differs in
  spots (e.g. `creature_text` uses `CreatureID`/`GroupID` on both modern cores, while older TC dumps used
  `entry`/`groupid`). If an INSERT errors on an unknown column, `DESCRIBE creature_text;` and match the casing
  your core actually ships.
- **Path case sensitivity.** Even on Windows, the MPQ virtual filesystem matches `DirectoryBase` + `File[n]`
  literally. `Sound\Custom\Cheeky_Roar.OGG` ≠ `Sound\Custom\cheeky_roar.ogg`. Keep it lowercase and use
  backslashes inside the DBC.
- **`PlayMusic` never stops on its own.** It replaces the music channel and loops. Always restore it
  (`PlayMusic(0)`) on death **and** evade, or wiped players keep the boss theme — see the
  [boss-theme Eluna file](files/10-mounts-pets-sounds-bosstheme.lua).
- **Using SoundType 14 for an effect (or 11 for music).** The category routes the sound to the wrong volume
  slider. A boss roar on type 14 obeys the "Music" slider and goes silent for players who muted music.

---

## FAQ

**Q: Do players need my patch to use the mount, or just to see it?**
They need it to use it at all. Without the client `Spell.dbc` row the spell has no icon, tooltip, or
client-side cast, so `/use` does nothing for them. A mount/pet/sound is only "real" for clients that
installed your MPQ. See [Packaging & Distribution](#18-packaging).

**Q: Can I make a mount without editing DBC — pure SQL?**
Not for a brand-new mount. The mount *behavior* is a spell, and the spell must exist client-side in
`Spell.dbc`. You can reuse an **existing** Blizzard mount spell id in your item's `spellid_1` (no DBC edit
needed) if you're happy giving an existing mount; a *custom* mount always needs the DBC row.

**Q: How do I make a mount that auto-switches between ground and flight speed?**
Clone a "flying mount usable on the ground" spell (e.g. an Albino Drake-style spell). It carries a ground
aura on `Effect[1]` and a flight aura on `Effect[2]`; the client auto-picks based on whether flying is
allowed where you are. Wiring two auras by hand is error-prone — always clone the dual-aura template.

**Q: My pet keeps dying or fighting. Why?**
It isn't a true critter. Set `creature_template.type = 8` (Critter) and `faction = 35` (Friendly), `family
= 0`, then `.reload creature_template` and re-summon. Combat/guardian pets use a *different* effect
(`SPELL_EFFECT_SUMMON` with summon properties) — that's [Creating Spells](#09-spells), not this chain.

**Q: Where do I get a SoundEntry id to test before adding audio?**
Reference an **existing** Blizzard SoundEntry id (e.g. a known creature yell) in `creature_text.Sound` to
prove your SmartAI/creature_text wiring works. Then swap in your custom 40050 once the `.ogg` +
`SoundEntries.dbc` row are in the client MPQ. This isolates "is my SQL right?" from "is my audio packaged?"

**Q: AzerothCore vs TrinityCore — what actually differs for a custom mount?**
The *spell storage*. TC has **no** `spell_dbc` table: the spell is defined only in `Spell.dbc`, which must
sit in both the client MPQ and the server `data/dbc/`, and a server **restart** loads it. AC ships a
`spell_dbc` **world-DB table** you can edit with SQL and apply via `.reload spell_dbc`, but the **client
still needs the matching `Spell.dbc` row**. Item/creature/creature_text SQL is the same on both.

**Q: Can I have more than one sound randomly play for a yell?**
Yes — put up to **ten** files in `File[0]`…`File[9]` of one `SoundEntries.dbc` row. The client picks one at
random each time the id plays, giving variety (e.g. three different roar clips on one boss).

**Q: How big/what format should the audio be?**
Effects: **Ogg Vorbis** (`.ogg`), short, mono or stereo, ~96–128 kbps is plenty. Music: **MP3**, can be
longer/stereo. Convert in Audacity. Oversized files bloat your MPQ and add load time without audible gain.

---

## Tools

| Tool | Use |
|---|---|
| **WoW DBC Editor / WDBX** | open and edit `Spell.dbc`, `SoundEntries.dbc`, `CreatureDisplayInfo.dbc`, `ZoneMusic.dbc` |
| **Keira3** | web DB editor for `item_template`, `creature_template`, `creature_text` (and AzerothCore `spell_dbc`) |
| **MyDBCEditor / Ladik's MPQ Editor** | edit DBCs and repack the client patch MPQ |
| **Audacity** | convert/trim audio to Ogg Vorbis (effects) or MP3 (music) at sane bitrates |
| **All-Mount NPC module** ([modules](#16-modules)) | drop-in vendor that grants *every* mount — instant convenience without hand-building each one |
| **HeidiSQL / MySQL Workbench** | run the example `.sql` files against the world DB |
| **WoW.tools / wowdev.wiki** | look up DBC field layouts and existing spell/sound ids to clone |

> 💡 **The All-Mount module** is the *easy* route: instead of building each mount item by hand, install the
> community **All-Mount NPC** ([Modules & Extending](#16-modules)) and players buy any mount from one vendor.
> Build one by hand first (this lesson) to learn the chain — then use the module for bulk convenience.

---

## Things to try
- **A flying mount that scales speed** — clone a "usable on ground + flight" mount spell so it auto-picks
  100% ground / 280% fly, and confirm both speeds in-game.
- **A multi-sound creature** — give a `SoundEntries.dbc` row three `File[n]` entries so the boss roars a
  *different* clip each pull (random variety).
- **A custom zone theme** — add an MP3 + SoundType-14 SoundEntry, point a `ZoneMusic.dbc` row at it, and
  flag a zone to use it; verify the music changes on entry.
- **A whisper-on-summon pet** — Eluna: when the companion is summoned, `PlayDirectSound` a giggle to its
  owner only.
- **A vendor for your custom mounts/pets** — sell the reins/cub items from an NPC ([Vendors & Loot](#07-vendors-loot)).
- **Reskin the mount model** — make a recolored `CreatureDisplayInfo` ([Creating Creatures](#04-creature))
  and point your mount spell at it for a one-of-a-kind ride.

---

## Your mounts/pets/sounds checklist
- [ ] **Mount:** cloned a mount Spell.dbc row (id matches the item's `spellid_1`); set Effect 78 + the right speed aura
- [ ] Mount item: `class 15`, `subclass 5`, `spelltrigger_1 = 0`, `spellcharges_1 = 0` (learn forever)
- [ ] Client `Spell.dbc` (and AzerothCore `spell_dbc` if used) both carry the spell at the **same id**
- [ ] Verified in-game: `.additem` → `/use` → mounted at the expected speed with the right model
- [ ] **Pet:** critter `creature_template` (`type 8`, `npcflag 0`, `faction 35`); spell Effect 42 → that entry
- [ ] Pet item: `class 15`, `subclass 2`; learn → buddy follows and never fights
- [ ] **Sound:** `.ogg`/`.mp3` placed under `Sound\…` in the client patch; path/case matches the DBC
- [ ] `SoundEntries.dbc` row added (`File[0]`, `DirectoryBase`, `SoundType`, `Volume`); noted the new id
- [ ] Referenced the id where needed (`creature_text.Sound` / SmartAI PLAY_SOUND / ZoneMusic / Eluna)
- [ ] Rebuilt the **client MPQ** and (if server-referenced) copied DBCs to `data/dbc/`; reloaded tables
- [ ] Verified the sound actually plays for a client that installed the patch

---

## ✅ You learned
- A **mount** = `item_template` → **Spell.dbc** (Effect 78 SummonMount + a **speed aura**) → **CreatureDisplayInfo** —
  with the full **60/100 ground, 150/280/310 fly** speed-aura table.
- A **companion pet** = the same chain with **Effect 42 SummonCritter** → a `type 8` **critter creature**.
- The **"teach on use"** item fields (`spellid_1`, `spelltrigger_1 = 0`, `spellcharges_1`, `spellcooldown_1`)
  and the `class 15` / `subclass 5`(mount) vs `2`(pet) sorting.
- The **complete `SoundEntries.dbc`** layout (Name, SoundType, `File[0..9]`, `DirectoryBase`, Volume,
  distances, flags), the **SoundType** category list, and **everything that references a SoundEntry id** —
  `creature_text.Sound`, SmartAI PLAY_SOUND, `ZoneMusic`/`ZoneIntroMusicTable`, spells, and Eluna
  `PlayDirectSound`/`PlayMusic`.
- **AzerothCore vs TrinityCore** spell placement (`spell_dbc` table vs DBC-only), the **client+server split**,
  and how to **verify** each piece — plus the **All-Mount** module shortcut.

Next: [GameObjects & Interactive Props](#11-gameobjects) — doors, chests, and things players click.
