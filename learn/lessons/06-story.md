<!-- pass2-complete -->
# Quests & Story

This is where every previous lesson comes together. A **quest** is one `quest_template` row plus two link
rows saying *who offers it* and *who turns it in*. On its own that's a chore — "kill 8 wolves." But gate
quests on each other, change the questgiver's gossip by what you've done, and trigger scripted moments at
key beats, and a pile of chores becomes a **story**: your own narrative running live on the server. This
lesson is the *complete* reference for the quest system on 3.3.5 — every column that matters, every quest
type, every reward, how to chain them, and how to make them feel cinematic.

![A quest chain as a story: a creature_queststarter NPC offers Quest 1, which unlocks Quest 2 via NextQuestID, which unlocks the boss-fight finale Quest 3, all turned in at a creature_questender whose gossip changes by GetQuestStatus](assets/06-story.svg)

> **A quest is just data + links.** The quest *itself* lives in `quest_template`. *Who gives it* and *who
> takes it back* live in `creature_queststarter` / `creature_questender` (or the gameobject equivalents).
> Everything else — chains, rewards, story — is built by filling in more columns and linking more rows.
> Read [Custom Creature](#04-creature) (questgivers & targets) and [Eluna Scripting](#05-lua) (the story
> glue) first.

> 💡 **Use Keira3.** Quests have ~80 columns. [Keira3](https://github.com/azerothcore/Keira3) is a free
> visual database editor that writes this exact SQL for you, with dropdowns and tooltips for every field —
> highly recommended *once you understand the pieces below*. Learn the columns here so the editor's fields
> make sense; then let it do the typing.

⬇ Download and follow along:
[06-story-questline.sql](files/06-story-questline.sql) — the full 3-quest chain below ·
[06-story-gossip.lua](files/06-story-gossip.lua) — the story-aware gossip + scripted beats.

> 📸 *Screenshot slot: an NPC with the gold "!" quest marker and the quest-accept window open -> save as assets/shots/06-story-questgiver.png*

---

## Where everything lives

| Table | Holds | Reload command |
|---|---|---|
| `quest_template` | the quest: title, text, objectives, rewards, chain links, flags | `.reload quest_template` |
| `creature_queststarter` | NPC entry → quest id (this NPC **offers** it; shows a `!`) | `.reload creature_queststarter` |
| `creature_questender` | NPC entry → quest id (this NPC **turns it in**; shows a `?`) | `.reload creature_questender` |
| `gameobject_queststarter` / `gameobject_questender` | same, but a clickable object gives/ends the quest | `.reload gameobject_queststarter` / `...ender` |
| `conditions` | gate a quest's *availability* (or gossip options) on level, rep, prior quests… | `.reload conditions` |
| `creature_template.npcflag` | must include **2** (questgiver) for an NPC to show quests at all | `.reload creature_template` |

All of these are in the **world** database (`acore_world` on AzerothCore; `world`/`tdb_world` on
TrinityCore). Column names below are identical on both cores for 3.3.5 unless noted. The canonical column
reference is the [AzerothCore quest_template wiki](https://www.azerothcore.org/wiki/quest_template).

> ⚠️ **Custom IDs need room.** Use a high, unused ID range for your quests (this course uses `800000+`) so
> a future core update or imported module never collides with yours. Same rule as items and creatures.

---

## The important `quest_template` columns

This is the heart of the lesson. You will not use all ~80 columns on any one quest — but here is the full
set that *matters*, grouped, each with what it does and why you'd reach for it.

### Identity & classification

| Column | What it does | Why / example |
|---|---|---|
| `ID` | the quest's unique number | how everything links to it; pick from your custom range (e.g. `800010`) |
| `QuestType` | quest method: `0` = auto-complete (no turn-in click needed), `1` = disabled, `2` = normal turn-in | almost always `2`; use `0` for "ding, done" quests with no objective click |
| `QuestLevel` | the level the quest is *balanced* for | drives XP/money scaling and the quest's color (gray/green/yellow/red) in the log |
| `MinLevel` | minimum character level to pick it up | gate low-level players out of an 80 questline |
| `QuestSortID` | zone/category it files under in the log; **positive** = a zone (AreaTable.dbc id), **negative** = a category (e.g. -22 = "Cooking") | sort a cooking daily under Professions instead of a zone |
| `AllowableRaces` | bitmask of races who can take it | a Horde-only or Tauren-only quest |
| `AllowableClasses` (AC) / `RequiredClasses` (TC) | bitmask of classes | a class-quest (e.g. only Warlocks). **Names differ by core** — see the AC↔TC table below |
| `MinimapTargetMark` | icon style for objectives on the minimap | cosmetic objective marker |
| `QuestInfoID` | quest "category" icon shown over the NPC and in the log (`QuestInfo.dbc` id): `0` normal, `1` group, `21` legendary, `41` PvP, `62` raid, `81` dungeon, `83`/`85`/`88` 5/10/25-man, `84` world event | makes a group/dungeon quest show the right marker/colour |
| `MaxLevel` (AC) | highest character level that can take it | cap a level-range quest so 80s can't grab a low-level intro |
| `RequiredSkillID` + `RequiredSkillPoints` | a profession skill gate (`SkillLine.dbc` id + points) | "must be 300 Cooking to take this recipe quest" |
| `RewardSkillLineID` + `RewardNumSkillUps` (AC) | grant skill points on turn-in | a quest that bumps your fishing skill |
| `RequiredMinRepFaction` / `RequiredMinRepValue` / `RequiredMaxRep*` | rep window required to *take* the quest (distinct from rep *objectives*) | "only offered between Neutral and Honored" |
| `Expansion` | expansion the quest belongs to (`0` classic, `1` TBC, `2` WotLK) | classification; some clients colour by it |
| `VerifiedBuild` (AC) | the client build this row was verified against (`12340` = 3.3.5a) | leave `0` or `12340` for custom rows; never breaks anything |

### Text the player reads

| Column | What it does | Why / example |
|---|---|---|
| `LogTitle` | the quest **name** in the log and over the NPC's head | "Culling the Pack" |
| `LogDescription` | the **objectives summary** shown in the quest log | "Slay 8 wolves, then return to Brakka." |
| `QuestDescription` | the **flavor text** the NPC speaks when offering it | your story prose; `$N` = player name, `$C` = class, `$R` = race, `$B` = newline |
| `QuestCompletionLog` | the "now go turn it in" line once objectives are done | "Return to Scout Brakka." |
| `AreaDescription` | shown when you enter the objective area | optional ambiance |
| `PortraitGiver` / `PortraitTurnIn*` | portrait art + name/text for the offer/turn-in window | "talking head" presentation (mostly cosmetic on 3.3.5) |
| `ObjectiveText1..4` | overrides the auto-generated objective label | turns "Cheeky Dire Wolf slain x8" into custom wording |

> 💡 **Text tokens** work in `QuestDescription` and gossip: `$N` (name), `$C` (class), `$R` (race),
> `$G male:female;` (gender branch), `$B` (line break), `$T` (target). They make prose feel personal.

### Objectives — what the player must DO

This is what makes a quest a *kill*, *collect*, *talk*, or *explore* quest. You get **four** NPC/object
slots and **six** item slots:

| Column | What it does | Why / example |
|---|---|---|
| `RequiredNpcOrGo1..4` | the creature **or** gameobject to interact with. **Positive** = creature entry; **NEGATIVE** = gameobject entry | `900100` = kill creature 900100; `-180000` = use/loot gameobject 180000 |
| `RequiredNpcOrGoCount1..4` | how many of each | `8` wolves; `1` lever |
| `RequiredItemId1..6` | item the player must have/turn in (an **item-collect** objective) | `90010` Bloodied Fang |
| `RequiredItemCount1..6` | how many of each item | collect `5` fangs |
| `RequiredSourceItemId1..4` (a.k.a. `ItemDrop`) | a "provided" item handed to the player on accept and removed at the end | a quest torch/disguise you only have during the quest |
| `RequiredSourceItemCount1..4` | quantity of the provided item | usually `1` |
| `RequiredFactionId1..2` + `Value` | reputation thresholds as objectives | "reach Honored with X" rep grinds |
| `RequiredPlayerKills` | players you must kill (PvP) | the core of a PvP quest |
| `RequiredMoney` (AC) / `RequiredMoney` | copper the player must pay to complete | "bribe the guard 50g" turn-ins |
| `RequiredSpellCast1..4` (TC: `ReqSpell`) | the spell that, cast on `RequiredNpcOrGo`, counts the objective | "use the Net on a Stunned Murloc" — pairs with `SpecialFlags` `8` (cast) |
| `StartItem` (AC) / `SourceItemId` (TC) | item placed in the player's bags the **instant** the quest is accepted, removed on completion | a quest-only torch/disguise/letter (this is the same concept as `RequiredSourceItem`, but a single dedicated start item slot) |
| `ObjectiveText1..4` empty + count `0` | a "kill credit / event" objective with no visible count | scripted "reach the camp" beats driven by Eluna/SmartAI |

> ⚠️ A creature only counts toward a kill objective if its **entry** matches `RequiredNpcOrGo`. If your
> boss is a *different* entry than its trash, list the boss entry, not the trash entry.

### Rewards — what the player GETS

| Column | What it does | Why / example |
|---|---|---|
| `RewardItem1..4` + `RewardAmount1..4` | items **always** given on turn-in | a guaranteed quest reward |
| `RewardChoiceItemID1..6` + `RewardChoiceItemQuantity1..6` | items the player **picks one of** | "choose your reward" (a tank vs DPS weapon) |
| `RewardMoney` | copper given (or *taken*, if negative) | `5000` = 50 silver; negative = a "pay a cost" quest |
| `RewardBonusMoney` (a.k.a. RewardMoneyMaxLevel) | extra money for max-level chars (instead of XP) | dailies that pay gold at 80 |
| `RewardXPDifficulty` | an **index 0–8** into a scaling table, *not* raw XP | higher index = more XP relative to `QuestLevel`; `1`–`2` typical |
| `RewardXPMultiplier` (AC) | fine-tune XP up/down | `0` to give no XP at all (rep-only quest) |
| `RewardFactionID1..5` + `RewardFactionValue1..5` | reputation granted on turn-in | `+250` with your faction; build a rep grind |
| `RewardSpell` / `RewardSpellCast` | a spell **learned** or **cast** on completion | teach a recipe, an ability, or play a buff/cinematic spell |
| `RewardTitle` | a player **title** id (CharTitles.dbc) | "the Pack-Breaker" suffix as a prestige reward |
| `RewardDisplaySpell` (AC) | spell shown as a reward icon | cosmetic display of a taught spell |
| `RewardKillHonor` / `RewardArenaPoints` | PvP currencies | honor/arena rewards for PvP quests |
| `RewardNextQuest` | auto-pushes the next quest's offer on turn-in | seamless chain hand-off |
| `RewardMailTemplateID` + `RewardMailDelay` | mail the player an item/letter after a delay (`RewardMailDelay` is in **seconds**) | "a courier will bring your reward"; `RewardMailTemplateID` is a `QuestMailTemplate.dbc`/`mail_loot_template` id |
| `RewardFactionID1..5` `RewardFactionValue1..5` `RewardFactionOverride1..5` | the *Override* lets you grant a raw rep amount instead of the dbc-scaled value | give exactly `+350` rep regardless of the quest's level scaling |
| `RewardFactionCapIn1..5` (AC) | cap which rep tier the faction reward can push you to | a quest that gives rep only up to Honored |
| `RewardTalents` (AC) / `RewardTalentPoints` | extra talent points granted (Death Knight-style intro quests) | almost never used on custom content — leave `0` |
| `RewardHonor` | base honor value (scaled); distinct from `RewardKillHonor` (flat honor) | tune PvP-quest honor payout |
| `EmoteOnIncomplete` / `EmoteOnComplete` (TC) | emote id the questgiver plays while the quest is incomplete/complete | the NPC waves or salutes when you return done |
| `RewardCurrencyID1..4` + `RewardCurrencyCount1..4` | **Cataclysm+ only — ignore on 3.3.5** (columns exist but do nothing) | listed so you don't waste time on them; use `RewardKillHonor`/`RewardArenaPoints` instead |

> 💡 **`RewardXPDifficulty` is an index, not XP.** It's `0`–`8` and picks how generous the auto-scaled XP
> is for the quest's `QuestLevel`. Want exactly zero XP (a pure rep or money quest)? Set
> `RewardXPMultiplier = 0` (AC) or use `QuestType`/flags appropriate to your core.

### Chaining, grouping & limits

| Column | What it does | Why / example |
|---|---|---|
| `PrevQuestID` | quest must be **completed first** before this one appears | the backbone of a linear chain |
| `NextQuestID` | which quest this one leads into | with `RewardNextQuest`, auto-offers the next beat |
| `ExclusiveGroup` | branching/grouping logic. **Positive** = "one of this group" (take one, the others lock). **Negative** = "all of this group" required | pick-a-faction forks, or "do all 3 of these, then the finale unlocks" |
| `RewardNextQuest` | the quest auto-handed-in/offered next | seamless story flow (see Rewards) |
| `BreadcrumbForQuestId` (AC) | marks this as a breadcrumb pointing at another quest | the breadcrumb vanishes once you have/finish the real quest |
| `LimitTime` | seconds to complete after accepting (a **timed** quest) | escort/defend timers; `0` = no limit |
| `Flags` | bitmask of quest behaviors (see below) | repeatable, daily, escort, sharable, etc. |
| `SpecialFlags` | extra behaviors (repeatable, auto-complete, cast-on-accept…) | makes a quest repeatable or auto-completing |

> ⚠️ **`PrevQuestID` vs `ExclusiveGroup`.** `PrevQuestID` is a single straight line. `ExclusiveGroup` is
> for *forks* (positive: choose one path) and *gates* (negative: must finish all members). Use both
> together for "finish chapters A, B, C in any order, then unlock the finale."

### Flags & SpecialFlags (the behavior bits)

`Flags` is a bitmask — add the values for the behaviors you want. The ones you'll actually use:

| Flag value | Name | Effect |
|---|---|---|
| `1` | `QUEST_FLAGS_STAY_ALIVE` | fail the quest if you die (escort/timed) |
| `2` | `QUEST_FLAGS_PARTY_ACCEPT` | party members are auto-asked to accept |
| `4` | `QUEST_FLAGS_EXPLORATION` | an **explore** quest (completes by reaching an area) |
| `8` | `QUEST_FLAGS_SHARABLE` | players can share it from their log |
| `16` | `QUEST_FLAGS_EPIC` | shows the quest as a special/epic colour |
| `4096` | `QUEST_FLAGS_DAILY` | a **daily** repeatable quest (resets at daily reset) |
| `8192` | `QUEST_FLAGS_FLAGS_PVP` | PvP-flagged objective behaviour |
| `32768` | `QUEST_FLAGS_WEEKLY` | a **weekly** repeatable quest |
| `131072` | `QUEST_FLAGS_AUTO_ACCEPT` | the quest is accepted automatically when offered |

`SpecialFlags` (smaller, separate bitmask):

| Value | Name | Effect |
|---|---|---|
| `1` | `QUEST_SPECIAL_FLAGS_REPEATABLE` | the quest can be done over and over |
| `2` | `QUEST_SPECIAL_FLAGS_EXPLORATION_OR_EVENT` | completion is driven by script/explore/event, not a normal objective |
| `4` | `QUEST_SPECIAL_FLAGS_AUTO_REWARDED` (AC) | auto-grants reward without the turn-in dialog |
| `8` | `QUEST_SPECIAL_FLAGS_CAST` | uses a cast-on-target objective |
| `16` | `QUEST_SPECIAL_FLAGS_TIMED` | a timed quest (pairs with `LimitTime`) |

> 💡 To find a specific flag value, open `quest_template` in Keira3 — it shows the flags as labeled
> checkboxes, so you never have to add the bits by hand.

---

## AzerothCore vs TrinityCore: the quest differences that bite

For 3.3.5 the two cores are ~95% identical on quests — but the 5% that differs is exactly where copy-pasted
SQL silently fails. Here is the complete list that matters for this lesson:

| Topic | AzerothCore | TrinityCore (3.3.5/TDB) |
|---|---|---|
| Class restriction column | `AllowableClasses` | `RequiredClasses` |
| Provided/start item | `StartItem` (single) + `RequiredSourceItemId1..4` | `SourceItemId` (single) + `RequiredSourceItemId1..4` |
| "Cast a spell" objective | `RequiredSpellCast1..4` | `ReqSpell` / older `RequiredSpellCast1..4` depending on TDB version |
| Zero-XP quest | `RewardXPMultiplier = 0` | no multiplier column — use `RewardXPDifficulty = 0` **and** set `QuestLevel = -1` or rely on flags |
| Breadcrumb helper | `BreadcrumbForQuestId` column exists | not present in older TDB; emulate with `PrevQuestID`/`NextQuestID` |
| Auto-rewarded special flag | `QUEST_SPECIAL_FLAGS_AUTO_REWARDED` (`4`) | same bit, but stored in `SpecialFlags`; behaviour identical |
| Conditions for quest availability | source type **`19`** | source type `19` (modern TDB) — older TDB used `20`; check your `conditions` table dump |
| Pool/spawn of quest objects | `pool_template` + `pool_*` | same tables, identical |
| Reload granularity | `.reload quest_template` reloads **all** quests | same; neither core hot-reloads `conditions` into already-logged quests cleanly (see Gotchas) |
| Money columns are **signed** | `RewardMoney` BIGINT, negative = cost | same — both allow negative |

> ⚠️ **The single most common cross-core failure** is `AllowableClasses` vs `RequiredClasses`. SQL written
> for AC that names `AllowableClasses` throws `Unknown column` on TrinityCore and the whole INSERT is
> rejected — so the quest never appears at all. When porting a module, grep the SQL for these column names
> first.

---

## Linking a questgiver: starter & ender

A `quest_template` row does nothing until an NPC (or object) is linked to it. Two tiny tables do that:

```sql
DELETE FROM creature_queststarter WHERE id = 900200 AND quest = 800010;
DELETE FROM creature_questender   WHERE id = 900200 AND quest = 800010;
INSERT INTO creature_queststarter (id, quest) VALUES (900200, 800010);  -- this NPC OFFERS it (shows !)
INSERT INTO creature_questender   (id, quest) VALUES (900200, 800010);  -- this NPC TURNS IT IN (shows ?)
```

The same NPC can be both (most quests) or two different NPCs (deliver-this-letter quests — start at A, end
at B). **The questgiver must have `npcflag` including `2`:**

```sql
UPDATE creature_template SET npcflag = 3 WHERE entry = 900200;  -- 1 (gossip) + 2 (questgiver) = 3
```

### Gameobjects as starters/enders/objectives

A clickable object can give or end a quest, and can be a *kill/use* objective:

```sql
-- A glowing rune (gameobject 180000) gives quest 800020:
INSERT INTO gameobject_queststarter (id, quest) VALUES (180000, 800020);
INSERT INTO gameobject_questender   (id, quest) VALUES (180000, 800020);
```

For an **objective** that is "use/loot this object," put the gameobject entry as a **negative** number in
`RequiredNpcOrGo`:

```sql
UPDATE quest_template
SET RequiredNpcOrGo1 = -180000, RequiredNpcOrGoCount1 = 1   -- negative = gameobject 180000
WHERE ID = 800020;
```

> ⚠️ **Negative = gameobject** in `RequiredNpcOrGo`. Positive is a creature, negative is a gameobject.
> This trips up everyone once.

---

## Every quest type & how to set it

You don't pick a "type" from a dropdown — the *combination of columns you fill in* defines what kind of
quest it is. Here's the recipe for each:

| Quest kind | How to build it |
|---|---|
| **Kill** | `RequiredNpcOrGo1` = creature entry (positive), `RequiredNpcOrGoCount1` = how many |
| **Collect / gather** | `RequiredItemId1` = item entry, `RequiredItemCount1` = how many. Item drops come from creature/gameobject loot (see [Vendors & Loot](#07-vendors-loot)) |
| **Use / interact with object** | `RequiredNpcOrGo1` = **negative** gameobject entry, count `1` |
| **Talk to NPC** | `RequiredNpcOrGo1` = the NPC entry, count `1`; that NPC is a `creature_questender` or has a gossip option that flags completion. Often paired with `QuestType = 0` (auto-complete on talk) |
| **Escort** | `Flags` includes `1` (stay alive) + `LimitTime` for a timer; the escort path/behavior is driven by [SmartAI](#08-smartai) or Eluna, not the quest row alone |
| **Timed** | `LimitTime` = seconds + `SpecialFlags` `16`; fails when the timer expires |
| **Daily** | `Flags` includes `4096`; resets at the server's daily reset |
| **Weekly** | `Flags` includes `32768` |
| **Repeatable** (no cooldown) | `SpecialFlags` includes `1` |
| **PvP** | `RequiredPlayerKills` (or honor objective) + `Flags` `8192` |
| **Explore** | `Flags` includes `4` + `SpecialFlags` `2`; completion is wired by reaching an area (often via the `areatrigger_involvedrelation` table or a script) |
| **Auto-complete (ding)** | `QuestType = 0` — no turn-in click; finishes the moment objectives are met |

> 💡 **Talk-to quests** are usually the cleanest with `QuestType = 0` plus a gossip script: the player
> talks to the target NPC, your [Eluna](#05-lua) gossip handler calls `player:CompleteQuest(id)`, done.

---

## Reward options at a glance

You can hand out almost anything on turn-in — mix and match:

| Reward | Column(s) |
|---|---|
| Guaranteed item(s) | `RewardItem1..4` + `RewardAmount1..4` |
| Player's **choice** of item | `RewardChoiceItemID1..6` + `RewardChoiceItemQuantity1..6` |
| Money | `RewardMoney` (copper; negative = a cost) |
| Money at max level | `RewardBonusMoney` |
| XP | `RewardXPDifficulty` (0–8 index) |
| Reputation | `RewardFactionID1..5` + `RewardFactionValue1..5` |
| A learned/cast spell | `RewardSpell` / `RewardSpellCast` ([Spells](#09-spells)) |
| A title | `RewardTitle` |
| Honor / arena points | `RewardKillHonor` / `RewardArenaPoints` |
| Mailed reward (delayed) | `RewardMailTemplateID` + `RewardMailDelay` |
| Auto-offer the next quest | `RewardNextQuest` |

---

## Quest chains: turning beats into a story

A *chain* is just quests that unlock each other. Three tools:

```sql
-- 1) Linear: Quest 2 only appears after Quest 1 is finished.
UPDATE quest_template SET PrevQuestID = 800010 WHERE ID = 800011;

-- 2) Auto hand-off: turning in Quest 1 immediately offers Quest 2.
UPDATE quest_template SET NextQuestID = 800011, RewardNextQuest = 800011 WHERE ID = 800010;

-- 3) Branch / gate: ExclusiveGroup.
--    POSITIVE group  -> "pick one" (taking one locks the siblings) -> faction forks.
--    NEGATIVE group  -> "do them all" before the next quest opens   -> chapter gates.
UPDATE quest_template SET ExclusiveGroup = 700 WHERE ID IN (800030, 800031);   -- choose A or B
UPDATE quest_template SET ExclusiveGroup = -800 WHERE ID IN (800040, 800041);  -- must finish both
```

Stack these and you get real narrative shapes: a straight saga (`PrevQuestID`), a fork where the player
picks a side (positive `ExclusiveGroup`), or "complete all three chapters, then the finale opens"
(negative `ExclusiveGroup`).

---

## A full worked questline (3 quests)

Here's the complete "**The Cheeky Pack**" arc — reusing the wolf from [Custom Creature](#04-creature), the
gossip NPC from [Eluna](#05-lua), and the blade from [Custom Item](#03-item). This exact SQL is the
downloadable [06-story-questline.sql](files/06-story-questline.sql).

```sql
-- QUEST 1 — Culling the Pack (KILL 8 wolves) -> unlocks Quest 2
DELETE FROM quest_template WHERE ID = 800010;
INSERT INTO quest_template
  (ID, QuestType, QuestLevel, MinLevel, QuestSortID,
   LogTitle, LogDescription, QuestDescription, QuestCompletionLog,
   RequiredNpcOrGo1, RequiredNpcOrGoCount1, ObjectiveText1,
   RewardMoney, RewardXPDifficulty, NextQuestID, Flags)
VALUES
  (800010, 2, 80, 78, 0,
   'Culling the Pack',
   'Slay 8 Cheeky Dire Wolves in the northern wood, then return to Scout Brakka.',
   'The wolves have grown bold and many, $N. Thin their numbers before they overrun the camp.',
   'Return to Scout Brakka once the wolves are culled.',
   900100, 8, 'Cheeky Dire Wolves slain',
   5000, 1, 800011, 0);

-- QUEST 2 — The Alpha's Trail (COLLECT 5 fangs), gated behind Quest 1
DELETE FROM quest_template WHERE ID = 800011;
INSERT INTO quest_template
  (ID, QuestType, QuestLevel, MinLevel, QuestSortID,
   LogTitle, LogDescription, QuestDescription, QuestCompletionLog,
   RequiredItemId1, RequiredItemCount1, ObjectiveText1,
   RewardMoney, RewardXPDifficulty, RewardItem1, RewardAmount1,
   PrevQuestID, NextQuestID, Flags)
VALUES
  (800011, 2, 80, 78, 0,
   'The Alpha''s Trail',
   'Collect 5 Bloodied Fangs and bring them to Scout Brakka.',
   'The fallen wolves carry fangs marked by the alpha. Gather five and I can read the pack''s trail.',
   'Bring the fangs back to Scout Brakka.',
   90010, 5, 'Bloodied Fangs',
   8000, 2, 38, 1,
   800010, 800012, 0);

-- QUEST 3 — Den of the Dire (KILL boss + COLLECT head), choice reward + a guaranteed reward
DELETE FROM quest_template WHERE ID = 800012;
INSERT INTO quest_template
  (ID, QuestType, QuestLevel, MinLevel, QuestSortID,
   LogTitle, LogDescription, QuestDescription, QuestCompletionLog,
   RequiredNpcOrGo1, RequiredNpcOrGoCount1, ObjectiveText1,
   RequiredItemId1, RequiredItemCount1,
   RewardMoney, RewardXPDifficulty,
   RewardChoiceItemID1, RewardChoiceItemQuantity1,
   RewardChoiceItemID2, RewardChoiceItemQuantity2,
   RewardItem1, RewardAmount1,
   PrevQuestID, Flags)
VALUES
  (800012, 2, 80, 78, 0,
   'Den of the Dire',
   'Slay the Dire Alpha and recover the Alpha''s Head.',
   'The trail ends at the den, $N. Kill the alpha, take its head, and the pack will scatter.',
   'Return the Alpha''s Head to Scout Brakka.',
   900101, 1, 'Dire Alpha slain',
   90011, 1,
   25000, 5,
   90000, 1,    -- choice A: Blade of the Cheeky Bugger
   90001, 1,    -- choice B: alternate weapon
   90012, 1,    -- guaranteed: a keepsake tabard
   800011, 0);

-- LINKS — Scout Brakka (900200) gives AND ends all three
DELETE FROM creature_queststarter WHERE id = 900200 AND quest IN (800010,800011,800012);
DELETE FROM creature_questender   WHERE id = 900200 AND quest IN (800010,800011,800012);
INSERT INTO creature_queststarter (id, quest) VALUES (900200,800010),(900200,800011),(900200,800012);
INSERT INTO creature_questender   (id, quest) VALUES (900200,800010),(900200,800011),(900200,800012);
UPDATE creature_template SET npcflag = 3 WHERE entry = 900200;
```

Apply it, then hot-reload and play it:

```
.reload quest_template
.reload creature_queststarter
.reload creature_questender
```

Scout Brakka now shows a `!`; finishing each quest unlocks the next, and the finale offers a choice of
weapon plus a guaranteed keepsake. 🎯

> 📸 *Screenshot slot: the quest log open showing all three "Cheeky Pack" quests chained -> save as assets/shots/06-story-chain.png*

### Carrying it the whole way: prerequisites, gating, testing, expected results

The SQL above is the spine. A *real* admin needs the parts that surround it — the things that aren't in the
INSERTs but without which "it didn't work." This is the complete start-to-finish runbook for **The Cheeky
Pack**, in order, with what you should see at each step. The complete script (chain + conditions + a fang
loot drop + the GM test calls as comments) is the downloadable
[06-story-walkthrough.sql](files/06-story-walkthrough.sql); the matching gossip/beat script is
[06-story-gossip.lua](files/06-story-gossip.lua).

**0. Prerequisites that must already exist** (or the chain dead-ends invisibly):

| Needs to exist | Why | From lesson |
|---|---|---|
| Creature `900100` (Cheeky Dire Wolf) **spawned** in the world | Quest 1's kill target — must have spawns, not just a template | [Custom Creature](#04-creature) |
| Creature `900101` (Dire Alpha) spawned | Quest 3's boss | [Custom Creature](#04-creature) |
| Creature `900200` (Scout Brakka) spawned with `npcflag` `3` | the questgiver you can actually click | [Custom Creature](#04-creature) |
| Item `90010` (Bloodied Fang) **on the wolf's loot table** | Quest 2 collects it — no loot entry = uncompletable quest | [Vendors & Loot](#07-vendors-loot) |
| Items `90011`,`90012`,`90000`,`90001`,`38` exist in `item_template` | Quest 3 needs the head, tabard, and weapon choices to exist | [Custom Item](#03-item) |

The fang drop is the one people forget. Add it so Quest 2 is completable:

```sql
-- Bloodied Fang (90010) drops from Cheeky Dire Wolf (900100), 35% chance
DELETE FROM creature_loot_template WHERE Entry = 900100 AND Item = 90010;
INSERT INTO creature_loot_template (Entry, Item, Reference, Chance, QuestRequired, LootMode, GroupId, MinCount, MaxCount, Comment)
VALUES (900100, 90010, 0, 35, 1, 1, 0, 1, 1, 'Bloodied Fang - quest 800011');
-- QuestRequired=1 means it only drops for players on the quest -> .reload creature_loot_template
```

**1. Apply everything and reload** (no restart needed for any of this):

```
.reload quest_template
.reload creature_queststarter
.reload creature_questender
.reload creature_loot_template
.reload conditions
```

**2. Fast-test without grinding** — use the GM `.quest` commands on a test character:

```
.quest add 800010        # force-add Quest 1 (skips clicking the !)
.quest complete 800010   # mark its objectives done
# now talk to Scout Brakka -> turn in -> Quest 2 should auto-offer (NextQuestID)
.quest add 800012        # jump straight to the finale to test the choice reward + accept beat
```

**3. Then test it for real, start to finish, on a fresh level-78+ character:**

| Step | Action in game | What you should see |
|---|---|---|
| a | Walk up to Scout Brakka | gold **`!`** over her head |
| b | Click her, read `QuestDescription` ("The wolves have grown bold…"), Accept | Quest 1 in your log under the zone |
| c | Kill 8 Cheeky Dire Wolves | objective counts "Cheeky Dire Wolves slain 8/8", then `QuestCompletionLog` nudge |
| d | Return to Brakka — she now shows **`?`** | turn-in window; you get 50s + XP; **Quest 2 auto-offers** (`NextQuestID`/`RewardNextQuest`) |
| e | Loot 5 Bloodied Fangs from wolves | "Bloodied Fags 5/5" (it only drops while on the quest, from step 0) |
| f | Turn in Quest 2 | reward item `38`, money, XP; Quest 3 appears (it's gated by `PrevQuestID = 800011` + level-80 `conditions`) |
| g | Kill the Dire Alpha (900101), loot its head (90011) | both objectives tick |
| h | Turn in Quest 3 | a **choose-one** window (Blade vs alternate weapon) **plus** the guaranteed tabard; gossip yells "You did it!" if you added the Lua |

If your test character is below 80, step f's quest **will not appear** — that's the `conditions` row from
the story section doing its job, not a bug. Bump the test char with `.level 80` to see it.

> 📸 *Screenshot slot: the choose-your-reward window on the Quest 3 turn-in -> save as assets/shots/06-story-reward-choice.png*

---

## Making it feel like a story (gossip, conditions, scripted beats, phasing)

Functional quests are a checklist. These four techniques turn the checklist into a *cinematic*:

### 1. Gossip that changes by quest status
Give the questgiver gossip lines ([Eluna](#05-lua)) that react to where the player is. The key call is
`player:GetQuestStatus(questId)` — branch your dialogue on its return (none / incomplete / complete /
rewarded). This is the single biggest "feels alive" upgrade. Full version:
[06-story-gossip.lua](files/06-story-gossip.lua).

```lua
local NPC, Q_DEN = 900200, 800012
RegisterCreatureGossipEvent(NPC, 1, function(event, player, creature)
    local s = player:GetQuestStatus(Q_DEN)
    if s == 3 then        -- INCOMPLETE: hint
        creature:SendUnitSay("The den lies north, $N. Be careful.", 0)
    elseif s == 5 then    -- REWARDED: celebrate
        creature:SendUnitYell("You did it! The pack is broken!", 0)
    end
    player:GossipComplete()
end)
```

**`GetQuestStatus` returns a number** — and the lesson above uses `3` and `5` without spelling them out.
Here is the full 3.3.5 `QuestStatus` enum so your branches are correct. These are the values both cores
return (they share the same enum order):

| Value | Constant | Means | Use it to… |
|---|---|---|---|
| `0` | `QUEST_STATUS_NONE` | player has never had this quest | offer it / show breadcrumb gossip |
| `1` | `QUEST_STATUS_COMPLETE` | objectives done, **not yet turned in** | show the "?" turn-in line; nudge "come back to me" |
| `2` | `QUEST_STATUS_UNAVAILABLE` | exists but player can't take it (level/prereq) | hint at the gate ("come back at 80") |
| `3` | `QUEST_STATUS_INCOMPLETE` | accepted, objectives **not** done | give in-progress hints |
| `4` | `QUEST_STATUS_AVAILABLE` | offerable right now (rarely seen from this call) | — |
| `5` | `QUEST_STATUS_REWARDED` | turned in **and** rewarded (finished) | celebrate / unlock post-quest content |
| `6` | `QUEST_STATUS_FAILED` | timed/escort quest failed | offer a retry line |

> ⚠️ **`COMPLETE` (1) ≠ `REWARDED` (5).** `1` means *objectives met but not handed in*; `5` means *fully
> finished*. A "have you done my quest yet?" check almost always wants `5`, not `1`. Mixing these up is the
> #1 reason story gossip "doesn't trigger." Also note Eluna also exposes `player:HasQuest(id)`,
> `player:GetQuestLevel(id)` and `player:IsQuestComplete(id)` if you'd rather not compare raw numbers.

### 2. Gate availability with the `conditions` table
The `conditions` table can hide a quest (or a gossip option) until requirements are met — level, rep, a
prior quest, a worn item, anything. Example: only offer the finale at level 80+:

```sql
DELETE FROM conditions WHERE SourceTypeOrReferenceId = 19 AND SourceEntry = 800012;
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceEntry, ConditionTypeOrReference, ConditionValue1, ConditionValue2, Comment)
VALUES (19, 800012, 4, 80, 0, 'Den of the Dire only at level 80+');
-- 19 = QUEST_AVAILABLE source; 4 = LEVEL condition. .reload conditions to apply.
```

**The two numbers that matter** in a quest `conditions` row are the *source type* (what you're gating) and
the *condition type* (the test). The quest-relevant ones:

| `SourceTypeOrReferenceId` | Gates… |
|---|---|
| `19` | **CONDITION_SOURCE_TYPE_QUEST_AVAILABLE** — whether the quest can be *offered* at all |
| `20` | quest "show mark" / accept availability (TC variant; on AC use `19`) |
| `14` | **GOSSIP_MENU** — a whole gossip menu's visibility |
| `15` | **GOSSIP_MENU_OPTION** — a single gossip option (e.g. hide "I'll do it" until prereqs met) |

| `ConditionTypeOrReference` | Test (`ConditionValue1/2/3`) |
|---|---|
| `4` | `LEVEL` — `Value1` = level, `Value2` = `0` equal-or-higher / `1` equal / `2` lower… |
| `2` | `ITEM` — owns `Value1` item, `Value2` count |
| `8` | `QUESTREWARDED` — has finished quest `Value1` (gate on a *different* questline) |
| `9` | `QUESTTAKEN` — currently has quest `Value1` in log |
| `5` | `REPUTATION_RANK` — faction `Value1`, rank bitmask `Value2` |
| `6` | `TEAM` — `Value1` = `469` Alliance / `67` Horde |
| `25` | `QUEST_NONE` — has *never* taken quest `Value1` (hide breadcrumbs) |

So "only show the finale's gossip option once Quest 2 is rewarded" is source `15` (gossip option) +
condition `8` (QUESTREWARDED) + `Value1 = 800011`. The full condition type list lives in
[Phasing & Conditions](#13-phasing-conditions).

### 3. Scripted "cutscene" beats with Eluna
Hook quest events for drama: on **accept**, spawn an ambush or make the NPC yell and walk a path; on
**reward**, play a victory line. The downloadable Lua spawns two wolf adds when the player accepts the
finale:

```lua
local function OnQuestAccept(event, player, creature, quest)
    if quest == 800012 then
        creature:SendUnitYell("Then go -- but you will not walk in unopposed!", 0)
        local x, y, z, o = player:GetLocation()
        player:SpawnCreature(900100, x+3, y+3, z, o, 8, 60000)  -- TEMPSUMMON_TIMED_DESPAWN
        player:SpawnCreature(900100, x-3, y-3, z, o, 8, 60000)
    end
end
RegisterCreatureEvent(900200, 32, OnQuestAccept)  -- 32 = ON_QUEST_ACCEPT (verify id on your Eluna build)
```

For non-trivial movement/yell sequences, [SmartAI](#08-smartai) is often cleaner than Eluna — it has
purpose-built escort and waypoint actions.

### 4. Phasing — the same spot, changed by your progress
Phasing shows different NPCs/objects to a player based on quest state, so the world *reacts* to the story:
the burning village before your quest, the rebuilt one after. On 3.3.5 this is done with `phaseMask` on
spawns plus a `conditions`/Eluna toggle of the player's phase. See [Phasing & Conditions](#13-phasing-conditions)
for the full how-to. It's the most advanced beat, but it's what makes a zone feel like it has a timeline.

> 💡 **Story = these four layered on a chain.** A chain gives order; gossip + conditions make NPCs
> respond; scripted beats add drama; phasing changes the world. You rarely need all four — but each one
> you add makes it feel less like a database and more like a place.

---

## The whole-zone workflow

1. **Outline** the arc on paper: 3–6 beats — who, where, what, why. Story before SQL.
2. **Build the cast** — custom NPCs ([Custom Creature](#04-creature)) for questgivers, targets, the villain.
3. **Write the quests** in [Keira3](https://github.com/azerothcore/Keira3) or SQL (this lesson), chained
   with `PrevQuestID` / `ExclusiveGroup`.
4. **Layer the story** — gossip + `conditions` + Eluna/SmartAI beats ([Eluna](#05-lua), [SmartAI](#08-smartai)).
5. **Reward** with custom items ([Custom Item](#03-item)), rep, spells, or a title.
6. **Package it** as a [module](#16-modules) so it installs cleanly and is shareable.
7. **Test the full path** on your dev server start-to-finish; then ship: SQL via `server-deploy/sql`, Lua
   via `server-deploy/lua`, any client art via `patch-MOD.MPQ` (pushed by the launcher).

> ⚠️ **Always test the chain end-to-end with a fresh character.** A wrong `PrevQuestID` or a missing
> `creature_questender` link is invisible until a player gets stuck mid-chain with no way forward.

---

## Troubleshooting — "I made the quest and it didn't work"

| Symptom | Likely cause | Fix |
|---|---|---|
| NPC shows **no `!`** at all | `npcflag` doesn't include `2`, or no `creature_queststarter` row | `UPDATE creature_template SET npcflag = npcflag \| 2 …` then `.reload creature_template`; verify the starter row exists |
| `!` shows but quest is **greyed/unavailable** | `MinLevel`/`conditions` gate not met, or `AllowableRaces`/class excludes your char | check your char's level/race; `.quest add <id>` to confirm the row itself is valid; review `conditions` rows |
| INSERT fails: **`Unknown column 'AllowableClasses'`** (or similar) | SQL written for the wrong core (AC vs TC column names) | rename to your core's column (`AllowableClasses`↔`RequiredClasses`, `StartItem`↔`SourceItemId`) — see the AC/TC table |
| Kill objective **never increments** | `RequiredNpcOrGo` has the wrong/trash entry, or you used a negative value for a creature | creature = **positive** entry, gameobject = **negative**; make sure you're killing the listed *entry*, not look-alike trash |
| Collect quest can't be completed — **item never drops** | item not on `creature_loot_template`, or `QuestRequired=1` but no `RequiredItemId` link | add the loot row (step 0 above); confirm `RequiredItemId1` matches the item id |
| Quest 2 **never appears** after finishing Quest 1 | `PrevQuestID` typo, or the prior quest was only *completed* not *rewarded* | `PrevQuestID` checks **rewarded** status; finish (turn in) Quest 1 fully; double-check the id |
| Changes to text/rewards **don't show up** after editing | edited the DB but didn't reload, or the player **already has the quest** in their log | `.reload quest_template`; abandon + re-take the quest (logged quests cache their text) |
| Gossip story lines **never trigger** | comparing against the wrong `GetQuestStatus` value (`1` vs `5`), or wrong menu/event id | use the QuestStatus table above; `5` = finished, not `1`; verify the gossip/event id on your Eluna build |
| `conditions` row added but quest still shows | `conditions` doesn't re-evaluate for **already-offered** quests; or wrong `SourceTypeOrReferenceId` | `.reload conditions`, then re-open the NPC; confirm source type `19` and the right condition type |
| Choice-reward window doesn't appear / gives item automatically | only **one** `RewardChoiceItemID` filled (one choice auto-grants), or used `RewardItem` (guaranteed) instead | a *choice* needs **2+** `RewardChoiceItemID` slots filled |
| Turn-in window is empty / can't hand in | NPC has no `creature_questender` row, or it's a different NPC than the starter | add the ender row for that NPC entry; `.reload creature_questender` |
| Daily/repeatable can only be done **once** | set only `Flags` `4096` but forgot the repeatable bit, or vice-versa | daily = `Flags` `4096`; plain repeatable = `SpecialFlags` `1`; weekly = `Flags` `32768` |

---

## Common mistakes & gotchas

- **Reload ≠ restart, but neither re-pushes text to a quest already in someone's log.** `.reload quest_template`
  loads your new rows into the server, but a character who *already accepted* the quest keeps the cached
  title/objectives/text until they abandon and re-take it. Always test text edits on a character that hasn't
  taken the quest yet.
- **Positive = creature, NEGATIVE = gameobject** in `RequiredNpcOrGo`. The most common single-quest bug.
- **`COMPLETE` (1) vs `REWARDED` (5).** Story/gossip checks almost always want `5`. `PrevQuestID` also keys
  off *rewarded*, not merely completed — a player who has objectives done but hasn't turned in won't unlock
  the next quest.
- **AC vs TC column names** (`AllowableClasses`/`RequiredClasses`, `StartItem`/`SourceItemId`). A single wrong
  name rejects the *entire* INSERT, so the quest silently never exists.
- **`RewardXPDifficulty` is a 0–8 *index*, not raw XP.** Putting `40000` there does nothing sensible. For
  zero XP use `RewardXPMultiplier = 0` (AC).
- **Money is copper.** `RewardMoney = 5000` is 50 silver, not 5000 gold. Negative money is a *cost* (rare,
  but legal).
- **One choice item = no choice.** A choose-your-reward needs at least two `RewardChoiceItemID` slots; a
  single filled slot just auto-grants it like a guaranteed reward.
- **The questgiver isn't always the questender.** Deliver quests start at NPC A and end at NPC B — you need
  a `creature_queststarter` row on A and a `creature_questender` row on B. Forgetting B = unturn-inable.
- **`QuestSortID` sign matters.** Positive = an `AreaTable.dbc` zone id; negative = a category (e.g. `-22`
  Cooking). A wrong positive value files the quest under the wrong zone in the log.
- **Custom-id ranges.** Keep quests in a high unused band (this course uses `800000+`). A clash with a
  Blizzard or imported-module quest id can break *both*.
- **`conditions` are signed/typed exactly.** `ConditionValue1/2/3` meanings depend on `ConditionTypeOrReference`
  — a level condition's `Value2` is a comparison mode, not a second level. Read the type before filling values.
- **Bitmask, not value.** `Flags`, `SpecialFlags`, `AllowableRaces`, `AllowableClasses`, `RequiredFactionId`
  rank are all bitmasks — you **add** bits (daily+repeatable, two races), you don't pick one.
- **Spawn the targets.** A `creature_template` with no spawns in `creature` means your kill quest has nothing
  to kill. Template ≠ spawn.

---

## FAQ

**Q: My quest works but gives a "you cannot complete this quest" error on turn-in. Why?**
A: The objectives aren't actually met server-side. Most often the collect item isn't being counted — either
it isn't flagged as the quest item (`RequiredItemId`) or the item the player holds is a *different* entry
than the one in `RequiredItemId`. For kill quests, the credit creature's entry must match `RequiredNpcOrGo`.

**Q: How do I make a quest that completes just by talking to an NPC (no kill/collect)?**
A: Set `QuestType = 0` (auto-complete) and either make the target NPC the `creature_questender`, or use an
Eluna gossip option that calls `player:CompleteQuest(id)`. See the talk-to recipe in *Every quest type* and
[Eluna Scripting](#05-lua).

**Q: How do I reset a quest I already did, to test it again?**
A: GM commands: `.quest remove <id>` clears it from your log/history so you can re-take it. For a quest still
in progress, abandon it in the quest log. `.quest add` / `.quest complete` let you skip straight to the
turn-in while testing.

**Q: Do quest text and titles need a client-side patch (DBC/MPQ)?**
A: **No.** Unlike spells, items' display names, or new creatures' models, `quest_template` text is sent from
the *server* to the client at runtime. You can write/edit quests with **server-only** changes — no MPQ, no
client restart, players just need to re-open the questgiver. (Custom *items rewarded* by the quest may need
their own client patch — see [Custom Item](#03-item).)

**Q: Why does my breadcrumb / next quest keep showing after I've done it?**
A: A breadcrumb should vanish once the real quest is taken or done — on AC set `BreadcrumbForQuestId` to the
target quest. If you're faking it with chain links, gate the breadcrumb's *availability* with a `conditions`
row using condition type `25` (QUEST_NONE) or `8` (QUESTREWARDED) so it hides after the player progresses.

**Q: Can two different NPCs offer the same quest? Can one NPC offer many?**
A: Yes to both. `creature_queststarter` is a many-to-many link table — insert one row per (NPC, quest) pair.
Several NPCs can start the same quest, and one NPC can start dozens. Same for `creature_questender`.

**Q: How do I make a daily that pays gold instead of XP at level 80?**
A: Set `Flags` to include `4096` (daily), give `RewardMoney`/`RewardBonusMoney` (the bonus pays at max
level), and `RewardXPDifficulty` low or `RewardXPMultiplier = 0`. Max-level characters then receive
`RewardBonusMoney` in place of XP automatically.

**Q: My escort/timed quest never fails when the player dies or runs out of time. Why?**
A: Timed needs `LimitTime` (seconds) **and** `SpecialFlags` `16`. "Fail on death" needs `Flags` `1`
(STAY_ALIVE). The escort *movement* itself is driven by [SmartAI](#08-smartai) or Eluna — the quest row only
defines the win/fail conditions, not the walking.

---

## Tools

| Tool | Use |
|---|---|
| **[Keira3](https://github.com/azerothcore/Keira3)** | the visual `quest_template` editor — dropdowns + tooltips for every column; writes the SQL |
| **HeidiSQL / MySQL Workbench** | run/inspect the SQL directly; quick fixes to a single column |
| **Eluna** ([05-lua](#05-lua)) | story-aware gossip, scripted accept/reward beats, talk-to completion |
| **SmartAI** ([08-smartai](#08-smartai)) | escort paths, timed waypoint yells, ambushes without code |
| **`conditions` table** ([13-phasing-conditions](#13-phasing-conditions)) | gate quests/gossip on level, rep, prior quests |
| **`.quest` GM commands** | `.quest add/complete/remove <id>` to test a quest without grinding it |
| **AzerothCore / TrinityCore wikis** | the authoritative per-column reference |

> 💡 **GM test commands:** `.quest add 800012` force-adds a quest, `.quest complete 800012` marks
> objectives done, `.quest remove 800012` clears it — so you can test the turn-in and rewards instantly
> without killing 8 wolves each time.

---

## Things to try
- **A daily** — set `Flags` to include `4096` and `SpecialFlags` `1`; watch it reset at the daily reset.
- **A choice reward** — give a quest two `RewardChoiceItemID`s (a caster vs melee weapon) and pick in-game.
- **A branch** — two quests sharing a positive `ExclusiveGroup`; take one and watch the other lock.
- **A talk-to quest** — `QuestType = 0` + an Eluna gossip option that calls `player:CompleteQuest(id)`.
- **Phased reaction** — flip the player's phase on turn-in so a ruined building "rebuilds" ([13](#13-phasing-conditions)).
- **A title reward** — set `RewardTitle` to a CharTitles.dbc id and earn a custom suffix.

---

## Your questline checklist
- [ ] Each quest has a unique `ID` in your custom range; `QuestType = 2` (or `0` for auto-complete)
- [ ] `LogTitle`, `LogDescription`, `QuestDescription`, `QuestCompletionLog` all written
- [ ] Objective columns set correctly (creature = positive, **gameobject = negative**, items = `RequiredItemId`)
- [ ] Reward set: item/choice/money/XP/rep/spell/title as intended
- [ ] Chain wired: `PrevQuestID` (and `NextQuestID`/`RewardNextQuest` for auto hand-off)
- [ ] `creature_queststarter` **and** `creature_questender` linked for every quest
- [ ] Questgiver `npcflag` includes `2` (set to `3` for gossip + questgiver)
- [ ] `conditions` added if you need to gate availability; `.reload conditions` run
- [ ] Story layer added (gossip by `GetQuestStatus`, scripted beats) where it earns its keep
- [ ] All four reload commands run; **full chain tested on a fresh character**

---

## ✅ You learned
- A quest = a `quest_template` row + `creature_queststarter`/`questender` links (or the gameobject
  equivalents; **negative entry = gameobject**).
- The **full `quest_template` column reference** — identity, text, objectives, the complete reward set,
  chaining (`PrevQuestID`/`NextQuestID`/`ExclusiveGroup`), `LimitTime`, and the `Flags`/`SpecialFlags`
  bitmasks — each with what it does and why.
- **Every quest type** (kill, collect, use-object, talk-to, escort, timed, daily, weekly, repeatable, PvP,
  explore, auto-complete) and the exact columns that define each.
- How to turn a chain into a **story** with status-aware gossip, the `conditions` table, Eluna/SmartAI
  scripted beats, and phasing — demonstrated in a full 3-quest worked example you can download and run.
- The end-to-end **authoring workflow** and the GM commands and tools (Keira3) that make it fast.

🎉 **You've finished the core content path.** You can build models/textures, register them via DBC, create
items and creatures, script behavior, and now tell a full chained story — and ship all of it to players.
From here, package it as a [module](#16-modules) and keep it healthy with [Performance & Scaling](#34-performance).

Next: [Vendors & Loot](#07-vendors-loot) — stock shops and fill those quest drops.
