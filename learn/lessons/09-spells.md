<!-- pass2-complete -->
# Custom Spells & Visual Effects

Spells are the deepest DBC rabbit hole in 3.3.5 — and the single most powerful thing you can build. A spell
is not one file; it's a **chain**. One row in `Spell.dbc` decides the *mechanics* (does it damage, heal,
summon, or apply a buff? how much? what school? what cooldown and range?), then points *outward* to a
**visual chain** (`SpellVisual → SpellVisualKit → SpellVisualEffectName → .m2 particle`) for how it looks,
and to **`SpellIcon.dbc`** for the little square tooltip icon. Learn the chain once and you can build a new
spell, reskin an old one, or hand a boss a brand-new ability.

⬇ Downloadable for this lesson: [09-spells-clone.sql](files/09-spells-clone.sql) — a ready-to-run
AzerothCore `spell_dbc` clone that turns Fireball into a custom "Cheeky Fireball".

![The spell chain: one Spell.dbc row is the hub that points out to the SpellVisual to SpellVisualKit to SpellVisualEffectName to .m2 particle visual chain, and to SpellIcon.dbc for the tooltip icon](assets/09-spells.svg)

> **The one idea to hold onto:** `Spell.dbc` is the **hub**. Its numeric `Effect` columns decide *what the
> spell does*; its `SpellVisual` and `SpellIconID` columns are just **pointers** to other DBCs that decide
> *how it looks*. Mechanics and looks are completely separate — you can swap one without touching the other.

Read [DBC files & the double-place rule](#01-engine) and [Textures & .blp](#02-texture) first — spells lean
on both. Items that *grant* spells live in [Items](#03-item); NPCs that *cast* them in [Creatures](#04-creature)
and [SmartAI](#08-smartai).

> ⚠️ **The DBC double-place rule applies HARD here.** `Spell.dbc` is one of the files the client and server
> must agree on. If a player's client has a spell row the server doesn't (or vice-versa), at best the spell
> silently fails; at worst the **client crashes on cast**. Never ship a half-edited `Spell.dbc`. This is
> exactly why the *additive `spell_dbc` SQL method* below exists — it lets you add **server-only** spells with
> zero client risk.

---

## How a spell actually fires (the chain, end to end)

When something casts spell `133`, the engine walks this chain:

1. **`Spell.dbc` row 133** is read. Its `Effect1..3` columns say *what happens* (e.g. `Effect1 = 2`,
   SchoolDamage). `EffectBasePoints1` says *how much*. `School` says *what damage type*. `ManaCost`,
   `RecoveryTime`, `RangeIndex`, `CastingTimeIndex` gate *cost, cooldown, range, cast time*.
2. The row's **`SpellVisual1`** column is an ID into **`SpellVisual.dbc`** — that row lists which **kits** to
   play at each stage (precast, cast, channel, impact, …).
3. Each kit ID points into **`SpellVisualKit.dbc`**, which references **`SpellVisualEffectName.dbc`** rows.
4. Each `SpellVisualEffectName` row names a **`.m2` model** under `Spells\` (the actual particle system),
   whose textures are `.blp` files.
5. Separately, the row's **`SpellIconID`** points into **`SpellIcon.dbc`**, which holds the path to a
   `.blp` icon under `Interface\ICONS\` — the square you see on the action bar and in the tooltip.

So the mechanics are *one* row; everything else is a pointer to a downstream DBC. Reskinning a spell can be as
cheap as changing a single number (repoint `SpellVisual1`), while changing what it *does* means editing the
`Effect`/`Aura` columns.

> 💡 **Where the files live.** On the server: `data/dbc/Spell.dbc` (+ the visual/icon DBCs).
> On the client: inside an MPQ, e.g. `patch-MOD.MPQ\DBFilesClient\Spell.dbc`. Your `build.ps1`
> (see [Packaging](#18-packaging)) places both from `20-source/dbc/`.

---

## Two ways to add a spell — pick the right one

There are exactly two paths, and choosing correctly saves you hours.

| Method | What it is | Use it when | Client crash risk |
|---|---|---|---|
| **Additive `spell_dbc` SQL** (AzerothCore) | Insert a new high-ID row into the world DB's `spell_dbc` table; the core injects it into the in-memory DBC at load | **NPC / boss abilities**, server-side effects, anything *players don't cast from their own spellbook* | **None** — nothing changes on the client |
| **Full client-side `Spell.dbc` edit** | Add the row to the real `Spell.dbc` and ship it in the client MPQ *and* the server `data/dbc/` | **Player-castable spells** that need a working tooltip, animation, and action-bar icon for everyone | High if mismatched — client+server **must** carry the identical row |

The rule of thumb: **if a player will see it in their own spellbook, it must exist client-side.** If only NPCs
cast it (or it's an aura the server applies), the SQL method is safer and faster.

> 💡 AzerothCore vs TrinityCore: the `spell_dbc` table is an **AzerothCore** convenience. **TrinityCore
> 3.3.5 has no `spell_dbc` table** — on TC you edit the client+server `Spell.dbc` directly for *every* custom
> spell, even NPC ones. The rest of the chain (visual/icon DBCs, the column meanings) is identical on both.

---

## Method A — the clean AzerothCore `spell_dbc` clone

AzerothCore reads extra spell rows from the world database's **`spell_dbc`** table at startup and merges them
into the loaded `Spell.dbc` in memory. No file editing, no client shipping, no crash risk for server-driven
effects. The workflow is **clone → repoint to a new high ID → edit the columns you care about**.

```sql
-- Clean re-run
DELETE FROM spell_dbc WHERE ID = 800500;

-- Clone Fireball (133) into a new high ID, then overwrite the fields we want.
-- (Full, robust version with the complete column list is in the downloadable file.)
INSERT INTO spell_dbc
  (ID, Effect1, EffectBasePoints1, School, PowerType, ManaCost,
   RecoveryTime, RangeIndex, CastingTimeIndex,
   SpellVisual1, SpellIconID, SpellName_Lang_enUS, Description_Lang_enUS)
SELECT
  800500, Effect1, EffectBasePoints1, School, PowerType, ManaCost,
   RecoveryTime, RangeIndex, CastingTimeIndex,
   SpellVisual1, SpellIconID, SpellName_Lang_enUS, Description_Lang_enUS
FROM spell_dbc WHERE ID = 133;

UPDATE spell_dbc SET
   Effect1               = 2,       -- SchoolDamage
   EffectBasePoints1     = 4999,    -- stored as (amount - 1) => ~5000 damage
   School                = 4,       -- Fire
   RecoveryTime          = 1500,    -- 1.5s cooldown
   SpellName_Lang_enUS   = 'Cheeky Fireball',
   Description_Lang_enUS = 'Hurls a roaring ball of cheeky fire for ~5000 Fire damage.'
WHERE ID = 800500;
```

**Apply it:** run the SQL against the world DB, then in the worldserver console:

```
.reload spell_dbc
```

No restart needed. Then **cast it to verify**:

```
.cast 800500
```

Hand it to a boss with SmartAI (`action_type = 11` CAST, `action_param1 = 800500` — see [SmartAI](#08-smartai))
or to a creature via `creature_template` / Eluna `CastSpell`.

> ⚠️ A `spell_dbc`-only spell is **invisible to the client's spellbook**. If a *player* tries to cast it from a
> macro, they get an "Unknown spell" tooltip and it won't show a real icon, because their client has no row.
> That's fine for NPC abilities — but for player spells you still need Method B.

> 📸 *Screenshot slot: the `.cast 800500` combat-log result showing ~5000 Fire damage and the 1.5s cooldown
> -> save as assets/shots/09-spells-cast-verify.png*

---

## Method B — the full client-side custom player spell

For a spell players cast from their spellbook (with a real name, tooltip, icon, and animation for everyone),
the row must exist **identically on client and server**.

1. **Clone in WDBX Editor.** Open `Spell.dbc`, duplicate a spell that already behaves like what you want
   (heal → clone a heal; nuke → clone a nuke), and give the copy a **new high `ID`** (e.g. `800500`). Editing
   a clone means all the index columns (`RangeIndex`, `CastingTimeIndex`, `DurationIndex`) already point at
   valid rows — far safer than building from zero.
2. **Edit the mechanics columns** (see the column table below): `Effect[0]`, `EffectBasePoints[0]`,
   `EffectApplyAuraName[0]` (if it's a buff), `School`, `ManaCost`, `RecoveryTime`.
3. **Set the name + tooltip:** `SpellName_Lang_enUS`, `Description_Lang_enUS`.
4. **Icon:** add a `SpellIcon.dbc` row whose path is `Interface\ICONS\Spell_Cheeky.blp`, then set the spell's
   `SpellIconID` to that row's ID. Convert your PNG → `.blp` (see [Textures](#02-texture)).
5. **Visual:** set `SpellVisual1` to an existing kit you like, **or** build a custom chain (next section).
6. **Lay it out and build:**
   ```
   20-source/dbc/Spell.dbc  SpellIcon.dbc  SpellVisual.dbc ...
   20-source/textures/Interface/ICONS/Spell_Cheeky.png
   20-source/client/Spells/CheekyNova.m2        (only if custom particle)
   ```
   `build.ps1` → produces the client `patch-MOD.MPQ` **and** copies the DBCs to the server `data/dbc/`.
   Restart the worldserver and re-launch the client.
7. **Teach it** so a player has it: `.learn 800500` in-game, or via a trainer / item that grants it
   ([Items](#03-item), [Vendors & Trainers](#07-vendors-loot)).

> ⚠️ **High-ID-range rule.** Always use IDs in a reserved high band (e.g. **800000+**) for *every* custom
> spell, icon, and visual you make. Blizzard's IDs and many module/patch spells live below that; picking a high
> band you own means you never collide with the base game or a future content patch. Pick the band once and
> document it.

> 💡 Reference for every field: [Spell.dbc on wowdev.wiki](https://wowdev.wiki/DB/Spell). Keep it open while
> you edit — it lists each column's exact meaning for the 3.3.5 (build 12340) layout.

> 📸 *Screenshot slot: WDBX Editor open on the cloned Spell.dbc row 800500 with the edited columns highlighted
> -> save as assets/shots/09-spells-wdbx-row.png*

---

## Key `Spell.dbc` columns you'll actually touch

`Spell.dbc` has ~230 columns; you only edit a handful. These are the ones that matter, with what each does and
why you'd set it. (Column names follow the common WDBX / wowdev 3.3.5 layout; `[0..2]` means there are three
parallel slots, e.g. `Effect1/Effect2/Effect3`.)

| Column | What it does | Why / example |
|---|---|---|
| `ID` | Unique spell id | Use your high band, e.g. `800500`, to avoid collisions |
| `Effect[0..2]` | The 1–3 things this spell *does* (see Effect table) | `Effect1=2` direct damage; `Effect1=6` apply an aura; `Effect1=10` heal |
| `EffectBasePoints[0..2]` | Magnitude of each effect, **stored as (value − 1)** | Want 5000 damage → store `4999`. Per-effect, lines up with `Effect[n]` |
| `EffectDieSides[0..2]` | Random spread added on top of base points | `1` = no spread (flat); higher = a damage/heal range |
| `EffectApplyAuraName[0..2]` | If `Effect[n]=6` (ApplyAura), *which* aura (see Aura table) | `137` ModHealing for a +healing buff; `8` PeriodicHeal for a HoT |
| `EffectImplicitTargetA[0..2]` | Who/what each effect hits | enemy target, self, area-at-target, etc. (a `SpellImplicitTarget` id) |
| `EffectImplicitTargetB[0..2]` | Second target operand (paired with A) | A=`area-at-target` + B=`enemies in area` builds an AoE. Most single-target spells leave B at `0` |
| `EffectMiscValue[0..2]` | Per-effect extra argument | For `ModStat` it's *which* stat; for `Transform` it's a creature display; for `SummonObject` it's the GO entry |
| `EffectMiscValueB[0..2]` | A second misc argument | Used by summon effects (the summon "type"/properties row) |
| `EffectRadiusIndex[0..2]` | Index into `SpellRadius.dbc` (AoE size) | The radius of an area effect — an **index**, not yards. Needed for any `area` target |
| `EffectAmplitude[0..2]` | Tick interval (ms) for periodic auras | `3000` = a DoT/HoT ticks every 3s |
| `EffectTriggerSpell[0..2]` | Spell id this effect casts | Required when `Effect=64` TriggerSpell or aura `PeriodicTriggerSpell` — the chained spell's id |
| `EffectChainTarget[0..2]` | How many extra targets it jumps to | `4` ≈ Chain Lightning bouncing to 4 more enemies |
| `School` | Damage/resist school **bitmask** | `1`Holy `2`Fire `4`Nature `8`Frost `16`Shadow `32`Arcane; `4`=Fire |
| `PowerType` | Resource spent | `0`Mana `1`Rage `3`Energy `6`Runic Power; `-2` = Health |
| `ManaCost` | Flat resource cost | `500` mana. (Percent-of-base cost is a separate column) |
| `ManaCostPercentage` | Cost as a **% of base mana** | `15` = costs 15% of base mana; used instead of/with flat `ManaCost` |
| `RecoveryTime` | Spell cooldown, **milliseconds** | `1500` = 1.5s. `0` = no cooldown |
| `CategoryRecoveryTime` | Shared/category cooldown (ms) | Used for spells that share a cooldown group |
| `Category` | Index into `SpellCategory.dbc` | Groups spells onto one shared cooldown (e.g. potions). Pairs with `CategoryRecoveryTime` |
| `StartRecoveryCategory` / `StartRecoveryTime` | Global-cooldown group + GCD length (ms) | `133`/`1500` is the standard 1.5s GCD bucket. `0`/`0` = off-GCD instant |
| `RangeIndex` | Index into `SpellRange.dbc` (NOT yards) | `6` ≈ 0–30yd; `1` = self/melee. You pick a *row*, not a number of yards |
| `CastingTimeIndex` | Index into `SpellCastTimes.dbc` | `1`=instant, higher = a real cast bar. Again an index, not ms directly |
| `DurationIndex` | Index into `SpellDuration.dbc` | How long an aura lasts; `21` ≈ 30s. Indexes a duration row |
| `SpellVisual[0..1]` | Index into `SpellVisual.dbc` (the looks) | Repoint to reskin; `285` ≈ Fireball's fiery visual |
| `SpellIconID` | Index into `SpellIcon.dbc` (the icon) | The action-bar/tooltip square; `185` ≈ Fireball's icon |
| `ActiveIconID` | Icon shown while the buff is active | Optional; for auras with a distinct active art |
| `Attributes` / `AttributesEx[..7]` | Behaviour flag **bitmasks** | e.g. can't-be-used-while-moving, passive, hidden, ignores LoS. Copy from a similar spell |
| `InterruptFlags` / `AuraInterruptFlags` | What cancels the cast / the aura | e.g. break on damage, break on movement |
| `StackAmount` | Max aura stacks | `5` for a 5-stack debuff |
| `ProcChance` / `ProcFlags` | Chance and trigger for proc spells | For on-hit/on-cast triggered effects |
| `ProcCharges` | How many times a proc aura can fire before falling off | `1` = one-shot proc; `0` = unlimited |
| `MaxLevel` / `BaseLevel` / `SpellLevel` | Level scaling band for the effect | `SpellLevel` anchors the per-level scaling; set to your spell's intended level for sane numbers |
| `MaxTargetLevel` | Cap on the level a spell can affect | e.g. crowd-control that only works on mobs at/below a level |
| `MaxAffectedTargets` | Hard cap on how many it can hit | `5` for an AoE that only ever strikes 5 targets regardless of radius |
| `Reagent[0..7]` / `ReagentCount[0..7]` | Item ids consumed on cast + counts | Component costs (e.g. a tradeskill or summon needing reagents) |
| `Totem[0..1]` | Required totem/tool item ids | "Requires a Blacksmith Hammer"-style tool gates |
| `RequiresSpellFocus` | Index into `SpellFocusObject.dbc` | Must be near an anvil/forge/etc. GameObject to cast |
| `Stances` (`ShapeshiftMask`) | Bitmask of forms it's usable in | Druid/warrior stance gating |
| `SpellFamilyName` / `SpellFamilyFlags` | Class "family" + bitmask the talent/set system keys on | **Zero both on custom clones** or talents/gear will wrongly buff your spell (see gotchas) |
| `EquippedItemClass` | Restrict to a weapon/item type | e.g. only usable with a bow |
| `SpellName_Lang_enUS` | The displayed name | `'Cheeky Fireball'`. There are per-locale columns; enUS is the one you need |
| `Description_Lang_enUS` | Tooltip text | Supports `$s1`/`$d`-style tokens that pull live numbers |
| `AuraDescription_Lang_enUS` | Text shown on the buff/debuff | The short line under the icon when active |

> 💡 **The two "gotchas" everyone hits.** (1) `EffectBasePoints` is stored as **value − 1** — set `4999` for
> 5000. (2) `RangeIndex`, `CastingTimeIndex`, `DurationIndex` are **indexes into other DBCs**, not raw
> yards/seconds. To get a 40-yard range you find (or add) the right `SpellRange.dbc` row and use *its* id.

---

## The "index" DBCs — turning numbers into yards / seconds

Four columns above (`RangeIndex`, `CastingTimeIndex`, `DurationIndex`, `EffectRadiusIndex`) are *not* the value
you want — they're a **row id** in a small lookup DBC. You either reuse an existing row that already holds the
value you need, or add a new high-id row. **Do not guess these** — the exact ids differ slightly between dbc
versions; open the dbc and read the row. The common ones on a stock 3.3.5 `Spell.dbc`:

| Index column | Lookup DBC | Holds | Handy existing rows (verify on YOUR dbc!) |
|---|---|---|---|
| `CastingTimeIndex` | `SpellCastTimes.dbc` | A cast time in ms | `1` = instant (0 ms); `2` ≈ 0.5s; `3` ≈ 1.0s; `4` ≈ 1.5s; higher = longer bars |
| `DurationIndex` | `SpellDuration.dbc` | An aura length (ms, can scale by level) | `21` ≈ 30s; `27` ≈ 15s; `8` = "permanent until removed"; `0` = no duration |
| `RangeIndex` | `SpellRange.dbc` | Min/max yards | `1` = self only; `2` ≈ combat/melee; `4` ≈ 30 yd; `6` ≈ 0–40 yd |
| `EffectRadiusIndex` | `SpellRadius.dbc` | AoE radius in yards | small rows ≈ 5/8/10 yd; pick the row whose radius matches your AoE |

> ⚠️ The "handy rows" above are typical but **not guaranteed** on every modified dbc. The safe habit: clone a
> spell that already has the cast time / duration / range you want (a 1.5s cast nuke, a 30s buff), and the
> indexes come along for free. Only build new lookup rows when nothing existing matches.

---

## Implicit targets — who/what each effect hits (`EffectImplicitTargetA/B`)

`EffectImplicitTargetA[n]` (with optional `…B[n]`) is a `SpellImplicitTarget` id that tells the engine *who*
effect `n` lands on. Pick wrong and a "single-target nuke" hits nobody, or an AoE only hits the caster. The
everyday ones:

| Id | Target | Use for |
|---|---|---|
| `0` | None | An effect that needs no target operand |
| `1` | UnitCaster (self) | Self-buffs, self-heals |
| `6` | UnitTargetEnemy | Single-target nukes/debuffs on your current hostile target |
| `21` | UnitTargetAlly | Single friendly target (heals, friendly buffs) |
| `22` | DestTargetEnemy / area-at-target | The anchor for ground/AoE effects (pair with a `…B` of "enemies in area") |
| `15` | UnitSrcAreaEnemy | All enemies in a radius around the **caster** (PBAoE) — needs `EffectRadiusIndex` |
| `16` | UnitDestAreaEnemy | All enemies in a radius around the **target/ground point** — needs `EffectRadiusIndex` |
| `18` | UnitDestAreaAlly | Friendly AoE (group heals at a point) |
| `25` | UnitTarget | Generic "the spell's target" regardless of friend/foe |
| `30` | UnitConeEnemy | A frontal cone of enemies (breath/cleave-style) |

> 💡 **AoE recipe:** `EffectImplicitTargetA = 16` (enemies in area at target) **+** a valid `EffectRadiusIndex`.
> Leave `EffectImplicitTargetB = 0`. Forgetting the radius index is the #1 reason a "fireball that should
> splash" only hits the primary target.

---

## Effect types — what a spell *does* (`Effect[0..2]`)

`Effect[n]` is the verb. There are ~150 effect ids; these are the ones you'll use constantly. (Full list:
wowdev.wiki "SpellEffects".)

| Id | Effect | What it does / example |
|---|---|---|
| `0` | None | Empty slot — leave unused effects at 0 |
| `2` | SchoolDamage | Direct damage of the spell's `School`; the classic nuke. Amount = `EffectBasePoints` |
| `3` | Dummy | "Do nothing engine-side; let script handle it." The hook for custom [C++](#20-cpp)/[Eluna](#05-lua) logic |
| `6` | ApplyAura | Apply a buff/debuff — then `EffectApplyAuraName` decides *which* aura (see next table) |
| `8` | HealthLeech | Damage that returns some health to the caster (drain-life-style) |
| `9` | HealthFunnel | Channeled health transfer (warlock pet funnel) |
| `10` | Heal | Direct heal; amount = `EffectBasePoints` |
| `18` | Resurrect | Bring a dead player back (combat/out-of-combat res) |
| `24` | CreateItem | Conjure/create an item into bags (e.g. make a token) |
| `27` | PersistentAreaAura | Ground-targeted aura field (e.g. a Consecration-style zone) |
| `28` | SummonObject | Spawn a `GameObject` ([GameObjects](#11-gameobjects)) — portals, traps, banners |
| `30` | Energize | Restore power (mana/rage/energy) |
| `35` | ApplyAreaAuraParty | Aura that affects the caster's party in range (group buffs) |
| `38` | Dispel | Remove auras from the target |
| `48` | StealBeneficialBuff | Spellsteal-style: take a buff off the target |
| `56` | Summon | Summon a creature (pet, guardian, totem) — `EffectMiscValue` = creature entry |
| `60` | ProficiencySkill | Grant a weapon/armor proficiency |
| `64` | TriggerSpell | Cast another spell as a side effect — put the spell id in `EffectTriggerSpell` |
| `77` | ScriptEffect | Generic scripted effect hook (engine defers to script) |
| `78` | Sanctuary | Drop the target from combat (vanish-style) |
| `83` | Stuck | "Unstick" teleport (the hearth/stuck helper) |
| `109` | SummonDeadPet | Resurrect the hunter/warlock pet |
| `123` | SendTaxi | Put the target on a flight path |

> 💡 A spell can do up to **three things at once** — fill `Effect1`, `Effect2`, `Effect3`. Example: `Effect1=2`
> (damage) + `Effect2=6` ApplyAura (a slow). Each effect has its own `EffectBasePoints`/target columns.

---

## Aura types — what an *aura* does (`EffectApplyAuraName[0..2]`)

When `Effect[n] = 6` (ApplyAura), the engine reads `EffectApplyAuraName[n]` to know *which kind* of buff to
apply. There are ~300 aura ids; here are the everyday ones.

| Id | Aura (ApplyAuraName) | What it does / example |
|---|---|---|
| `0` | None | Placeholder |
| `2` | ModPossess | Mind-control the target |
| `3` | PeriodicDamage | A DoT — ticks `EffectBasePoints` every `EffectAmplitude` ms |
| `4` | Dummy | No engine behaviour; a flag a [script](#05-lua) watches for |
| `7` | PeriodicTriggerSpell | Every `EffectAmplitude` ms, cast `EffectTriggerSpell` — the engine for ticking proc auras |
| `8` | PeriodicHeal | A HoT — heals each tick |
| `12` | ModStun | Stun the target (no actions) |
| `13` | ModDamageDone | Flat increase to damage done (by school) |
| `15` | DamageShield | Reflect/return damage to attackers (thorns-style) |
| `16` | ModStealth | Stealth |
| `18` | ModInvisibility | Invisibility |
| `22` | ModResistance | Change armor/resistances |
| `26` | ModRoot | Root the target in place |
| `29` | ModStat | Change a primary stat (Str/Agi/Sta/Int/Spi) by `EffectMiscValue` |
| `31` | ModIncreaseSpeed | Movement speed buff (run-speed mounts/sprints) |
| `33` | ModDecreaseSpeed | Slow / snare |
| `36` | Mounted | Turn the player into a mount display ([Mounts](#10-mounts-pets-sounds)) |
| `39` | SchoolImmunity | Immune to a damage school (`EffectMiscValue` = school mask) — iceblock/divine-shield style |
| `44` | Track creatures / `45` Track resources | The minimap "track X" toggles |
| `56` | Transform | Morph the target into another creature model |
| `78` | ModThreat | Change threat generation |
| `79` | ModDamagePercentDone | **Percent** increase to damage done (e.g. +10% spell power buff) |
| `99` | ModAttackPower | Flat attack power |
| `123` | ModTargetResistance | Reduce the target's resistance (spell penetration debuff) |
| `137` | ModHealingDone (ModHealing) | Increase healing done — a classic "+N healing" buff |
| `138` | ModHealingPct | Percent increase to healing done |
| `69` | SchoolAbsorb | A damage-absorbing shield (PW:Shield style); `EffectBasePoints` = amount soaked |
| `158` | SchoolAbsorbPercent / shield variants | School-specific absorb shields — confirm the exact id on your dbc before shipping |

> ⚠️ Aura ids drift slightly between enum dumps and the raw dbc. **Trust the numbers your own
> `Spell.dbc`/core enum uses** (`AuraType` in AzerothCore `SpellAuraDefines.h`) over any web list, and always
> `.cast`-verify a buff in-game before shipping it.

> 💡 **DoT/HoT recipe:** `Effect1=6` ApplyAura, `EffectApplyAuraName1=3` (PeriodicDamage) or `8` (PeriodicHeal),
> `EffectBasePoints1` = per-tick amount, `EffectAmplitude1=3000` (tick every 3s), and a `DurationIndex` that
> sets total length. That single row is a complete damage-over-time spell.

---

## The visual chain — making it *look* different

The visuals are four DBCs feeding into a `.m2`:

| DBC | Holds | You touch it to… |
|---|---|---|
| `SpellVisual.dbc` | Per-stage list of kits (precast / cast / channel / impact / state) | Repoint a spell's `SpellVisual1` here to swap its whole look |
| `SpellVisualKit.dbc` | A bundle of effects + sounds + animations for one stage | Mix/match which particle plays at, say, impact |
| `SpellVisualEffectName.dbc` | Names a `.m2` particle model + scale | Point at a different particle, or your custom one |
| `Spells\*.m2` (+ `.blp`) | The actual particle geometry/textures | Reskin the `.blp` to recolor; replace the `.m2` for a new shape |

**Two levels of effort:**

- **Reskin (cheap, no model work):** pick a spell whose visual you love, note its `SpellVisual1`, and set your
  spell's `SpellVisual1` to the same number. Instant fancier look, zero new files.
- **Custom particle (real work):** add a new `SpellVisualEffectName` row pointing at a `.m2` you place under
  `client/Spells/`, wrap it in a new `SpellVisualKit` row, reference that kit from a new `SpellVisual` row, and
  point your spell at that. This is exactly what spell-visual packs do internally.

> 📸 *Screenshot slot: the same spell cast twice — left with its original SpellVisual, right after repointing to
> a flashier one -> save as assets/shots/09-spells-visual-swap.png*

---

## SpellIcon.dbc — the tooltip square

`SpellIcon.dbc` is tiny: each row is just an `ID` and a **texture path** like `Interface\ICONS\Spell_Cheeky`
(no extension; the engine appends `.blp`). To give your spell a custom icon:

1. Make a 64×64 image, convert PNG → `.blp` ([Textures](#02-texture)), place it at
   `client/Interface/ICONS/Spell_Cheeky.blp`.
2. Add a `SpellIcon.dbc` row (high ID) with `TexturePath = Interface\ICONS\Spell_Cheeky`.
3. Set your spell's `SpellIconID` to that row's id.

The icon is **client-side only** — it lives in the MPQ and never needs a server copy.

---

## Quick wins without building a new spell

- **Reskin a spell's look** — set its `SpellVisual1` to a fancier existing kit. One number, big payoff (great
  for making a boss's basic attack look epic).
- **Recolor a particle** — many fire/frost/arcane effects are just `.blp` textures under `Spells\`. Tint the
  `.blp` ([Textures](#02-texture)) for a green fireball with **zero DBC work**.
- **Reuse an existing spell on an NPC** — you often don't need a new spell at all; hand the boss an existing
  high-impact spell id via [SmartAI](#08-smartai) `action_type 11`.
- **Buff numbers only** — clone via `spell_dbc` and change just `EffectBasePoints` to make a harder-hitting
  version of an existing ability for a custom boss.

---

## Worked example: "Cheeky Fireball" (NPC nuke), start to finish

Goal: a boss ability that hits for ~5000 Fire damage on a 1.5s cooldown, reusing Fireball's look and icon.
Because only an NPC casts it, we use the **safe `spell_dbc` method** — no client risk.

1. **Clone Fireball (133) → 800500** in `spell_dbc` (full SQL in the downloadable file).
2. **Edit the mechanics:** `Effect1=2` (SchoolDamage), `EffectBasePoints1=4999` (~5000), `School=4` (Fire),
   `RecoveryTime=1500`, name `'Cheeky Fireball'`.
3. **Reuse the look + icon:** keep `SpellVisual1=285` and `SpellIconID=185` (Fireball's).
4. **Apply:** `mysql -u acore -p acore_world < 09-spells-clone.sql`, then `.reload spell_dbc` in the console.
5. **Give it to the boss** (SmartAI `action_type 11`, `action_param1 800500`) — see [SmartAI](#08-smartai).
6. **Verify:** `.cast 800500` at a dummy → confirm ~5000 Fire damage and the 1.5s cooldown in the combat log.

The full, robust SQL (with the complete column list and the optional SmartAI hook) is in
[09-spells-clone.sql](files/09-spells-clone.sql).

```sql
-- Excerpt — the edit step (full file linked above)
UPDATE spell_dbc SET
   Effect1               = 2,       -- SchoolDamage
   EffectBasePoints1     = 4999,    -- ~5000 (stored as value - 1)
   School                = 4,       -- Fire
   RecoveryTime          = 1500,    -- 1.5s cooldown
   SpellVisual1          = 285,     -- reuse Fireball's visual
   SpellIconID           = 185,     -- reuse Fireball's icon
   SpellName_Lang_enUS   = 'Cheeky Fireball'
WHERE ID = 800500;
```

---

## Worked example B: "Cheeky Burn" — a PLAYER-castable DoT, every step

The first example was NPC-only, so it needed no client work. This one is the harder, complete case: a spell a
**player** casts from their spellbook, with a real name, tooltip, ticking numbers, icon, and cast animation for
*everyone*. That means the row must exist **identically on the client and the server** (the double-place rule),
*plus* you supply the server-side mechanics. We'll build a Shadow DoT that ticks ~600 every 3s for 15s.

**0. Decide the method & reserve ids.** Player-castable → **Method B** (client + server). Reserve `800600`
(spell), and a `SpellIcon.dbc` id like `800010` if you want a custom icon. Stay in your 800000+ band.

**1. Server half — add the row to `spell_dbc` (AzerothCore).** Clone a spell that *already is* a DoT so the
index columns are valid. Corruption (172) is a Shadow DoT — clone it, then overwrite the effect to your
numbers. The full, commented SQL is the downloadable
[09-spells-dot-player.sql](files/09-spells-dot-player.sql); the heart of it:

```sql
DELETE FROM spell_dbc WHERE ID = 800600;
INSERT INTO spell_dbc (ID /* ...full column list... */)
SELECT 800600 /* ...same columns... */ FROM spell_dbc WHERE ID = 172;

UPDATE spell_dbc SET
   Effect1                  = 6,     -- ApplyAura
   EffectApplyAuraName1     = 3,     -- PeriodicDamage (a DoT)
   EffectBasePoints1        = 599,   -- per TICK, stored as value-1 => ~600
   EffectDieSides1          = 1,     -- flat tick, no spread
   EffectAmplitude1         = 3000,  -- tick every 3s
   EffectImplicitTargetA1   = 6,     -- single enemy
   School                   = 16,    -- Shadow
   DurationIndex            = 27,    -- ~15s row (VERIFY on your dbc)
   CastingTimeIndex         = 1,     -- instant
   SpellFamilyName          = 0,     -- detach from Warlock family (see gotcha)
   SpellFamilyFlags         = 0,
   SpellName_Lang_enUS      = 'Cheeky Burn',
   Description_Lang_enUS    = 'Burns the target for $o1 Shadow damage over $d.',
   AuraDescription_Lang_enUS= 'Suffering $w1 Shadow damage every $t1 sec.'
WHERE ID = 800600;
```

Apply it and hot-reload: `mysql -u acore -p acore_world < 09-spells-dot-player.sql` then `.reload spell_dbc`.

**2. Client half — the matching `Spell.dbc` row.** Open the *real* `Spell.dbc` in WDBX Editor, clone row 172
to `800600`, and set the **same** name, school, effect/aura, icon, `SpellVisual1`, and *especially* the same
`DurationIndex`/`CastingTimeIndex` so the tooltip and cast bar match the server. (Only client-rendered fields
strictly *must* match — name, icon, visual, cast time, range, duration — but copying the whole row keeps you out
of trouble.) Save the dbc into `20-source/dbc/Spell.dbc`.

**3. (Optional) custom icon.** Draw a 64×64 PNG, convert to `.blp` ([Textures](#02-texture)), place it at
`20-source/client/Interface/ICONS/Spell_CheekyBurn.blp`. Add a `SpellIcon.dbc` row `800010` with
`TexturePath = Interface\ICONS\Spell_CheekyBurn`, set the spell's `SpellIconID = 800010` in **both** the client
dbc row and the server `spell_dbc` row. Skip this step to just reuse an existing icon id.

**4. Build & deploy.** Run `build.ps1` ([Packaging](#18-packaging)) — it packs the client `patch-MOD.MPQ` (with
the new `Spell.dbc` + icon) **and** copies `Spell.dbc` to the server `data/dbc/`. Because the client `Spell.dbc`
changed, you must **restart the worldserver** (the file dbc is loaded at startup) and **fully relaunch the
client** (MPQs are read once at launch — a `/reload` is not enough).

**5. Teach & cast.** In-game: `.learn 800600`, then drag it from your spellbook to your bar and cast it on a
target dummy.

**Expected in-game result:** the spell shows your name/icon, casts instantly, applies a 15s debuff, and the
combat log shows a ~600 Shadow tick every 3 seconds (≈3000 total). The tooltip reads its numbers live from the
`$o1`/`$w1`/`$t1`/`$d` tokens, so it stays correct if you later change the base points.

> ⚠️ **Why the `SpellFamilyName/Flags` reset matters here.** Cloning Corruption keeps its family flags, so a
> Warlock's Corruption talents/glyphs/4-set bonuses could silently buff (or break) your custom spell. Zeroing
> both makes it a standalone spell the talent system ignores. This bites people constantly when they clone a
> *class* spell.

> 📸 *Screenshot slot: the Cheeky Burn debuff icon on a target dummy with the combat log showing the 3s Shadow
> ticks -> save as assets/shots/09-spells-dot-ticks.png*

---

## Tools for spell work

| Tool | Use |
|---|---|
| **WDBX Editor** | The standard 3.3.5 DBC editor — clone/edit `Spell.dbc`, `SpellIcon.dbc`, the visual DBCs |
| **`spell_dbc` table** (AzerothCore) | Add server-side spells from SQL with no client risk — the safe default for NPC abilities |
| **HeidiSQL / MySQL Workbench** | Run/inspect the `spell_dbc` SQL against the world DB |
| **BLPConverter / Photoshop BLP plugin** | PNG ↔ `.blp` for custom icons and recolored particle textures ([Textures](#02-texture)) |
| **WoW Model Viewer** | Preview `.m2` particle effects before wiring them into the visual chain |
| **wowdev.wiki (DB/Spell)** | Authoritative column reference for the 3.3.5 layout |
| **`.cast` / `.learn` / `.reload spell_dbc`** | In-game GM commands to test, teach, and hot-reload spells |
| **wowhead (filtered to WotLK)** | Look up real spell ids to clone and their visual/icon ids |

---

## AzerothCore vs TrinityCore — the exact differences for spells

The spell *chain*, column meanings, and visual/icon DBCs are identical on both cores. What differs is **how you
add the spell** and a few command/table names.

| Topic | AzerothCore | TrinityCore 3.3.5 |
|---|---|---|
| Server-side custom spell | `spell_dbc` table in the **world** DB (`acore_world`) — additive, no client edit for NPC spells | **No `spell_dbc` table.** You edit the real `Spell.dbc` (client + server `data/dbc/`) for *every* custom spell, even NPC-only ones |
| Hot-reload a spell change | `.reload spell_dbc` (re-reads the table into memory) | No hot-reload of dbc spells — **restart the worldserver** after changing `Spell.dbc` |
| World DB name (default) | `acore_world` | `world` |
| World DB user (default) | `acore` | `trinity` |
| Spell tuning overrides | `spell_dbc` + `spell.dbc` file; behaviour tweaks via `Spell*` aux tables (`spell_bonus_data`, `spell_proc`, `spell_threat`, `spell_script_names`) | Same aux tables exist (`spell_bonus_data`, `spell_proc_event`, `spell_threat`, `spell_script_names`) — names mostly match, but **`spell_proc` (AC) ≈ `spell_proc_event` (TC)** |
| Attaching a C++ script | `spell_script_names` (SpellName = your `SpellScript`/`AuraScript` class) | Same table, same idea ([C++](#20-cpp)) |
| `.cast` / `.learn` / `.aura` GM commands | Identical | Identical |

> 💡 **Practical upshot:** on AzerothCore, NPC/boss abilities should almost always go through `spell_dbc`
> (zero client risk, hot-reloadable). On TrinityCore you don't get that shortcut — even a boss-only spell forces
> a `Spell.dbc` edit + worldserver restart, so plan your dbc edits in batches. The auxiliary tables
> (`spell_bonus_data` for spell-power coefficients, `spell_proc`/`spell_proc_event` for proc rules,
> `spell_threat` for threat overrides) are how *both* cores fine-tune a spell *after* the dbc defines it.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| `.cast 800500` says "Unknown spell" / nothing happens | The row isn't in memory yet | On AC run `.reload spell_dbc`; on TC restart the worldserver. Confirm the row exists: `SELECT ID FROM spell_dbc WHERE ID=800500;` |
| Spell works on NPC but a **player** gets an empty/red tooltip & no icon | Server-only row; the **client** has no `Spell.dbc` entry | Use **Method B** — ship the identical row in the client MPQ and relaunch the client (a `/reload` won't load a new MPQ) |
| **Client crashes the moment the spell is cast** | Client/server `Spell.dbc` mismatch, or a column points at a non-existent index row | Make the client+server rows identical; verify `RangeIndex`/`CastingTimeIndex`/`DurationIndex`/`SpellVisual` point at rows that *exist* in those dbcs |
| Damage/heal is off by exactly 1 (e.g. 4999 instead of 5000) | `EffectBasePoints` is stored as **value − 1** | Store `4999` for 5000; the engine adds the missing 1 |
| Damage is wildly higher/lower than `EffectBasePoints` | Spell-power coefficient / level scaling, or a `Dummy` effect that a script overrides | Check `spell_bonus_data` (coefficient) and `SpellLevel`/`BaseLevel`; if `Effect=3` Dummy, the number comes from a [script](#05-lua), not the dbc |
| DoT/HoT applies but never ticks (or ticks once) | Missing `EffectAmplitude` or a `DurationIndex` of 0 | Set `EffectAmplitude1=3000` (tick interval) **and** a `DurationIndex` that is a real, non-zero duration row |
| AoE only hits the primary target | No `EffectRadiusIndex`, or a single-target `EffectImplicitTargetA` | Use an area target (`16` enemies-in-area) **and** set a valid `EffectRadiusIndex` |
| Tooltip shows `$s1`/`$o1` literally instead of a number | Wrong/empty token, or the referenced effect slot is empty | Match the token's index to a populated effect (`$o1` needs `Effect1` filled); use `$s1` for direct, `$o1` for over-time, `$w1` per-tick |
| Custom icon shows the "red question mark" | `.blp` missing/wrong path, or `SpellIcon.dbc` path has an extension | `TexturePath` = `Interface\ICONS\Spell_X` (NO `.blp`); confirm the `.blp` is actually in the MPQ and the client relaunched |
| Cloned class spell behaves oddly (talents buff it, glyph changes it) | Inherited `SpellFamilyName`/`SpellFamilyFlags` | Zero both on the clone so the talent/set system ignores it |
| `.reload spell_dbc` errors or the new row is ignored | Inserted into the wrong DB, or a NOT-NULL column left empty | Run against the **world** DB; clone a full row (`INSERT ... SELECT`) so every column has a valid value |
| New high-id spell collides with another mod | Two mods both used the same id | Keep to your reserved 800000+ band and document it; renumber the duplicate |

---

## Common mistakes & gotchas

- **`EffectBasePoints` is value − 1.** Always store one less than the number you want (`4999` → 5000). This is
  the single most common spell bug.
- **Index columns are not units.** `RangeIndex`/`CastingTimeIndex`/`DurationIndex`/`EffectRadiusIndex` are *row
  ids* in lookup DBCs, not yards/seconds/ms. Clone a spell that already has the timing you want.
- **Reload vs restart.** AC `spell_dbc` edits → `.reload spell_dbc` (instant). Client `Spell.dbc` (Method B) and
  *all* TrinityCore spell edits → **worldserver restart**, plus a full **client relaunch** for the MPQ.
- **`/reload` does not reload MPQs.** The in-game `/reload` only re-reads UI Lua/XML. A changed `Spell.dbc` or
  icon `.blp` needs the game client fully closed and reopened.
- **Client + server both needed for player spells.** A `spell_dbc`-only row is invisible to players' spellbooks
  and tooltips — fine for NPCs, broken for player-cast spells.
- **Mismatched dbc = crash, not a graceful error.** Half-shipping `Spell.dbc` (server edited, client not, or
  vice-versa) can hard-crash the client on cast. Build both halves together.
- **Cloning a class spell drags its family flags.** Reset `SpellFamilyName`/`SpellFamilyFlags` to `0` or talents
  and set bonuses will silently modify your custom spell.
- **School is a bitmask, not an index.** `4` = Fire, `16` = Shadow; you can OR schools together. Don't confuse
  it with `PowerType` (a small enum) or `RangeIndex` (a lookup id).
- **`PowerType` for health is `-2` (signed).** If your DB column is unsigned, a health-cost spell needs the
  signed value; check the column type before inserting.
- **Effect `3` (Dummy) does nothing on its own.** The number in `EffectBasePoints` is just data for a
  [script](#05-lua)/[C++](#20-cpp) hook — without the script, a Dummy spell is inert.
- **Don't reuse low ids.** Inserting below ~800000 risks colliding with Blizzard spells or a future module/patch.
  Reserve a high band once and never leave it.
- **`AuraType`/`SpellEffect` ids drift between web lists.** Trust your core's enum headers
  (`SpellAuraDefines.h`, `SharedDefines.h`) and always `.cast`-verify before shipping.

---

## FAQ

**Q: My spell works when an NPC casts it but a player sees "Unknown spell." Why?**
A player's *client* has no `Spell.dbc` row, so it can't render the tooltip/icon/name. `spell_dbc` is server-only.
For anything a player casts from their spellbook you must do Method B (ship the identical client row in an MPQ).

**Q: Do I really have to restart the whole server for one spell?**
On AzerothCore, no — `spell_dbc` edits hot-reload with `.reload spell_dbc`. But a change to the actual
`Spell.dbc` *file* (the client side of a player spell, and every spell on TrinityCore) is loaded at startup, so
that half needs a worldserver restart and a client relaunch.

**Q: How do I make a spell hit harder without touching damage formulas?**
Clone it into `spell_dbc` and raise `EffectBasePoints` (remember value − 1). If the result still seems off, the
spell has a spell-power coefficient in `spell_bonus_data` adding more on top — tune that too.

**Q: What's the difference between `Effect` and `EffectApplyAuraName`?**
`Effect` is the verb (damage, heal, **ApplyAura**, summon…). Only when `Effect = 6` (ApplyAura) does the engine
read `EffectApplyAuraName` to learn *which kind* of buff/debuff to apply (DoT, slow, +stat…). A nuke uses
`Effect = 2` and ignores the aura column entirely.

**Q: Can one spell do several things at once (damage + slow + a debuff)?**
Yes — there are three parallel effect slots. Fill `Effect1/2/3`, each with its own `EffectBasePoints`, target,
and (if it's an aura) `EffectApplyAuraName`. Example: `Effect1=2` damage + `Effect2=6`/`EffectApplyAuraName2=33`
ModDecreaseSpeed for a snaring nuke.

**Q: How do I give a spell a custom particle, not just a recolor?**
Build the full visual chain: a `SpellVisualEffectName.dbc` row naming your `.m2` under `Spells\`, wrapped in a
new `SpellVisualKit.dbc` row, referenced by a new `SpellVisual.dbc` row, then point the spell's `SpellVisual1`
at that. Everything is client-side and goes in the MPQ.

**Q: Where do the tooltip numbers like "5000 damage over 15 sec" come from?**
From `$`-tokens in `Description_Lang_enUS`: `$s1` = effect 1's direct value, `$o1` = its over-time total, `$w1` =
per-tick, `$t1` = the tick interval in seconds, `$d` = total duration. The client computes them live from your
dbc fields, so the tooltip stays correct when you retune.

**Q: AzerothCore or TrinityCore — does my spell SQL port over?**
The dbc/column meanings port, but the *delivery* doesn't: AC's `spell_dbc` table has no TrinityCore equivalent.
On TC you'd instead add the row to the `Spell.dbc` file (client + server) and restart. See the comparison table
above.

---

## Things to try
- **Clone-and-buff a boss spell** — copy an existing spell into `spell_dbc`, change only `EffectBasePoints`,
  and hand it to a custom creature for a harder-hitting version.
- **Build a DoT from scratch** — `Effect1=6` ApplyAura + `EffectApplyAuraName1=3` PeriodicDamage +
  `EffectAmplitude1=3000`; watch it tick. Ready-made: [09-spells-dot-player.sql](files/09-spells-dot-player.sql).
- **Reskin a basic attack** — repoint one creature spell's `SpellVisual1` to a flashier kit and pull the mob.
- **Recolor a fireball** — tint the particle `.blp` for a green/purple variant with no DBC edits.
- **Make a custom-icon player buff** — full Method B with your own `SpellIcon.dbc` row and a `.blp` you drew.
- **Chain spells** — use `Effect=64` TriggerSpell so casting A also fires B.

---

## Your custom-spell checklist
- [ ] Chose the right method: `spell_dbc` (NPC/server) vs full client-side (player-castable)
- [ ] Used a **high ID band** (e.g. 800000+) for the spell, icon, and any visual rows
- [ ] Cloned a *similar* spell rather than building a row from zero (valid index columns)
- [ ] Set `Effect`/`EffectApplyAuraName` correctly and remembered `EffectBasePoints` = value − 1
- [ ] `RangeIndex` / `CastingTimeIndex` / `DurationIndex` point at real rows in their DBCs
- [ ] Name + description set (`SpellName_Lang_enUS`, `Description_Lang_enUS`)
- [ ] Icon: `SpellIcon.dbc` row + `.blp` (client only) if a custom icon was wanted
- [ ] Visual: reused a `SpellVisual1` or built the full `SpellVisual→Kit→EffectName→.m2` chain
- [ ] **Client-side spells:** identical `Spell.dbc` row in BOTH client MPQ and server `data/dbc/`
- [ ] Applied: `.reload spell_dbc` (Method A) or rebuilt MPQ + restarted (Method B)
- [ ] **Verified in-game** with `.cast` / `.learn` and checked the combat log + tooltip

---

## ✅ You learned
- The **spell chain**: `Spell.dbc` (mechanics hub) → `SpellVisual → SpellVisualKit → SpellVisualEffectName →
  .m2` (looks) → `SpellIcon.dbc` (icon), and how a cast walks it end to end.
- The **two methods** and when to use each: the additive AzerothCore **`spell_dbc` SQL clone** (safe for
  NPC/boss abilities, no client risk) vs the **full client-side `Spell.dbc` edit** (required for player spells),
  plus that **TrinityCore has no `spell_dbc`** and always edits the DBC directly.
- The **key `Spell.dbc` columns** (`Effect[0..2]`, `EffectBasePoints`, `EffectApplyAuraName`, `School`,
  `PowerType`/`ManaCost`, `RecoveryTime`, `RangeIndex`, `CastingTimeIndex`, `SpellVisual`, `SpellIconID`,
  `Attributes`, name/description) — with the `value − 1` and "indexes-not-units" gotchas.
- The **Effect-type** and **AuraType** reference tables, the **visual chain** and **`SpellIcon.dbc`**, the
  **high-ID-range rule**, **quick wins** (reskin a visual, recolor a `.blp`), and **two** full worked examples
  (an NPC nuke and a player-castable DoT) with downloadable `.sql`.
- The **index DBCs** (`SpellCastTimes`/`SpellDuration`/`SpellRange`/`SpellRadius`) and **implicit-target** ids,
  the **AzerothCore vs TrinityCore** delivery differences, a **troubleshooting table**, the **common
  gotchas**, and an **FAQ** — enough to ship a working spell, not just understand the chain.

Next: [Mounts, Pets & Sounds](#10-mounts-pets-sounds) — rides, companions, and audio (which reuse this spell chain).
