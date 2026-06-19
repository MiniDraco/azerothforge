<!-- pass2-complete -->
# Vendors, Trainers & Loot

A world without commerce and reward is a museum. This lesson turns ordinary creatures into **shops**, **spell
trainers**, and **loot piñatas** — the three systems that make your content feel like a game instead of a
diorama. It's almost all pure SQL, so the iteration loop is brutally fast: edit a table, `.reload`, right-click
the NPC, see the result. This is the *complete* reference — every column of every table, what it does, why it
matters, and worked examples you can paste and run.

![How an NPC becomes a vendor, trainer, or loot pinata: creature_template's npcflag, trainer_type and lootid columns branch out to npc_vendor (with ExtendedCost into ItemExtendedCost.dbc), the trainer/trainer_spell tables, and creature_loot_template (which can pull in shared reference_loot_template tables)](assets/07-vendors-loot.svg)

> **The one idea behind it all:** a creature is just a row in `creature_template`. Three columns on that row
> are *switches* — `npcflag` (what menus it offers), `trainer_type`, and `lootid` (what it drops). Each switch
> points at a small satellite table that holds the details. Learn the switch + its table and the whole system
> opens up. Read [Custom Item](#03-item) and [Custom Creature](#04-creature) first — we reuse the Blade
> (entry `90000`) and the Dire Wolf (entry `900100`) built there.

**What you'll build:** a vendor that sells gold *and* token-priced gear, a class+profession trainer, and a
mob with a realistic loot table (always-drops, rare drops, a one-of-N group, quest items, plus pickpocket and
skinning loot). Then chests and lockboxes.
**What you need:** a dev server from [Engine Setup](#01-engine). DBC/ExtendedCost work also needs WDBX Editor
+ an MPQ patch.
**Time:** ~10 minutes for the SQL wins; longer if you add a custom ExtendedCost (needs a client patch).

⬇ Example SQL to follow along: [07-vendors-loot-example.sql](files/07-vendors-loot-example.sql)

> 💡 Test everything on your **dev server**. The reloads you'll lean on:
> `.reload npc_vendor` · `.reload trainer` (AzerothCore) / `.reload trainer_spell` (TrinityCore) ·
> `.reload creature_loot_template` · `.reload reference_loot_template`. **ExtendedCost / any `.dbc` change
> needs a client-side MPQ patch and a game restart** — it can't be reloaded.

> 📸 *Screenshot slot: a right-clicked NPC showing the vendor buy window with a token-priced item → save as assets/shots/07-vendors-loot-vendor-window.png*

---

## The npcflag switch — what an NPC can do

`creature_template.npcflag` is a **bitmask**: each ability is a power-of-two number, and you **add them
together** to combine. A creature with `npcflag = 129` is both a gossip menu (1) *and* a vendor (128). This
one column decides which right-click options appear. Here is the full list for 3.3.5:

| Value | Flag | What it does | Why / example |
|---|---|---|---|
| `0` | none | plain mob, no menu | most hostile creatures |
| `1` | GOSSIP | shows a gossip menu first | wrap any service so right-click opens a menu, not the raw window |
| `2` | QUESTGIVER | offers/turns in quests | links to `creature_queststarter`/`creature_questender` ([Story & Quests](#06-story)) |
| `16` | TRAINER | teaches spells/skills | the trainer system below; pair with `trainer_type` |
| `32` | TRAINER_CLASS | class-only trainer | restricts to the matching class (set on top of 16) |
| `64` | TRAINER_PROFESSION | profession trainer | tradeskill trainers ([Professions](#24-professions)) |
| `128` | VENDOR | sells items | reads `npc_vendor`; the shop window |
| `256` | VENDOR_AMMO | sells ammo | arrows/bullets shown in the ammo tab |
| `512` | VENDOR_FOOD | sells food | food/drink category in the buy window |
| `1024` | VENDOR_POISON | sells poisons | rogue poison vendors |
| `2048` | VENDOR_REAGENT | sells reagents | class reagent vendors |
| `4096` | REPAIR | repairs gear | the anvil/repair button in the vendor window |
| `8192` | FLIGHTMASTER | taxi node | needs a `taxi_node` + path data |
| `16384` | SPIRITHEALER | resurrects at graveyard | the angel NPCs |
| `32768` | SPIRITGUIDE | battleground spirit guide | PvP res ([PvP](#26-pvp)) |
| `65536` | INNKEEPER | sets your hearth + bind | the "Make this your home" option |
| `131072` | BANKER | opens the bank | personal bank access |
| `262144` | PETITIONER | guild/arena charter | sells charters |
| `524288` | TABARDDESIGNER | guild tabard vendor | guild master NPCs |
| `1048576` | BATTLEMASTER | queues for battlegrounds | BG entry |
| `2097152` | AUCTIONEER | opens the auction house | AH access |
| `4194304` | STABLEMASTER | hunter pet stables | pet storage |
| `8388608` | GUILD_BANKER | opens the guild bank | guild bank access |
| `16777216` | SPELLCLICK | "click to cast" interactions | vehicles/scripted clicks ([Transports & Vehicles](#25-transports-vehicles)) |
| `33554432` | PLAYER_VEHICLE | mountable vehicle | vehicle seats |

```sql
-- Make NPC 900200 a gossip + vendor + repair NPC: 1 + 128 + 4096 = 4225
UPDATE creature_template SET npcflag = 4225 WHERE entry = 900200;
```

> 💡 **Always add `1` (gossip)** to a vendor/trainer if you want a *menu* to appear first (so you can also
> attach quests or flavor text). Without gossip, right-click jumps straight into the shop/training window.

> ⚠️ Combine by **adding, never overwriting** unless you mean to. Setting `npcflag = 128` on a quest NPC
> silently *removes* its questgiver flag. Compute the full sum you want.

---

## Vendors — the `npc_vendor` table

Flag the creature `128` (VENDOR), then list its stock in `npc_vendor`. Every row is one item the shop sells.

| Column | What it does | Why / example |
|---|---|---|
| `entry` | the vendor creature's `creature_template.entry` | which NPC sells this |
| `slot` | display order in the buy window (0,1,2…) | controls the on-screen layout; keep them unique per vendor |
| `item` | the `item_template.entry` being sold | the actual item; `90000` = our custom Blade |
| `maxcount` | stock limit: `0` = unlimited | `0` for staples; `>0` for limited/rotating stock |
| `incrtime` | seconds to restock **one** unit (only if `maxcount > 0`) | `3600` = +1 in stock every hour |
| `ExtendedCost` | row in `ItemExtendedCost.dbc`: pay with honor/arena/tokens; `0` = plain gold | the key to PvP/badge vendors |
| `type` | what kind of inventory: `1` = item (default), `2` = currency | `2` only for currency-token vendors ([Currencies](#29-currencies)) |
| `VerifiedBuild` | sniff/build tag, purely informational | leave `0` or `12340` for custom rows; never affects behavior |
| `BonusListIDs`/`PlayerConditionID`/`IgnoreFiltering` | mostly later-expansion; leave default on 3.3.5 | rarely used here |

> 💡 **Gold price is not on this table.** The buy price is the item's `item_template.BuyPrice`; the sell-back
> value is `SellPrice`. Set both on the *item* ([Custom Item](#03-item)). `incrtime` is ignored when
> `maxcount = 0`, so leave it `0` for unlimited staples.

```sql
UPDATE creature_template SET npcflag = 129 WHERE entry = 900200;   -- gossip + vendor

DELETE FROM npc_vendor WHERE entry = 900200;
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost) VALUES
  (900200, 0, 90000, 0,    0,    0),    -- our Blade, unlimited, plain gold
  (900200, 1, 6948,  0,    0,    0),    -- Hearthstone, unlimited
  (900200, 2, 4500,  5,    3600, 0),    -- limited: 5 stock, +1 every hour
  (900200, 3, 90000, 0,    0,    367);  -- the Blade again, but for ExtendedCost 367
```

The **gold price** is *not* in `npc_vendor` — it comes from the item's `BuyPrice` (and sell value from
`SellPrice`) in `item_template`. To make something free or cheap, edit the item, not the vendor row.

> ⚠️ Items with `ExtendedCost` set but a non-zero `BuyPrice` will charge **both** the token cost *and* the
> gold. For pure token gear, set the item's `BuyPrice = 0`.

### ExtendedCost — paying with honor, arena points & tokens

`ExtendedCost` makes a vendor charge **non-gold currency**: honor, arena points, or up to five item "tokens"
(emblems, marks, justice points). The value is an **ID into `ItemExtendedCost.dbc`** — a *client-side* file.
Stock 3.3.5 already ships hundreds of rows (all the WotLK PvP/badge gear), so you can reference an existing
one for free. A **custom** cost means adding a row to the `.dbc` in WDBX Editor, packing it into your MPQ
([Texture/MPQ basics](#02-texture)), and restarting the client.

Columns of an `ItemExtendedCost.dbc` row:

| Column | What it does |
|---|---|
| `ID` | the number you put in `npc_vendor.ExtendedCost` |
| `HonorPoints` | honor charged |
| `ArenaPoints` | arena points charged |
| `RequiredArenaSlot` | arena bracket gate (rarely used at 3.3.5) |
| `RequiredItem[1..5]` | up to 5 token item entries required |
| `RequiredItemCount[1..5]` | how many of each token |
| `RequiredPersonalArenaRating` | min arena rating to buy |
| `ItemPurchaseGroup` | grouping for shared-purchase logic |

**Example** — custom row `367`: *1000 honor + 5× Emblem of Frost (item 47241)*:
`ID=367, HonorPoints=1000, RequiredItem1=47241, RequiredItemCount1=5`. Then any `npc_vendor` row with
`ExtendedCost = 367` charges exactly that. To find an existing stock cost instead, open `ItemExtendedCost.dbc`
and read off an ID that matches what you want.

> 💡 Honor/arena currencies on 3.3.5 are the player's actual honor/arena fields. Item tokens (emblems) are
> normal items in the bag, so they also work in trade/AH. For brand-new currencies see [Currencies](#29-currencies).

---

## Trainers — `trainer`, `trainer_spell` & `creature_default_trainer`

Flag the creature `16` (TRAINER), set `trainer_type`, then build a trainer **list** and link the NPC to it.
Modern **AzerothCore and TrinityCore** both use the three-table system below; **older TrinityCore** used a
single flat `npc_trainer` table (covered at the end).

`creature_template.trainer_type` says what *kind* of trainer it is:

| `trainer_type` | Meaning |
|---|---|
| `0` | class spells (the default for ability trainers) |
| `1` | mounts |
| `2` | tradeskills / professions |
| `3` | pets (hunter pet trainers) |

**Three tables, one chain:**

1. **`trainer`** — the trainer "header" (one row per training list).

| Column | What it does |
|---|---|
| `Id` | the trainer-list id you'll reference |
| `Type` | matches `trainer_type` (0 class / 1 mount / 2 tradeskill / 3 pet) |
| `Requirement` | class/skill requirement id (0 = none) |
| `Greeting` | the text shown at the top of the train window (`$C` = class, `$N` = name) |

2. **`trainer_spell`** — one row per spell taught.

| Column | What it does | Why / example |
|---|---|---|
| `TrainerId` | which `trainer.Id` this belongs to | groups spells under a trainer |
| `SpellId` | the spell to teach (`Spell.dbc` id) | `133` = Fireball rank 1 |
| `MoneyCost` | cost in **copper** (100 = 1 silver) | `100` = 1s; `0` = free |
| `ReqSkillLine` | required skill (e.g. `164` Blacksmithing) to learn | gate profession recipes |
| `ReqSkillRank` | required points in that skill | `50` = need BS skill 50+ |
| `ReqLevel` | minimum character level | `5` = level 5+ |
| `ReqAbility1/2/3` | prerequisite spells the player must already know | learn rank 2 only after rank 1 |

3. **`creature_default_trainer`** — links a creature to a `trainer.Id`.

| Column | What it does |
|---|---|
| `CreatureId` | the NPC's `creature_template.entry` |
| `TrainerId` | which `trainer.Id` it offers |

```sql
UPDATE creature_template SET npcflag = 17, trainer_type = 0 WHERE entry = 900201; -- gossip+trainer

INSERT INTO trainer (Id, Type, Greeting) VALUES (90021, 0, 'What would you learn, $C?');

INSERT INTO trainer_spell (TrainerId, SpellId, MoneyCost, ReqSkillLine, ReqSkillRank, ReqLevel) VALUES
  (90021, 133,  100,   0,   0, 1),   -- Fireball R1: 1 silver, level 1
  (90021, 145,  500,   0,   0, 4),   -- Fireball R2: 5 silver, level 4
  (90021, 2018, 100, 164,  50, 5);   -- Blacksmithing: needs BS skill 50+

INSERT INTO creature_default_trainer (CreatureId, TrainerId) VALUES (900201, 90021);
```

> ⚠️ **`MoneyCost` is in copper**, not silver/gold. `100` = 1 silver, `10000` = 1 gold. A "5000g" recipe is
> `50000000`. Off-by-100 here is the #1 trainer mistake.

> 💡 **Old TrinityCore (`npc_trainer`)** uses one flat table:
> `INSERT INTO npc_trainer (entry, spell, money, reqskill, reqskillvalue, reqlevel) VALUES (900201,133,100,0,0,1);`
> If your core has a `npc_trainer` table and *no* `trainer`/`trainer_spell`, use that shape instead. See the
> [AzerothCore trainer wiki](https://www.azerothcore.org/wiki/trainer).

> 📸 *Screenshot slot: the trainer window listing learnable spells with costs and a greyed-out level-gated rank → save as assets/shots/07-vendors-loot-trainer-window.png*

---

## Loot — `creature_template.lootid` → `creature_loot_template`

Point the creature at a loot table via `creature_template.lootid`, then fill that table. By convention people
set `lootid = entry` (same number) so it's easy to track, but it can be any number — and **many creatures can
share one `lootid`** (all wolves drop the same table). The columns are identical across *every* loot table in
the game (creature, gameobject, item, pickpocket, skinning, reference), so learn them once:

| Column | What it does | Why / example |
|---|---|---|
| `entry` | the loot-table id (matches `lootid`) | which table this row belongs to |
| `item` | the `item_template.entry` to drop; **`0` if this is a Reference** | the actual loot |
| `Reference` | pull in a `reference_loot_template` id (set `item = 0`) | reuse a shared drop list |
| `Chance` | drop chance **percent** (0–100, decimals OK). In a group, `0` = "share leftover equally" | `15` = 15%; `0.5` = half a percent |
| `QuestRequired` | `1` = only players **on the matching quest** see/roll it | quest-item drops |
| `LootMode` | bitmask for difficulty/mode (normal=1, heroic, etc.) | swap drops by dungeon difficulty ([Dungeons & Bosses](#12-dungeons-bosses)) |
| `GroupId` | items sharing a `GroupId > 0` roll **against each other** (one-of-N) | "drops exactly one of these tokens" |
| `MinCount` | minimum quantity dropped | `1` |
| `MaxCount` | maximum quantity (random between min/max) | `3` = drops 1–3 |

```sql
UPDATE creature_template SET lootid = 900100 WHERE entry = 900100;

DELETE FROM creature_loot_template WHERE entry = 900100;
INSERT INTO creature_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (900100, 33820, 0, 100, 0, 1, 0, 1, 3),   -- ALWAYS drops 1-3 tradegoods
  (900100, 90000, 0, 15,  0, 1, 0, 1, 1),   -- 15% chance: our custom Blade
  (900100, 44663, 0, 100, 1, 1, 0, 1, 1);   -- quest item: only quest-havers see it
```

### GroupId mechanics — "drop exactly one of these"

`GroupId = 0` (the default) means every row rolls **independently** — each could drop, none, or all. A
`GroupId > 0` makes all rows with that same id form a **set that drops exactly one** (a single roll picks a
winner). This is how token/trinket drops work ("you get *one* of the three tier tokens").

Inside a group:
- A row's `Chance` is its weight relative to the others in the group.
- A row with `Chance = 0` **shares whatever percentage is left over**, split equally among all `0`-chance rows
  in the group. So `40 / 40 / 0` means 40%, 40%, and 20% (the leftover).
- If the group's listed chances sum to **less than 100**, there's a chance the group drops **nothing**.

```sql
-- One-of-N group: exactly one of these three can drop
INSERT INTO creature_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (900100, 40207, 0, 40, 0, 1, 1, 1, 1),  -- 40% -> ring
  (900100, 40256, 0, 40, 0, 1, 1, 1, 1),  -- 40% -> cloak
  (900100, 40346, 0, 0,  0, 1, 1, 1, 1);  -- 20% (leftover) -> gem
```

> 💡 **Quest items:** set `QuestRequired = 1` *and* make sure the item is the quest's required item. Only
> players actively on that quest will see and roll it — everyone else gets nothing from that row. This is how
> "collect 10 X" mobs work without flooding non-questers.

### LootMode bitmask values

`LootMode` is itself a bitmask deciding **which difficulties** a loot row is active in. Normal-only content
uses `1` (the default you'll set 99% of the time). For dungeon/raid bosses that drop different loot per
difficulty, OR the bits together:

| `LootMode` | Difficulty | Why / example |
|---|---|---|
| `1` | Normal / 10-man normal | the default — use this for ordinary creatures |
| `2` | Heroic / 25-man normal | a heroic-only drop ([Dungeons & Bosses](#12-dungeons-bosses)) |
| `4` | 10-man Heroic | ICC-style 10H-specific loot |
| `8` | 25-man Heroic | 25H-specific loot |
| `3` (`1+2`) | Normal **and** Heroic | one row that drops in both modes |

> ⚠️ A row with `LootMode = 2` will **never** drop on a normal-mode creature. If your boss loot "isn't
> dropping," confirm `LootMode` includes the bit for the difficulty you're actually testing in (`1` for a
> plain world mob).

---

## Reference loot — shared tables with `reference_loot_template`

When dozens of NPCs should share a drop list (all Northrend humanoids drop cloth + a junk pool), don't copy
the rows into each one — make a **reference table** once and point at it. Same columns; you reference it by
putting its id in the `Reference` column and `item = 0`.

```sql
-- the shared table (id 34277)
DELETE FROM reference_loot_template WHERE entry = 34277;
INSERT INTO reference_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (34277, 21877, 0, 25, 0, 1, 0, 1, 2),   -- Netherweave Cloth
  (34277, 23572, 0, 5,  0, 1, 0, 1, 1);   -- Primal Nether

-- any creature pulls it in with item=0, Reference=34277
INSERT INTO creature_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (900100, 0, 34277, 100, 0, 1, 0, 1, 1);
```

The `Chance` on the *referencing* row is the chance the **whole reference table is rolled** at all; `MinCount`/
`MaxCount` on it can multiply how many times the reference is processed. Edit the shared table once and every
NPC that points at it updates — the loot equivalent of a function.

---

## Pickpocket & skinning loot

Rogues pickpocket and skinners skin — each has its own loot id on `creature_template` and its own table (same
columns again):

| `creature_template` column | Table it points to | Who triggers it |
|---|---|---|
| `pickpocketloot` | `pickpocketing_loot_template` | rogues using Pick Pocket |
| `skinloot` (AC) / `SkinLootId` (some TC) | `skinning_loot_template` | skinners on a skinnable corpse |

A creature is **skinnable** when its `creature_template.CreatureType` is Beast (or it has the skinnable flag)
and it has a `skinloot`. Mining/herbing nodes use **gameobjects**, not this.

```sql
UPDATE creature_template
  SET pickpocketloot = 900100, skinloot = 900101
  WHERE entry = 900100;

DELETE FROM pickpocketing_loot_template WHERE entry = 900100;
INSERT INTO pickpocketing_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (900100, 4304, 0, 80, 0, 1, 0, 1, 5);   -- 80%: 1-5 Thick Leather

DELETE FROM skinning_loot_template WHERE entry = 900101;
INSERT INTO skinning_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (900101, 33568, 0, 90, 0, 1, 0, 1, 4);  -- 90%: 1-4 Borean Leather
```

---

## GameObject loot (chests) & item loot (lockboxes)

Two more tables, identical columns, different trigger:

- **`gameobject_loot_template`** — what a lootable gameobject (chest, ore vein, herb) contains. A chest's
  `gameobject_template` is **type 3** and stores its loot id in **`data1`**; fill `gameobject_loot_template`
  with `entry` = that id. (More on placing gameobjects in [GameObjects](#11-gameobjects).)
- **`item_loot_template`** — what an **openable item** (lockbox, container, "right-click to open" bag) yields.
  The item's `item_template.lockid` points at a `Lock.dbc` row (lockpicking/key requirement); the contents
  come from `item_loot_template` keyed by the **item entry**.

```sql
-- a chest's contents (gameobject_template.data1 = 900300)
DELETE FROM gameobject_loot_template WHERE entry = 900300;
INSERT INTO gameobject_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (900300, 90000, 0, 100, 0, 1, 0, 1, 1),   -- chest always has our Blade
  (900300, 0,  34277, 100, 0, 1, 0, 1, 1);  -- + the shared reference table

-- a lockbox: opening item 90000 gives 2-4 cloth
DELETE FROM item_loot_template WHERE entry = 90000;
INSERT INTO item_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount) VALUES
  (90000, 21877, 0, 100, 0, 1, 0, 2, 4);
```

> ⚠️ For a lockbox to actually *open*, the item needs a valid `lockid` (a `Lock.dbc` row) and the right
> `Flags`/class so the client shows a "right-click to open" option. A loot table alone won't make a normal
> item openable.

---

## Full worked example: "The Sentinel Quartermaster"

Everything above as **one coherent loop a player can actually run**: a mob drops a token, an NPC sells gear
for that token. We reuse the Dire Wolf (`900100`) and Blade (`90000`) from [Custom Creature](#04-creature) /
[Custom Item](#03-item), and add a brand-new Quartermaster NPC `900250`. Goal: *kill 5 wolves → loot 5 War
Tokens → buy the Blade for 5 tokens, no gold.*

⬇ The complete script: [07-vendors-loot-quartermaster.sql](files/07-vendors-loot-quartermaster.sql)

**Step 1 — make the currency.** A token is just a normal item. Make it soulbound (`bonding = 1`) so it can't
be traded, with zero buy/sell price so it's worthless as gold:

```sql
DELETE FROM item_template WHERE entry = 90050;
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, BuyPrice, SellPrice,
   stackable, MaxCount, bonding, VerifiedBuild)
VALUES
  (90050, 12, 0, 'Sentinel War Token', 6149, 4, 0, 0, 1000, 0, 1, 12340);
-- class 12 = Quest/token; Quality 4 = epic; stacks to 1000.
```

**Step 2 — make the wolf drop it 100% of the time.**

```sql
UPDATE creature_template SET lootid = 900100 WHERE entry = 900100;
DELETE FROM creature_loot_template WHERE entry = 900100 AND item = 90050;
INSERT INTO creature_loot_template
  (entry, item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount)
VALUES (900100, 90050, 0, 100, 0, 1, 0, 1, 1);
```

**Step 3 — zero the Blade's gold price** so the token cost isn't *doubled* (ExtendedCost + BuyPrice charges
both):

```sql
UPDATE item_template SET BuyPrice = 0 WHERE entry = 90000;
```

**Step 4 — define the token price (ExtendedCost).** "5 of our custom token" isn't a stock cost, so add row
`9001` to `ItemExtendedCost.dbc` in WDBX Editor — `ID=9001, RequiredItem1=90050, RequiredItemCount1=5` — then
pack it into your MPQ ([Texture/MPQ basics](#02-texture)) **and** drop the same `.dbc` into the server's
`data/dbc` folder (the server validates ExtendedCost too — see gotchas). If you'd rather avoid a client patch
entirely, reference a **stock** emblem cost id instead and skip this step.

**Step 5 — flag the Quartermaster and stock him.** `npcflag = 1 + 128 + 4096 = 4225` (gossip + vendor +
repair):

```sql
UPDATE creature_template SET npcflag = 4225 WHERE entry = 900250;
DELETE FROM npc_vendor WHERE entry = 900250;
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost) VALUES
  (900250, 0, 90000, 0, 0, 9001),   -- Blade for 5 War Tokens
  (900250, 1, 6948,  0, 0, 0),      -- Hearthstone, plain gold
  (900250, 2, 4500,  3, 7200, 0);   -- limited: 3 stock, +1 every 2h
```

**Step 6 — apply it.** `.reload creature_template` · `.reload npc_vendor` ·
`.reload creature_loot_template`. The `.dbc` from Step 4 needs a **client restart** (and a server restart if
the server didn't already have that ExtendedCost row).

**Expected in-game result:**

1. Loot a killed wolf → a purple **Sentinel War Token** drops every time.
2. Kill 5 wolves → 5 tokens stack in one bag slot.
3. Right-click the Quartermaster → a **gossip menu** opens first (because of flag `1`).
4. Choose *Browse goods* → the buy window shows the Blade with a **token icon reading 5**, the Hearthstone
   for gold, and a limited-stock item with a quantity counter.
5. Buy the Blade → 5 tokens vanish, **no gold is charged**, the Blade lands in your bag.
6. The **repair (anvil) button** is present because of flag `4096`.

If any step misbehaves, run the [diagnostic queries](files/07-vendors-loot-diagnostics.sql) and check the
troubleshooting table below.

---

## Verifying & common mistakes

- **Reload, don't restart**, for table edits: `.reload npc_vendor`, `.reload trainer`,
  `.reload creature_loot_template`, `.reload reference_loot_template`. DBC/ExtendedCost changes need a client
  patch + restart.
- **Prices wrong?** Gold comes from the *item's* `BuyPrice`; trainer cost is in *copper*; token cost lives in
  `ItemExtendedCost.dbc`.

⬇ Copy-paste verification queries: [07-vendors-loot-diagnostics.sql](files/07-vendors-loot-diagnostics.sql)

### Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Right-click opens nothing / no shop tab | `npcflag` doesn't include `128`, or you overwrote it with another flag | `SELECT npcflag & 128 …` — if `0`, set the full sum (e.g. `129` for gossip+vendor), then `.reload creature_template` |
| Shop window is empty | No `npc_vendor` rows for that `entry`, or you reloaded the wrong table | `SELECT * FROM npc_vendor WHERE entry=…`; run `.reload npc_vendor` (not `.reload creature_template`) |
| An item is missing from the shop list | That `item` entry doesn't exist in `item_template` (invalid rows are silently skipped) | Join `npc_vendor` to `item_template`; create the missing item or fix the id |
| Vendor charges gold **and** tokens | Item has `ExtendedCost > 0` *and* `BuyPrice > 0` | `UPDATE item_template SET BuyPrice = 0 WHERE entry = …` |
| Token item shows wrong/blank cost icon, or "Requires item you don't have" forever | `ItemExtendedCost.dbc` row only patched into the **client**, not the server (or vice-versa) | Put the same `.dbc` in the server's `data/dbc` *and* the client MPQ; restart both |
| Trainer window is empty / "I have nothing to teach you" | `creature_default_trainer` link missing, or spells fail `ReqLevel`/`ReqSkill`/`ReqAbility` | Verify the `CreatureId→TrainerId` link; lower a `ReqLevel` to test; confirm `SpellId` exists in `Spell.dbc` |
| Trainer cost is 100× too high or too low | `MoneyCost` is in **copper**, not silver | `5g = 50000`, `1s = 100`; re-enter the value |
| Mob drops nothing | `creature_template.lootid` ≠ the `creature_loot_template.entry` you filled, or `MinCount/MaxCount` both `0` | Make `lootid` match the table id; set counts ≥ 1; `.reload creature_loot_template` |
| Mob drops *everything* every kill | All rows have `GroupId = 0` (independent rolls) and high `Chance` | Put mutually-exclusive items in a shared `GroupId > 0` |
| Quest item never drops | `QuestRequired = 1` but the player isn't on the matching quest, or the quest's required item ≠ this item | Confirm the player has the quest; the item must be the quest's `RequiredItemId` ([Story & Quests](#06-story)) |
| Reference loot does nothing | Referencing row didn't set `item = 0`, or the `reference_loot_template` id is empty | Set `item = 0, Reference = <id>`; confirm the reference table has rows |
| Lockbox won't open (no right-click option) | Item has no valid `lockid`/`Lock.dbc` row, or wrong `Flags`/class | Give it a real `lockid`; a loot table alone doesn't make an item openable |
| Edits ignored after `.reload` | Edited the **character/auth** DB instead of **world**, or two servers/DBs in play | Confirm you're on the world DB the running server uses |

### Common mistakes & gotchas

- **`npcflag` is a bitmask — add, never overwrite.** `UPDATE … SET npcflag = 128` on a questgiver silently
  strips its `2` (QUESTGIVER) bit. Compute the full sum (`SELECT npcflag` first, then add).
- **Reload the *specific* table.** `.reload creature_template` does **not** refresh `npc_vendor`,
  `trainer_spell`, or loot tables — each has its own reload command. A "nothing changed" report is usually the
  wrong reload.
- **`.dbc` is two files, not one.** ExtendedCost, Lock, and any DBC change must be in **both** the client MPQ
  *and* the server's `data/dbc` (the server validates ExtendedCost/Lock). Patching only the client gives
  "you don't have the required item" loops; patching only the server shows blank/garbled costs in the UI.
- **DBC can't be `.reload`-ed.** It's loaded at startup. Always a **restart** (client and server).
- **`MoneyCost` (trainer) is copper.** Loot `Chance` is **percent**. `npc_vendor` has no gold price at all —
  it's the item's `BuyPrice`. Three different "price" conventions; mixing them up is the top cause of
  "wrong price" reports.
- **`Chance = 0` means different things by context.** In a `GroupId > 0` group it means "share the leftover".
  Outside a group it means **never drops** (0%). Don't use `0` for a normal always-drop — use `100`.
- **Custom id ranges.** Keep custom `item`/`creature`/`trainer`/loot ids well above Blizzard's (90000+ for
  items, 900000+ for creatures here) so a DB update or imported SQL can't collide with yours. ExtendedCost ids
  ~9000+ are safe (stock tops out in the low thousands).
- **AC `skinloot` vs some TC `SkinLootId`.** The column name differs — see the AC-vs-TC table below. Using the
  wrong name = "Unknown column" SQL error.
- **Signed vs unsigned.** `npcflag` and big ids must stay positive. A value over ~2.1 billion in a signed
  column wraps negative; 3.3.5 npcflag tops out at `33554432` so you're fine, but watch wide bitmasks on other
  tables.
- **Reference `MinCount`/`MaxCount` multiply.** On a row that points at a reference table, `MaxCount = 3` runs
  the reference **up to 3 times**, not "drop 3 of one item". Easy to flood a loot table by accident.

### FAQ

**Q: Do I need a client patch to make a token/badge vendor?**
A: Only for a **custom** ExtendedCost. Stock 3.3.5 ships hundreds of `ItemExtendedCost.dbc` rows (every WotLK
emblem/honor/arena cost). Reference an existing id in `npc_vendor.ExtendedCost` and it's pure SQL — no MPQ, no
restart. You only patch the DBC when you invent a *new* currency combination.

**Q: Where does the gold price come from? I edited `npc_vendor` and nothing changed.**
A: `npc_vendor` has no price column. Buy price = the item's `item_template.BuyPrice`; sell-back value =
`SellPrice`. To make a vendor item free or cheap, edit the **item**, not the vendor row.

**Q: How do I make a mob drop *exactly one* of several tokens (tier-token style)?**
A: Put those rows in the same `GroupId > 0`. The group does one roll and picks one winner by relative
`Chance`. A `Chance = 0` row in the group soaks up the leftover percentage. If the group's chances sum below
100, there's a chance it drops nothing — set them to sum to 100 for a guaranteed drop.

**Q: My custom token vendor says "You don't have the required item" even though I'm holding the tokens. Why?**
A: Classic split-DBC bug. The **server** validates ExtendedCost against *its* `ItemExtendedCost.dbc`. If you
only patched the client, the server's row 9001 doesn't exist, so it refuses the purchase. Put the edited
`.dbc` in the server's `data/dbc` too and restart the worldserver.

**Q: Can many creatures share one loot table?**
A: Yes — set the same `lootid` on all of them (it doesn't have to equal `entry`). For drop lists shared across
*different* loot ids (humanoid trash cloth, etc.) use `reference_loot_template` and point each table at it with
`item = 0, Reference = <id>`. Edit the reference once, every user updates.

**Q: What's the difference between `npcflag` 16, 32, and 64 for trainers?**
A: `16` (TRAINER) is the base — required for any trainer. `32` (TRAINER_CLASS) restricts to the matching class
(set `16 + 32 = 48`). `64` (TRAINER_PROFESSION) marks a tradeskill trainer. You still set `trainer_type`
(0 class / 1 mount / 2 profession / 3 pet) on top — the flag controls the menu, `trainer_type` controls the
window's behavior. See [Professions](#24-professions) for tradeskill trainers.

**Q: `.reload trainer` says unknown command on my core. What gives?**
A: Reload command names track the table names. Modern AzerothCore uses `.reload trainer`; modern TrinityCore
uses `.reload trainer_spell`; legacy TrinityCore with the flat table uses `.reload npc_trainer`. Type
`.reload` with no args (or check the AC/TC docs) for the list your build exposes.

---

## AzerothCore vs TrinityCore — exact differences for this topic

Most of this lesson is identical on both cores, but a handful of names and reloads diverge. Use the right side
for your build or you'll hit "Unknown column" / "Unknown command" errors.

| Concern | AzerothCore (3.3.5) | TrinityCore (3.3.5) |
|---|---|---|
| Trainer system | `trainer` + `trainer_spell` + `creature_default_trainer` | Same 3 tables on **modern** TC; **older** TC used the flat `npc_trainer` |
| Trainer reload | `.reload trainer` | `.reload trainer_spell` (modern) / `.reload npc_trainer` (legacy) |
| Skinning loot id column | `creature_template.skinloot` | `creature_template.skinloot` on modern TC; some older builds used `SkinLootId` |
| Pickpocket loot id column | `creature_template.pickpocketloot` | `pickpocketloot` (same) |
| `npc_vendor` extra columns | `VerifiedBuild` (optional) | `VerifiedBuild` + occasionally `BonusListIDs`/`PlayerConditionID` stubs (leave default) |
| Loot row column case | `Reference`, `Chance`, `GroupId`, `LootMode`, `MinCount`, `MaxCount` | Same names; both are CamelCase on these tables (older TC dumps sometimes show `mincountOrRef` in *very* old branches) |
| Spell/loot id source | `Spell.dbc` / `item_template` | identical |
| `.dbc` location (server) | `<server>/data/dbc/` | `<server>/data/dbc/` |

> 💡 If a column name in this lesson throws "Unknown column", run `SHOW COLUMNS FROM <table>;` on your world DB
> — that's the ground truth for *your* exact build, regardless of what any guide says.

---

## Tools worth having

| Tool | Use |
|---|---|
| **HeidiSQL / MySQL Workbench** | edit `npc_vendor`/`trainer`/`*_loot_template` rows directly; safe re-runs with DELETE+INSERT |
| **WDBX Editor** | add/edit `ItemExtendedCost.dbc` and `Lock.dbc` rows for custom costs/lockboxes |
| **Keira3 / database editors** | a WoW-aware GUI for AzerothCore tables (vendors, trainers, loot) |
| **`.reload` GM commands** | hot-apply table changes without a server restart |
| **WoWHead (WotLK)** | look up real spell/item/loot ids to reuse stock content |
| **The build pipeline (`build.ps1`)** | bundle DBC edits into your `patch-MOD.MPQ` ([Packaging](#18-packaging)) |

---

## Things to try

- **A badge vendor.** Make a vendor that sells gear for an existing emblem ExtendedCost (find a stock id in
  `ItemExtendedCost.dbc`) — instant "raid token" shop with no client patch.
- **A repair-and-sell innkeeper.** Combine flags `1 + 128 + 4096 + 65536` so one NPC gossips, sells, repairs,
  and sets your hearth.
- **A one-of-three tier token drop.** Use a `GroupId` with three rows so a boss drops exactly one token.
- **A rare mount drop.** Add a mount item at `Chance = 0.5` (half a percent) to a creature's loot table.
- **A shared trash table.** Build a `reference_loot_template` for "Northrend cloth" and point five creatures
  at it; edit it once and all five change.
- **A pickpocket-only reward.** Give a humanoid a `pickpocketloot` table with an item it *only* drops when
  pickpocketed — a reason to bring a rogue.
- **A scaling vendor with `incrtime`.** Sell a limited-stock consumable that restocks slowly, creating a
  reason to revisit.

---

## Your vendors/trainers/loot checklist

- [ ] Vendor NPC has `npcflag` including **128** (added, not overwritten); `npc_vendor` rows filled
- [ ] Token gear uses a valid **`ExtendedCost`**; item `BuyPrice = 0` so it isn't double-charged
- [ ] Trainer NPC has `npcflag` **16** + correct `trainer_type`; `trainer` + `trainer_spell` + `creature_default_trainer` all present
- [ ] Trainer `MoneyCost` is in **copper** (×100 from silver); `ReqLevel`/`ReqSkill` set as intended
- [ ] Mob's `creature_template.lootid` matches its `creature_loot_template.entry`
- [ ] Drop chances make sense; `MinCount`/`MaxCount` set; quest items have `QuestRequired = 1`
- [ ] Any "one-of-N" drop uses a shared **`GroupId`**; leftover handled with `Chance = 0`
- [ ] Shared drops use **`reference_loot_template`** (item = 0, Reference = id), not copy-paste
- [ ] Pickpocket/skinning loot wired via `pickpocketloot`/`skinloot` if relevant
- [ ] Chests use `gameobject_loot_template` (id in `data1`); lockboxes use `item_loot_template` + a valid `lockid`
- [ ] Verified in-game after `.reload`; DBC/ExtendedCost changes packed into the MPQ + client restarted

---

## ✅ You learned

- The **full `npcflag` bitmask** — every service an NPC can offer and how to **add flags** to combine them.
- **Vendors**: every `npc_vendor` column (slot, item, maxcount/incrtime stock, ExtendedCost, type), where the
  gold price really lives, and **ExtendedCost + `ItemExtendedCost.dbc`** for honor/arena/token pricing.
- **Trainers**: `trainer` / `trainer_spell` / `creature_default_trainer` (and legacy `npc_trainer`), with
  `MoneyCost` (copper!), `ReqLevel`, `ReqSkill`, and `trainer_type`.
- **Loot**: `lootid` → `creature_loot_template` with **every column explained**, **GroupId** one-of-N
  mechanics, quest gating, **`reference_loot_template`** for shared tables, plus **pickpocket, skinning,
  gameobject (chest), and item (lockbox)** loot.
- AzerothCore vs TrinityCore differences, how to **verify with `.reload`**, the common mistakes, and a full
  checklist — with a [downloadable example SQL](files/07-vendors-loot-example.sql).

Next: [SmartAI](#08-smartai) — give creatures behavior and reactions with zero code.
