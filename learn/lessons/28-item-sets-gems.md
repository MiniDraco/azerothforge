<!-- pass2-complete -->
# Item Sets, Sockets, Gems & Enchants

> **The one idea:** sets, sockets, gems and enchants are all the *same trick* — a tiny bit of
> SQL on `item_template` points into a DBC, and the DBC points at a **spell or an enchantment**
> that actually grants the stats. Learn that chain once and you can build every "tier set bonus,"
> "+20 Agility gem," and "fiery weapon enchant" the game has ever had.

![item_template links to ItemSet.dbc and GemProperties.dbc, which resolve through Spell.dbc and SpellItemEnchantment.dbc into stats and auras on the equipped player](assets/28-item-sets-gems.svg)

This lesson goes deep on four interlocking systems that turn flat gear into *interesting* gear:

1. **Item sets** — wear N pieces of a set, get a bonus (a spell aura). `ItemSet.dbc`.
2. **Sockets** — the colored holes on an item. `item_template.socketColor_*`.
3. **Gems** — items you slot into sockets to add stats. `GemProperties.dbc`.
4. **Enchantments** — the universal "this grants stats/procs" record. `SpellItemEnchantment.dbc`.

The common thread is the last one. **`SpellItemEnchantment.dbc` is the engine** behind gems, weapon
enchants, socket bonuses, and many on-equip effects. Build it once, deliver it five different ways.

Before this lesson you should be comfortable with [Items](#03-item) (creating `item_template` rows),
[Spells](#09-spells) (because set bonuses *are* spells), and how DBCs ship to client + server from
[Engine Setup](#01-engine). When you want to hand these out, see [Vendors & Loot](#07-vendors-loot)
and [Eluna Scripting](#05-lua).

> 💡 **The golden rule of DBCs:** every DBC you touch in this lesson must be identical on the
> **client** (inside a `patch-?.MPQ` in `Data/`) **and** the **server** (its `dbc/` directory). If
> only the server has your `ItemSet.dbc` row, the bonus still applies but the tooltip is blank /
> the client may disconnect on a mismatch. Ship both, every time.

---

## Part 1 — Item Sets (`ItemSet.dbc`)

A "set" is just a list of item ids plus a list of *(bonus spell, pieces-required)* pairs. When the
core sees you wearing enough pieces, it casts the bonus spell on you as a permanent aura; take a
piece off and the aura drops. **There is no special "set bonus stat" system — the bonus is always a
spell**, which is why [Spells](#09-spells) is a prerequisite.

### The data flow

```
item_template.itemset = 1500        (SQL: each piece points at the set id)
        │
        ▼
ItemSet.dbc row 1500                 (DBC: the set definition)
   ItemID[0..9]      = which pieces belong
   SetSpellID[0..7]  = the bonus spells       ─────►  Spell.dbc (an aura)
   SetThreshold[0..7]= pieces needed for each
```

### `ItemSet.dbc` — every field you set

| Field | What it is | Why / example |
|---|---|---|
| `ID` | the set id | matched by `item_template.itemset`; pick a free number (e.g. 1500) |
| `Name_Lang[16]` | localized set name | shows as the green set header in tooltips: "Regalia of the Cheeky Bugger" |
| `ItemID[0..9]` | up to **10** member item entries | list every piece; order doesn't matter |
| `SetSpellID[0..7]` | up to **8** bonus spells | each is a `Spell.dbc` aura — "+10% crit," "summon a pet," anything |
| `SetThreshold[0..7]` | pieces required per bonus | classic tier: `2` for the first, `4` for the second |
| `RequiredSkill` | skill id gate (0 = none) | restrict a crafting set to a profession |
| `RequiredSkillRank` | rank of that skill | e.g. 350 tailoring before the set works |

> ⚠️ The bonus **spells must exist in `Spell.dbc`** on both client and server. A `SetSpellID`
> pointing at a missing spell silently does nothing. Make or clone the aura first (see
> [Spells](#09-spells), `.lookup spell`, or clone an existing tier bonus).

### Build a set, step by step

1. Create your pieces in `item_template` (see [Items](#03-item)). Give each the same `itemset` id.
2. Decide the bonuses as **spells**. The easiest path is to reuse an existing tier-bonus spell
   (e.g. a known "+crit" aura) or clone one to a new id you control.
3. Edit `ItemSet.dbc` row `1500`: set `Name_Lang`, `ItemID[]`, and the `SetSpellID[]` +
   `SetThreshold[]` pairs.
4. Ship `ItemSet.dbc` to client + server. Restart / `.reload item_template`.
5. In-game: `.additem <piece1>`, `.additem <piece2>`, equip both, watch the bonus fire.

Downloadable, ready-to-edit example: **[files/28-item-sets-gems-itemset.sql](files/28-item-sets-gems-itemset.sql)**
(two pieces wired to one set id).

> 💡 **No-DBC alternative:** if you don't want to touch `ItemSet.dbc`, you can fake a set bonus with
> [Eluna](#05-lua) — on `PLAYER_EVENT_ON_EQUIP` count how many of your item ids the player wears and
> `player:AddAura(spell)` / remove it. Less "native" (no tooltip set header), but zero DBC work and
> fully scriptable. Great for event gear.

📸 *Screenshot slot: a tooltip showing the green "(2) Set:" and "(4) Set:" bonus lines on a custom set → save as assets/shots/28-item-sets-gems-1.png*

---

## Part 2 — Sockets (`item_template.socketColor_*`)

Sockets are the colored holes on an item. They live entirely in SQL on the item itself — no DBC.
Three socket slots are supported per item (`socketColor_1`, `_2`, `_3`), plus a **socket bonus**
that activates only when every socket holds a gem of the matching color.

### Socket color values

These are **bitmask color ids**, the same values used by `GemProperties.Type`:

| Value | Color | Notes |
|---|---|---|
| `0` | no socket | empty slot |
| `1` | **META** | only meta gems fit; usually one per item (helms, etc.) |
| `2` | **RED** | strength/agility-style gems |
| `4` | **YELLOW** | crit/haste-style gems |
| `8` | **BLUE** | stamina/spirit-style gems |
| `6` | ORANGE | red+yellow combined (a *gem* color, not normally a socket) |
| `10` | PURPLE | red+blue |
| `12` | GREEN | yellow+blue |
| `14` | PRISMATIC | fits anything |

> 💡 Sockets on an item are almost always plain `1` (meta), `2` (red), `4` (yellow), or `8` (blue).
> The hybrid values are mainly for **gems** (a gem can satisfy two colors). A red gem matches a red
> socket *and* counts toward orange/purple matching.

### The socket columns on `item_template`

| Column | What it does | Why / example |
|---|---|---|
| `socketColor_1` | color of socket 1 | `2` = a red socket |
| `socketContent_1` | content count | set to `1` (legacy field, leave at 1) |
| `socketColor_2` / `socketContent_2` | socket 2 | second hole, e.g. `4` yellow |
| `socketColor_3` / `socketContent_3` | socket 3 | third hole, e.g. `8` blue |
| `socketBonus` | a `SpellItemEnchantment.dbc` id | granted **only if all sockets hold matching-color gems** — the reward for "matching" your gems |
| `GemProperties` | (gems only) the gem's link | `0` for normal gear; non-zero makes the item itself a gem |

> 💡 **AC and TC use the *same* column names here** — `socketColor_1/2/3`, `socketContent_1/2/3`,
> `socketBonus`, `GemProperties`, `itemset` are identical on both cores in 3.3.5a. (Older/odd forks
> occasionally used `socket_color_1`; modern AzerothCore and TrinityCore do not. If a column is
> rejected, run `DESCRIBE item_template;` and match exactly — the DB schema is the source of truth.)
> `socketContent_*` is a legacy count: **always set it to `1` for a real socket**, `0` for "no
> socket." Leaving `socketContent` at `0` while `socketColor` is non-zero makes the hole *not render*.

Ready-to-apply socketed helm with all three socket colors + a socket bonus:
**[files/28-item-sets-gems-socketed-item.sql](files/28-item-sets-gems-socketed-item.sql)**.

> ⚠️ **A "prismatic socket" is different.** Belt buckles / blacksmith extra sockets add a slot at
> runtime via the `PRISMATIC_ENCHANTMENT_SLOT` (enchant slot 6), not a `socketColor_*` column. Don't
> try to bake that into the base item — deliver it as an enchant (see Part 4 / the Eluna file).

📸 *Screenshot slot: an item tooltip showing three colored socket squares and the "Socket Bonus:" line → save as assets/shots/28-item-sets-gems-2.png*

---

## Part 3 — Gems (`GemProperties.dbc`)

A gem is an ordinary `item_template` row with **`class = 3`** and a `GemProperties` value. The
`GemProperties.dbc` row it points at says (a) what **color** the gem is and (b) which
`SpellItemEnchantment.dbc` row holds its **stats**.

### Gem item_template fields

| Field | Value | Why / example |
|---|---|---|
| `class` | `3` | marks the item as a Gem |
| `subclass` | gem color group | `0` Red, `1` Blue, `2` Yellow, `3` Purple, `4` Green, `5` Orange, `6` Meta, `7` Simple, `8` Prismatic |
| `GemProperties` | a `GemProperties.dbc` id | the link to the enchant; the whole point of the gem |
| `stackable` | e.g. `10` | gems usually stack |
| `displayid` | gem icon model | reuse an existing gem display |
| `InventoryType` | `0` | gems are "not equippable" — leave at `0` |
| `bonding` | usually `0` | most gems are BoE; `1` = BoP if you want soulbound gems |
| `RequiredLevel` | optional | gate a powerful gem behind a level if desired |

> ⚠️ **`subclass` (the item's color group) and `GemProperties.Type` (the socket mask the gem
> satisfies) are two different things and must agree.** `subclass` is only cosmetic/UI grouping in
> the gem panel; `Type` is what actually decides which sockets the gem fits and whether it lights a
> socket bonus. A "red" gem should be `subclass = 0` **and** `GemProperties.Type = 2`. Mismatching
> them gives a gem that filters under the wrong color tab or won't socket where players expect.

### `GemProperties.dbc` — every field

| Field | What it is | Why / example |
|---|---|---|
| `ID` | the GemProperties id | matched by `item_template.GemProperties` |
| `Enchant_Id` | a `SpellItemEnchantment.dbc` id | **the stats the gem grants** — this is the heart of the gem |
| `Maxcount_Inv` | legacy inventory limit | usually `0` |
| `Maxcount_Item` | legacy per-item limit | usually `0` |
| `Type` | socket-color mask the gem **satisfies** | `2` red, `4` yellow, `8` blue, `1` meta, `6` orange (red+yellow), `10` purple, `12` green, `14` prismatic |

So a **+20 Agility red gem** is: `item_template` (class 3) → `GemProperties` (Type=2 red,
Enchant_Id=X) → `SpellItemEnchantment` X (Effect=stat, Agility, +20).

Full worked example (cut gem item, with the DBC steps spelled out in the header):
**[files/28-item-sets-gems-gem.sql](files/28-item-sets-gems-gem.sql)**.

> 💡 **Why `Type` matters for matching:** an *orange* gem (`Type = 6`) counts as **both** red and
> yellow, so it lights up the socket bonus in a red socket *and* a yellow socket. That's how Blizzard
> let "orange" gems flexibly satisfy meta-gem color requirements.

---

## Part 4 — Enchantments (`SpellItemEnchantment.dbc`)

This is the universal record. Gems use it. Weapon/armor enchants use it. Socket bonuses use it.
Temporary buffs (sharpening stones, oils) use it. **Master this one DBC and you've mastered all
four systems.**

A row defines up to **three effects**, each with a type, an amount, and an argument.

### `SpellItemEnchantment.dbc` — every field

| Field | What it is | Why / example |
|---|---|---|
| `ID` | enchant id | used by gems, weapon enchants, `socketBonus`, Eluna `SetEnchantment` |
| `Charges` | use count | `0` = unlimited (permanent) |
| `Effect[0..2]` | what each effect does | `5` stat, `3` equip spell, `1` proc spell, `2` damage, `4` resistance |
| `EffectPointsMin[0..2]` | amount (low) | `20` for "+20" |
| `EffectPointsMax[0..2]` | amount (high) | set equal to min for a flat value |
| `EffectArg[0..2]` | which thing each effect targets | for `Effect=5` it's the stat id (3 Agility, 7 Stamina, 19 crit…); for `Effect=3` it's a `Spell.dbc` id |
| `Name_Lang[16]` | tooltip text | "+20 Agility" — **you write this; it isn't auto-generated** |
| `ItemVisual` | weapon glow visual | optional; the shimmer on enchanted weapons |
| `Flags` | misc | `1` = no glow even with a visual, etc. |
| `Src_ItemID` | the source item | cosmetic / reverse lookup |
| `Condition_Id` | a `SpellItemEnchantmentCondition.dbc` id | **meta-gem activation rules** live here |
| `RequiredSkillID` | skill gate | e.g. enchanting, so only enchanters can apply |
| `RequiredSkillLevel` | skill rank gate | rank needed to apply |

### The stat ids (`EffectArg` when `Effect = 5`)

| Id | Stat | Id | Stat |
|---|---|---|---|
| `0` | Mana | `18` | Hit rating |
| `1` | Health | `19` | Crit rating |
| `3` | Agility | `31` | Hit rating (spell) |
| `4` | Strength | `32` | Crit rating (alt) |
| `5` | Intellect | `35` | Resilience |
| `6` | Spirit | `36` | Haste rating |
| `7` | Stamina | `37` | Expertise rating |
| `12` | Defense | `38` | Attack power |
| `13` | Dodge | `43` | Mana regen |
| `14` | Parry | `44` | Armor penetration |
| `15` | Block | `45` | Spell power |
| `16` | Hit (melee) | `48` | Block value |
| `17` | Crit (melee) | `46` | Health regen |
| `20` | Hit (ranged) | `47` | Spell penetration |
| `21` | Crit (ranged) | `49` | Mastery (unused 3.3.5) |

> 💡 **`Effect` values in full** (the `Effect[0..2]` column): `0` none, `1` **proc spell**
> (`EffectArg` = a `Spell.dbc` id, a chance-on-use/hit effect), `2` **damage** (`EffectArg` = a
> `SpellSchools` id: 0 physical, 1 holy, 2 fire, 3 nature, 4 frost, 5 shadow, 6 arcane), `3`
> **equip spell** (`EffectArg` = `Spell.dbc` id, applied while item is worn), `4` **resistance**
> (`EffectArg` = the same `SpellSchools` id), `5` **stat** (`EffectArg` = a stat id from the table
> above), `6` **totem**, `7` **use spell**, `8` **prismatic socket**. For gems/enchants you live in
> `5` (flat stats), `3` (on-equip aura), and `1` (procs).

Full DBC cheat-sheet (all four DBCs, side by side):
**[files/28-item-sets-gems-dbc-fields.txt](files/28-item-sets-gems-dbc-fields.txt)**.

### Five ways to deliver an enchant

| Delivery | How | Use when |
|---|---|---|
| **Gem** | `GemProperties.Enchant_Id` | socketable stat boost |
| **Socket bonus** | `item_template.socketBonus` | reward for matching gem colors |
| **Craft / enchant spell** | a `Spell.dbc` enchant spell referencing the id | a player-applied weapon/armor enchant (see [Professions](#24-professions)) |
| **Eluna at runtime** | `item:SetEnchantment(id, slot)` | event prizes, vote rewards, GM tools |
| **GM command** | `.additemset` / enchant commands | quick testing |

Runtime delivery + inspection script (apply, read, clear enchants live):
**[files/28-item-sets-gems-eluna-enchant.lua](files/28-item-sets-gems-eluna-enchant.lua)**.

### Enchantment slots (for Eluna / understanding the item)

| Slot | Constant | Holds |
|---|---|---|
| `0` | PERM_ENCHANTMENT_SLOT | the permanent weapon/armor enchant |
| `1` | TEMP_ENCHANTMENT_SLOT | temporary (sharpening stone, oil) |
| `2` | SOCK_ENCHANTMENT_SLOT | socket 1 / gem 1 |
| `3` | SOCK_ENCHANTMENT_SLOT_2 | socket 2 |
| `4` | SOCK_ENCHANTMENT_SLOT_3 | socket 3 |
| `5` | BONUS_ENCHANTMENT_SLOT | the socket bonus |
| `6` | PRISMATIC_ENCHANTMENT_SLOT | a player-added prismatic socket (belt buckle) |

> 💡 When you "socket a gem," the core writes the gem's `Enchant_Id` into the item's
> SOCK_ENCHANTMENT_SLOT (2/3/4). That's literally all socketing is — putting an enchant in a slot.
> Which is why `item:SetEnchantment(gemEnchantId, 2)` in Eluna is indistinguishable from a real gem.

---

## Part 5 — Meta gems & their requirements

Meta gems are the trickiest piece because their bonus is **conditional**. A meta gem fits only a
META socket (`socketColor = 1`), and its effect activates only if the item's *other* gems satisfy a
color rule (classic example: "requires more red gems than blue gems"). That rule lives in
`SpellItemEnchantmentCondition.dbc`, referenced by the meta enchant's `Condition_Id`.

### `SpellItemEnchantmentCondition.dbc` — the rule fields

| Field | What it is | Why / example |
|---|---|---|
| `ID` | condition id | referenced by `SpellItemEnchantment.Condition_Id` |
| `Lt_Operand_Type[5]` | left operand type per rule | usually "count of color group" |
| `Lt_Operand[5]` | left operand value | which color to count (red/yellow/blue group) |
| `Operator[5]` | comparison | `2` = ≥, `3` = >, `5` = =, etc. |
| `Rt_Operand_Type[5]` | right operand type | constant |
| `Rt_Operand[5]` | right operand value | the threshold count |
| `Logic[5]` | how the 5 rules combine | AND/OR chaining |

So "requires ≥1 red **AND** ≥1 blue" is two rules: count(red) ≥ 1, count(blue) ≥ 1, combined with
AND. When met, the core flips the meta enchant from grey/inactive to active in the tooltip.

Full meta-gem chain (item → GemProperties → enchant → condition):
**[files/28-item-sets-gems-meta-gem.sql](files/28-item-sets-gems-meta-gem.sql)**.

> ⚠️ Meta requirements are evaluated **client-side for the tooltip** and **server-side for the actual
> bonus**. If your `SpellItemEnchantmentCondition.dbc` differs between client and server, the player
> will see "active" but get no stats (or vice-versa). This is the #1 meta-gem bug — keep the DBCs in sync.

---

## Complete worked example — "Regalia of the Cheeky Bugger", start to finish

Everything above, wired together into **one** scenario you can run top to bottom. The goal: a
2-piece set (helm + shoulders) where the helm has a **red + yellow socket** and a **socket bonus**,
plus a custom **+20 Agility red gem** to slot into it. This is the canonical "I touched all four
systems in one item" build.

Pick a clean **custom id range** so nothing collides with real Blizzard data (the rule of thumb on
3.3.5a: keep `item_template.entry` ≥ ~60000, and put new DBC rows above the last real id in each
file — real WotLK `GemProperties` run to ~3000, `ItemSet` to ~1300, `SpellItemEnchantment` to ~3800):

| Thing | Id we'll use | Lives in |
|---|---|---|
| Helm / Shoulders / Gem items | `700010` / `700011` / `700012` | `item_template` (SQL) |
| ItemSet | `1500` | `ItemSet.dbc` |
| Gem stats enchant (+20 Agi) | `5000` | `SpellItemEnchantment.dbc` |
| Socket-bonus enchant (+8 crit) | `5001` | `SpellItemEnchantment.dbc` |
| GemProperties (red, → enchant 5000) | `4000` | `GemProperties.dbc` |
| Set bonus spell | a real/cloned "+crit" aura | `Spell.dbc` |

**Step 1 — SQL (world DB).** Create both set pieces and the gem. The helm carries
`socketColor_1 = 2` (red), `socketColor_2 = 4` (yellow), `socketBonus = 5001`; the gem is `class = 3`
with `GemProperties = 4000`. Full file: **[files/28-item-sets-gems-walkthrough.sql](files/28-item-sets-gems-walkthrough.sql)**.

**Step 2 — DBC: the two enchant rows** (WDBX Editor on `SpellItemEnchantment.dbc`):

```
Row 5000  (gem stats)              Row 5001  (socket bonus)
  Effect[0]          = 5  STAT       Effect[0]          = 5  STAT
  EffectPointsMin[0] = 20            EffectPointsMin[0] = 8
  EffectPointsMax[0] = 20            EffectPointsMax[0] = 8
  EffectArg[0]       = 3  Agility    EffectArg[0]       = 19 Crit rating
  Name_Lang[0] = "+20 Agility"       Name_Lang[0] = "+8 Critical Strike Rating"
  Charges = 0  (permanent)          Charges = 0
```

**Step 3 — DBC: `GemProperties.dbc` row 4000.** `Enchant_Id = 5000`, `Type = 2` (red),
`Maxcount_Inv = 0`, `Maxcount_Item = 0`. This is what turns item `700012` into a usable red gem.

**Step 4 — DBC: `ItemSet.dbc` row 1500.** `Name_Lang[0] = "Regalia of the Cheeky Bugger"`,
`ItemID[0] = 700010`, `ItemID[1] = 700011`, `SetSpellID[0] = <your +crit aura>`, `SetThreshold[0] = 2`.
The easiest `SetSpellID` is a **cloned existing tier "+crit" aura** so you don't have to author a
spell from scratch (see [Spells & Auras](#09-spells)).

**Step 5 — Ship every DBC to BOTH sides.** Copy `ItemSet.dbc`, `GemProperties.dbc`, and
`SpellItemEnchantment.dbc` into the server `dbc/` directory **and** into a client
`Data/patch-W.MPQ`. Skipping either side is the #1 reason this example "doesn't work" — see the
golden rule at the top and [Engine Setup](#01-engine) for MPQ packing.

**Step 6 — FULL worldserver restart.** Not `.reload`. DBCs are read once at startup. (The SQL in
Step 1 *would* pick up via `.reload item_template`, but the DBC edits force a restart anyway.)

**Step 7 — Test in-game** (a GM character):

```
.additem 700010        -- helm
.additem 700011        -- shoulders
.additem 700012 1      -- one red gem
```

Expected results, in order:
- Equip **helm + shoulders** → tooltip shows the green **"(2) Set: …"** line and the bonus aura
  appears in your buff bar (it drops the instant you remove a piece).
- Right-click the gem, click the helm's **red socket** → tooltip gains **"+20 Agility"** and your
  Agility goes up by 20 on the character sheet.
- Slot a **yellow** gem into the yellow socket → **"Socket Bonus: +8 Critical Strike Rating"** turns
  from grey to active and the crit applies. Leave it empty or use a blue gem → the bonus stays grey.

If any step misbehaves, jump to the troubleshooting table below — each symptom there maps to exactly
one of these seven steps.

---

## Bonus: random suffixes, "of the …" gear, and procs

The same `SpellItemEnchantment` machinery powers **random property** gear ("Cuirass *of the Bandit*").
Two related DBCs decide which random enchant rolls onto a dropped item:

| DBC / column | What it does | Why / example |
|---|---|---|
| `item_template.RandomProperty` | rolls an `ItemRandomProperties.dbc` entry on drop | fixed-color suffix like "of Power" |
| `item_template.RandomSuffix` | rolls an `ItemRandomSuffix.dbc` entry on drop | item-level-scaled suffix like "of the Bandit" |
| `ItemRandomProperties.dbc` | lists up to 5 `SpellItemEnchantment` ids | the actual stat bundle a roll grants |
| `ItemRandomSuffix.dbc` | enchant ids **+ allocation %** scaled by item level | how "of the X" suffixes scale with iLvl |

So if you understand `SpellItemEnchantment`, you also understand random gear — it's just the engine
rolling one of several enchant ids onto the item instead of you assigning one. Set **either**
`RandomProperty` **or** `RandomSuffix` on the item (not both), point it at a DBC entry whose enchant
list grants what you want, and every drop of that item rolls a flavor.

> 💡 **Procs are enchants too.** A "chance on hit to deal fire damage" weapon is a
> `SpellItemEnchantment` with `Effect = 1` (proc spell) and `EffectArg = <Spell.dbc id>`. Combine
> that with a gem, a socket bonus, or a random suffix and you have proc gems / proc suffixes — all
> from the one DBC you already learned.

---

## AzerothCore vs TrinityCore differences

The DBCs are identical (same client format), but a few practical things differ:

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| `item_template` socket columns | `socketColor_1/2/3`, `socketContent_1/2/3`, `socketBonus` | same column names |
| DBC directory | `data/dbc/` under the server data dir | `dbc/` next to the worldserver / `DataDir` |
| Eluna | a **module** (`mod-eluna`) you add | often bundled / a build flag |
| `.reload` | `.reload item_template` (DBCs need a restart) | same; DBCs need a restart |
| Set bonus aura application | handled by core on equip | handled by core on equip |
| Custom DBC patch loading | drop into the server `dbc/`; client via MPQ | drop into `DataDir/dbc/`; client via MPQ |
| `socketColor_*` / `socketBonus` / `GemProperties` columns | identical names | identical names |
| Web DB editor | **Keira3** has item_template socket fields + ItemSet helpers | no first-party web editor; use HeidiSQL/Keira3 fork |
| `.additemset <setid>` command | available; adds all member pieces at once | available; same syntax |
| `.additem <id> <count>` | identical | identical |
| Eluna `item:SetEnchantment(id, slot)` | via `mod-eluna` module | via bundled/built-in Eluna (same API) |
| `dbc/` location detail | `<acore>/data/dbc/` (the configured `DataDir`) | `<server>/dbc/` or whatever `DataDir` points at in `worldserver.conf` |

> 💡 **Bottom line for this topic:** the SQL columns, DBC formats, and GM commands are the **same**
> on AzerothCore and TrinityCore — the only real differences are *where the `dbc/` folder sits* (set
> by `DataDir` in the worldserver config) and *how Eluna is added* (module vs bundled). Your
> `ItemSet.dbc`/`GemProperties.dbc`/`SpellItemEnchantment.dbc` edits are 100% portable between cores.

> 💡 **DBCs are never hot-reloaded.** `.reload item_template` picks up SQL socket/gem-link changes,
> but any edit to `ItemSet.dbc`, `GemProperties.dbc`, `SpellItemEnchantment.dbc`, or
> `SpellItemEnchantmentCondition.dbc` requires a **full worldserver restart** (and re-shipping the
> client MPQ). Plan your DBC edits in batches to avoid restart churn.

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **WDBX Editor** | open/edit 3.3.5 DBCs (ItemSet, GemProperties, SpellItemEnchantment, Condition) with column headers | github.com/WowDevTools/WDBXEditor (and forks) |
| **DBC Editor (Ladislav / TaliisEdit)** | older but reliable DBC editor for WotLK | community modding repos |
| **MyDBCEditor** | lightweight DBC viewer/editor | WoW modding forums |
| **HeidiSQL / MySQL Workbench** | edit `item_template` sockets, `itemset`, `GemProperties` columns | heidisql.com / mysql.com |
| **MPQ Editor (Ladik's)** | pack edited DBCs into a client `patch-?.MPQ` | zezula.net |
| **WoW.tools / wowdev.wiki** | reference the exact DBC field layouts for build 12340 | wowdev.wiki/DB/SpellItemEnchantment etc. |
| **Keira3** | AzerothCore's web DB editor — has item_template fields incl. sockets | github.com/azerothcore/Keira3 |
| **Eluna (mod-eluna)** | runtime enchant/socket scripting (`SetEnchantment`) | github.com/azerothcore/mod-eluna |
| **Trinity/AzerothCore GM commands** | `.additem`, `.additemset`, `.reload`, enchant commands | built into the core |

> 💡 **Find the right ids fast:** in-game `.lookup itemset <name>`, `.lookup item <name>`, and
> `.lookup spell <name>` save you from guessing free ids and let you clone existing tier sets/gems
> as a starting point.

---

## Things to try

- **Clone a real tier set.** Look up an existing tier (e.g. a T7 set) in `ItemSet.dbc`, copy its
  `SetSpellID`/`SetThreshold` layout into a new row, and point your own items at it. Instant,
  battle-tested 2/4-piece bonuses with zero new spells.
- **A "matching is worth it" gear piece.** Give an item a red+yellow+blue socket layout and a juicy
  `socketBonus`. Make players choose between perfect-color matching for the bonus vs. raw best gems.
- **A custom proc gem.** Set the gem's enchant `Effect[0] = 1` (proc spell) with `EffectArg[0]` = a
  Spell.dbc id — e.g. "chance on hit to heal." Sockets aren't limited to flat stats.
- **An event-only set bonus with no DBC.** Use the Eluna approach: count equipped event-item ids on
  equip/unequip and apply an aura. Toggle the whole "set" on/off for a holiday without touching DBCs.
- **A vote-reward enchant.** From your [website](#31-website)/SOAP, call Eluna `SetEnchantment` to
  drop a custom permanent enchant on the player's weapon as a reward.
- **A meta gem with a twist requirement.** Author a `SpellItemEnchantmentCondition` like "requires ≥3
  yellow gems" to encourage a specific gemming style on your server.
- **A prismatic belt buckle.** Make a consumable whose spell adds a `PRISMATIC_ENCHANTMENT_SLOT`
  socket, mirroring Eternal Belt Buckle. Players gem the extra hole.

> ⚠️ **Test enchant amounts on a private realm first.** `SpellItemEnchantment` has no built-in cap —
> a typo of `EffectPointsMin = 2000` instead of `20` ships a game-breaking gem. See
> [Server Config & Rates](#30-server-config) for stat-scaling context and
> [Security](#33-security) for why server-authoritative reward scripts matter.

📸 *Screenshot slot: WDBX Editor open on a SpellItemEnchantment.dbc row showing Effect/EffectPointsMin/EffectArg columns → save as assets/shots/28-item-sets-gems-3.png*

---

## Troubleshooting — if it didn't work

Find your symptom, check the likely cause, apply the fix. Most failures here are one of two root
causes: a **DBC not shipped to both sides**, or a **DBC edit without a restart**.

| Symptom | Likely cause | Fix |
|---|---|---|
| Client **disconnects / crashes on login** or when inspecting the item | Server DBC has rows the client MPQ doesn't (count/format mismatch) | Re-pack the **exact same** DBC into `patch-W.MPQ`; the client and server files must be byte-identical row sets. See the golden rule + [Engine Setup](#01-engine). |
| Item tooltip is **blank where the set/gem/enchant name should be** | DBC row exists on server but not client (or `Name_Lang` empty) | Ship the DBC to the client MPQ; fill `Name_Lang[0]` — it is **not** auto-generated from stats. |
| **Set bonus never fires** even with enough pieces worn | `SetSpellID` points at a missing `Spell.dbc` id; or pieces don't all share the same `item_template.itemset`; or no restart after editing `ItemSet.dbc` | Confirm the bonus spell exists on both sides (`.lookup spell`); `SELECT entry,itemset FROM item_template WHERE itemset=1500;`; **restart worldserver**. |
| **Gem won't drop into the socket** | `GemProperties.Type` color ≠ socket `socketColor`; or gem item isn't `class = 3`; or `GemProperties` id on the item points at a non-existent DBC row | Match colors (red gem `Type=2` → red socket `socketColor=2`); set `class=3`; verify the `GemProperties.dbc` row id exists. |
| **Socket renders as missing / no colored hole on item** | `socketContent_n = 0` while `socketColor_n` is set | Set `socketContent_n = 1` for every real socket. |
| **Socket bonus stays grey** after gemming | At least one socket holds a non-matching (or no) gem — the bonus needs **every** socket color-matched | Fill all sockets with matching/superset colors (a prismatic or dual-color gem also counts). |
| **Meta gem stays grey** / gives no stats | `Condition_Id` rule not satisfied, or `SpellItemEnchantmentCondition.dbc` differs client↔server | Meet the color rule (e.g. ≥1 red + ≥1 blue elsewhere); ship the Condition DBC to **both** sides identically. |
| Gem **shows active but grants no stats** (or vice-versa) | Server `SpellItemEnchantment.dbc` differs from client's | Re-copy the same enchant DBC to both `dbc/` and the MPQ; restart. |
| **Enchant amount is wrong / absurd** | `EffectPointsMin/Max` typo, or min≠max giving a random roll | Set `EffectPointsMin = EffectPointsMax` for a flat value; double-check the number. |
| **`socketColor_1` column rejected** by the SQL | Schema/core column-name difference or old fork | `DESCRIBE item_template;` and use the exact column the schema reports. |
| Eluna `SetEnchantment` does nothing | Wrong slot, or you didn't `SaveToDB`/relog, or the enchant id doesn't exist in the DBC | Use slot `0` perm / `2-4` sockets; the enchant id must be a real `SpellItemEnchantment.dbc` row; see the [Eluna](#05-lua) script. |
| Set/gem works on **your** char but not players | You only restarted, players have stale client MPQ | Players must download the updated `patch-W.MPQ` too — it's a **client** file. See [Packaging](#18-packaging). |

---

## Common mistakes & gotchas

- **`.reload` does NOT reload DBCs.** `.reload item_template` picks up SQL socket/gem-link/`itemset`
  changes only. *Any* edit to `ItemSet.dbc`, `GemProperties.dbc`, `SpellItemEnchantment.dbc`, or
  `SpellItemEnchantmentCondition.dbc` needs a **full worldserver restart**. Batch your DBC edits.
- **Client AND server both need the DBC.** Server-only = stats apply but blank tooltip / possible
  disconnect. Client-only = pretty tooltip, zero effect. Always ship both, every time.
- **`socketContent` must be `1`, not `0`.** A socket with `socketColor` set but `socketContent = 0`
  silently doesn't render.
- **Bitmask vs single value.** `socketColor` / `GemProperties.Type` are **bitmask** color ids
  (`2`/`4`/`8`), so an orange gem is `2|4 = 6` and a prismatic is `14`. They are *not* sequential
  enum values — a value of `3` is not "yellow," it's "red+(bit2)". Use the table, not arithmetic
  intuition.
- **`subclass` ≠ `Type`.** The gem's `item_template.subclass` is cosmetic grouping; the matching
  logic uses `GemProperties.Type`. Keep them consistent but know which one does the work.
- **`EffectPointsMin` vs `Max`.** Equal = flat value. Different = a *random* roll between them every
  time the enchant is applied — almost never what you want for a gem.
- **Custom id ranges.** Put new `item_template.entry` in your reserved range (≥ ~60000) and new DBC
  rows **above** the last real id in each file. Overwriting a real `SpellItemEnchantment`/`ItemSet`
  row breaks live items and Blizzard tier sets.
- **`Name_Lang` is hand-written.** Enchant/set tooltips do not derive text from the stats. Forget it
  and the line is blank.
- **`Charges = 0` for permanent.** A non-zero `Charges` makes the enchant a consumable that wears off
  after N uses (sharpening-stone behavior). Gems and on-equip enchants want `0`.
- **Set bonus = a spell, full stop.** There is no "set stat" field. If you want "+2% damage at 4
  pieces" you need a `Spell.dbc` aura that does that, referenced by `SetSpellID`.
- **Prismatic sockets aren't a column.** Belt-buckle/blacksmith extra sockets are added at runtime via
  the `PRISMATIC_ENCHANTMENT_SLOT` (slot 6), not baked into `socketColor_*`.

---

## FAQ

**Q: Do I really have to restart the whole server for one gem stat change?**
Yes, for the **DBC** part. The core reads every DBC once at startup and never re-reads them. The SQL
side (`socketColor`, `GemProperties` link, `itemset`) reloads with `.reload item_template`, but the
enchant value lives in `SpellItemEnchantment.dbc`, so changing "+20" to "+25" is a restart. Batch DBC
edits to avoid restart churn. (See the AC vs TC note — this is true on **both** cores.)

**Q: Can I make a set bonus without editing any DBC at all?**
Yes — use [Eluna](#05-lua). On `PLAYER_EVENT_ON_EQUIP`/unequip, count how many of your item ids the
player wears and `player:AddAura(spellId)` / `player:RemoveAura(spellId)`. You lose the native green
"(2) Set:" tooltip header, but it's zero DBC work and fully scriptable — ideal for holiday/event gear.

**Q: My gem applies +20 Agility but the character sheet doesn't move. Why?**
Either the `SpellItemEnchantment.dbc` row differs between client and server (client shows the
tooltip, server grants nothing), or `EffectArg` isn't a valid stat id. Confirm `Effect[0]=5`,
`EffectArg[0]=3` (Agility), and that the **same** DBC is on both sides, then restart.

**Q: How do I let players add a gem socket to an item like the Eternal Belt Buckle?**
Make a spell (cast by a consumable) whose enchant uses `Effect = 8` (prismatic socket), which writes
into the item's `PRISMATIC_ENCHANTMENT_SLOT` (slot 6). That adds a runtime prismatic hole accepting
any gem. It is *not* a `socketColor_*` column — don't bake it into the base item.

**Q: What's the difference between `RandomProperty` and `RandomSuffix` — can I use both?**
`RandomProperty` rolls a fixed-stat suffix from `ItemRandomProperties.dbc` (e.g. "of Power");
`RandomSuffix` rolls an item-level-**scaled** suffix from `ItemRandomSuffix.dbc` (e.g. "of the
Bandit"). Set **one or the other**, never both — both populated produces undefined/duplicate rolls.

**Q: Can a single gem grant a proc instead of flat stats?**
Yes. In its `SpellItemEnchantment` row set `Effect[0] = 1` (proc spell) and
`EffectArg[0] = <Spell.dbc id>` of the proc (e.g. "chance on hit to heal"). The gem socket machinery
doesn't care whether the enchant is a stat, an on-equip aura, or a proc.

**Q: I cloned a real tier set's spell but the bonus is too strong/weak. Where do I tune it?**
The numbers live in the `Spell.dbc` aura, not in `ItemSet.dbc`. `ItemSet.dbc` only says *which* spell
fires at *which* piece count. Edit (or clone-and-edit) the spell itself — see [Spells &
Auras](#09-spells) — and remember it's a DBC, so restart after.

---

## ✅ Your checklist

- [ ] Created set pieces in `item_template`, all sharing one `itemset` id
- [ ] `ItemSet.dbc` row authored: `Name_Lang`, `ItemID[]`, `SetSpellID[]` + `SetThreshold[]`
- [ ] Bonus spells exist in `Spell.dbc` on **both** client and server
- [ ] Socketed item set up: `socketColor_1/2/3`, `socketContent_*`, and a real `socketBonus` enchant id
- [ ] Gem item created (`class = 3`, `GemProperties` set) with matching `GemProperties.Type` color
- [ ] `GemProperties.dbc` row points at a `SpellItemEnchantment.dbc` row that grants the stats
- [ ] Enchant rows have correct `Effect`/`EffectPointsMin`/`EffectArg` **and a `Name_Lang`**
- [ ] Meta gem (if any) has a `Condition_Id` → `SpellItemEnchantmentCondition.dbc` rule
- [ ] **Every DBC shipped to client (MPQ) AND server (dbc/)**, worldserver restarted
- [ ] Tested in-game: set header shows, gems socket, socket bonus + meta both activate

---

## ✅ You learned

- **Item sets** (`ItemSet.dbc` + `item_template.itemset`) with **spell-based** bonuses at piece
  thresholds, and the full field map for the set DBC.
- **Sockets** — the `socketColor_*` bitmask colors, `socketContent`, and the matching `socketBonus`.
- **Gems** — `class = 3` items wired through `GemProperties.dbc` (color + `Enchant_Id`).
- **Enchantments** — the central `SpellItemEnchantment.dbc`: every field, the stat-id table, the
  enchant slots, and **five ways to deliver** an enchant (gem, socket bonus, craft spell, Eluna, GM).
- **Meta gems** and their `SpellItemEnchantmentCondition.dbc` activation rules.
- The **AzerothCore vs TrinityCore** practical differences, the real **tool list**, concrete
  **experiments**, and the pitfalls that cause blank tooltips and dead bonuses.

Next: [Custom Currencies & Economy](#29-currencies) — give players something to *spend* on all this gear.
