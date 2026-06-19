<!-- pass2-complete -->
# Achievements, Titles & Factions

Three reward systems that give players a reason to keep logging in: **achievements** to chase, **titles** to
show off, and **reputations** to grind toward gated gear. All three are driven by **DBC files** (client +
server) with a thin layer of **SQL/Eluna** glue on the server. This lesson is the complete map — every column
that matters, the full criteria-type and standing tables, how to grant each reward four different ways, and
how to gate a vendor behind reputation — with worked, copy-paste examples.

⬇ Downloads: [worked SQL example](files/23-achievements-titles-factions-example.sql) ·
[Eluna grant helpers](files/23-achievements-titles-factions-grant.lua) ·
[achievement_reward SQL (no-Eluna grant)](files/23-achievements-titles-factions-achievement-reward.sql) ·
[C++ AchievementScript reward](files/23-achievements-titles-factions-achievement-script.cpp)

![Achievement.dbc and Achievement_Criteria.dbc feed the achievement panel; CharTitles.dbc supplies titles; Faction.dbc and FactionTemplate.dbc drive reputation and creature hostility; all are granted via quests, kills, achievements or Eluna and can gate vendors](assets/23-achievements-titles-factions.svg)

> **The one idea to hold onto:** the *definitions* live in **DBC** (so the client and server must agree on the
> exact same files), and the *granting* happens on the **server** (SQL columns or Eluna calls). Edit a DBC →
> ship it to both sides. Grant a reward → that's a server-side change only. Mixing those up is the #1 cause of
> "it works for me but players see nothing."

> 💡 New to DBCs? Read [Engine Setup](#01-engine) for where `data/dbc/` lives and how the client/server split
> works, and [Custom Items](#03-item) / [Custom Creatures](#04-creature) for the DBC-editing workflow. This
> lesson assumes you can open a `.dbc` in **WDBX Editor**, add a row, and ship it to `Data/` (client) and
> `data/dbc/` (server).

---

## How the pieces fit together
| File / table | Side | Role |
|---|---|---|
| `Achievement.dbc` | client + server | the achievement: name, description, points, icon, category, reward text |
| `Achievement_Criteria.dbc` | client + server | one+ rows per achievement: *what you must do* to earn it |
| `Achievement_Category.dbc` | client + server | the tree headings ("General", "Quests", your custom tab) |
| `CharTitles.dbc` | client + server | each title's display text (`%s` = player name) and its `Mask_ID` |
| `Faction.dbc` | client + server | the reputation faction: name, `ReputationIndex`, base standings |
| `FactionTemplate.dbc` | client + server | friend/enemy masks; what `creature_template.faction` points at |
| `ItemExtendedCost.dbc` | client + server | optional rep-requirement + cost rows for vendor items |
| `quest_template` (SQL) | server | grants rep / titles on turn-in |
| `creature_onkill_reputation` (SQL) | server | grants rep on kills |
| `npc_vendor` + `conditions` (SQL) | server | sells items, gated by rep |
| `achievement_reward` (SQL) | server | the **real** auto-grant on completion: title/item/mail/spell (no Eluna needed) |
| `achievement_criteria_data` (SQL) | server | extra server-side rules for *scripted* criteria (e.g. "while wearing X") |
| `character_achievement` / `_progress` (SQL, **characters** DB) | server | per-character earned + in-progress counters |
| `character_reputation` (SQL, **characters** DB) | server | per-character raw standing per faction |
| `character_titles` *(see note)* | server | titles are stored as a **bitmask on `characters`**, not a side table in 3.3.5 |

> ⚠️ **DBC = both sides, identical bytes.** If your server `Achievement.dbc` has a row the client's copy
> doesn't, the player simply won't see it (or the client may behave oddly). Always copy the *same* edited DBC
> into the client `Data/` patch (an MPQ — see [Packaging](#16-modules)) and the server `data/dbc/`.

---

## Part 1 — Custom Achievements

An achievement is two linked DBC rows: the **achievement** (what shows in the panel) and one or more
**criteria** (what the engine watches for). When every criterion is met, the core records the completion,
fires the reward, and (if you set one) flips a hidden completion flag the client can read.

### Achievement.dbc — the columns that matter
| Column | What it does | Why / example |
|---|---|---|
| `ID` | unique achievement id | the number everything else references; pick a high free number (e.g. `9000`) |
| `Faction` | -1 both, 0 Horde, 1 Alliance | `-1` for a server-wide achievement |
| `Instance_Id` | map id it's tied to, or `-1` | `-1` for non-dungeon achievements |
| `Supercedes` | id this replaces in a chain | e.g. "Kill 50" supersedes "Kill 10" so only the latest shows |
| `Title_Lang` (Name) | the achievement name | `"Cheeky Champion"` — the bold line in the panel |
| `Description_Lang` | the description text | `"Reach exalted with the Cheeky Vanguard."` |
| `Category` | `Achievement_Category.dbc` id | which tab/heading it sits under |
| `Points` | achievement points awarded | shows on the player's total; cosmetic but players chase it |
| `Ui_Order` | sort order within the category | lower = higher in the list |
| `Flags` | behaviour bits | `0` normal; bits exist for "counter", "hidden", "account-wide" (see below) |
| `IconID` | `SpellIcon.dbc` id | the artwork shown; reuse any existing icon id |
| `Reward_Lang` | the *reward text* shown in the tooltip | `"Title: the Cheeky"` — purely descriptive text, NOT the actual grant |
| `Minimum_Criteria` | how many criteria are needed | `0` = ALL of them; `1` = any one (great for "do X **or** Y") |
| `Shares_Criteria` | id whose criteria are reused | rarely needed |

> 💡 **`Reward_Lang` is just text.** Writing "Title: the Cheeky" there does NOT grant the title — it only
> *tells the player* what they'll get. The actual grant is done by the achievement-reward system, a quest, or
> Eluna (Part 4). Beginners constantly trip on this.

Common `Flags` bits (combine by adding): `0x01` counter (tracks a number, never "completes"), `0x02` hidden
until earned, `0x04` play no toast, `0x10000` account-wide. Leave `Flags = 0` for a normal, visible,
per-character achievement.

### Achievement_Criteria.dbc — the columns
| Column | What it does | Why / example |
|---|---|---|
| `ID` | unique criteria id | its own number, separate from the achievement id |
| `Achievement_Id` | the parent achievement `ID` | links this criterion to its achievement |
| `Type` | **what kind of progress** is tracked | the big one — see the table below |
| `Asset_Id` | the target of the type | e.g. the creature id for "kill creature", the quest id for "complete quest" |
| `Quantity` | how many are required | `10` for "kill 10", `80` for "reach level 80" |
| `Start_Event` / `Start_Asset` | optional timer start | for timed achievements ("do X within N seconds") |
| `Fail_Event` / `Fail_Asset` | optional fail trigger | "...without dying" style criteria |
| `Timer_Start_Event` / `Timer_Time` | the time limit | for speed-run achievements |
| `Ui_Order` | order in the criteria list | cosmetic |
| `Description_Lang` | per-criterion text | shown under the achievement ("Kill 10 wolves") |

### Achievement_Criteria `Type` values (the reference)
This is the heart of achievements — `Type` decides what the engine counts, and `Asset_Id`/`Quantity` say
which target and how many. The most useful 3.3.5 types:

| Type | Meaning | `Asset_Id` = | `Quantity` = | Example |
|---|---|---|---|---|
| `0` | KILL_CREATURE | creature entry | # kills | kill 10 of creature 90040 |
| `5` | REACH_SKILL_LEVEL | skill id | skill value | reach 450 Mining |
| `7` | REACH_LEVEL | (ignored) | level | reach level 80 |
| `8` | COMPLETE_ACHIEVEMENT | achievement id | 1 | a "meta" that needs another achievement |
| `9` | COMPLETE_QUEST_COUNT | (ignored) | # quests | complete 100 quests total |
| `11` | COMPLETE_QUESTS_IN_ZONE | zone id | # quests | finish all quests in your zone |
| `14` | COMPLETE_DAILY_QUEST_DAILY | (ignored) | days | dailies N days in a row |
| `15` | COMPLETE_BATTLEGROUND | map id | 1 | win/complete a BG |
| `19` | COMPLETE_DUNGEON_ENCOUNTER | encounter | 1 | down a specific boss |
| `23` | FALL_WITHOUT_DYING | (ignored) | distance | survive a big fall |
| `26` | DEATH_AT_MAP / DEATH | map id | # | "die N times" troll achievements |
| `28` | CAST_SPELL (do emote/spell) | spell id | # casts | cast a spell N times |
| `29` | BG_OBJECTIVE_CAPTURE | objective | # | capture flags |
| `33` | HONORABLE_KILL_AT_AREA | area id | # | PvP-zone kills |
| `34` | HONORABLE_KILL | (ignored) | # | total HKs |
| `36` | OWN_ITEM | item id | # | own/collect an item |
| `37` | WIN_RATED_ARENA | (ignored) | # | arena wins |
| `41` | USE_ITEM | item id | # | use a consumable N times |
| `42` | LOOT_ITEM | item id | # | loot a specific item |
| `43` | EXPLORE_AREA | area (worldmap) | 1 | discover an area |
| `45` | OWN_BANK_SLOT | (ignored) | # | buy bank slots |
| `46` | GAIN_REPUTATION | faction id | rep amount | reach a standing with a faction |
| `47` | GAIN_EXALTED_REPUTATION | (ignored) | # factions | be Exalted with N factions |
| `49` | EQUIP_ITEM | item id | 1 | equip a specific item |
| `51` | LOOT_MONEY | (ignored) | copper | loot N total money |
| `52` | KILL_CREATURE_TYPE | creature type | # | kill N Undead, etc. |
| `54` | HIGHEST_HIT_DEALT | (ignored) | damage | crit for N |
| `56` | OWN_RANK (HK rank) | (ignored) | rank | reach a PvP rank |
| `57` | OWN_ITEMS (currency-ish) | item id | # | hold N of an item |
| `62` | QUEST_REWARD_GOLD | (ignored) | copper | earn N gold from quests |
| `67` | LOOT_MONEY (alt) | (ignored) | copper | money looted |
| `69` | EQUIP_ITEM_IN_SLOT | inv slot | 1 | equip something in a slot |

> 💡 The full, authoritative list (every type id) is on
> [wowdev.wiki — Achievement_Criteria](https://wowdev.wiki/DB/Achievement_Criteria). When in doubt, find an
> existing Blizzard achievement that does what you want and copy its `Type`.

### Building one, step by step
1. **`Achievement.dbc`** — add a row. Set `ID = 9000`, `Faction = -1`, `Instance_Id = -1`,
   `Title_Lang = "Cheeky Champion"`, `Description_Lang`, a `Category`, `Points = 10`, `IconID` (reuse one),
   `Minimum_Criteria = 0`, `Flags = 0`. **Write down `9000`.**
2. **`Achievement_Criteria.dbc`** — add a row: `ID = 50000`, `Achievement_Id = 9000`, `Type = 46`
   (GAIN_REPUTATION), `Asset_Id = 2100` (your faction id), `Quantity = 42000` (Exalted). For a "kill 10 of
   creature 90040" instead: `Type = 0`, `Asset_Id = 90040`, `Quantity = 10`.
3. **(Optional) `Achievement_Category.dbc`** — add your own tab so custom achievements group together;
   reference its id from the achievement's `Category`.
4. **Ship both DBCs** to client `Data/` (in your MPQ patch) **and** server `data/dbc/`. Restart worldserver
   and relaunch the client.
5. **Wire the reward** (Part 4) — a title/item via the reward system or Eluna.

> 📸 *Screenshot slot: the custom achievement showing in the in-game Achievements panel with its icon and
> points -> save as assets/shots/23-achievements-titles-factions-panel.png*

> ⚠️ **Reusing an existing `ID` corrupts progress.** Always pick a fresh, high achievement id and a fresh
> criteria id. Overwriting a Blizzard row can break that achievement for everyone and confuse the
> `character_achievement` table.

### Verifying & resetting
- In-game (GM): `.achievement add 9000` to force-grant it, `.reset achievements` to wipe your achievement
  progress for clean re-testing.
- Progress is stored per character in `character_achievement` and `character_achievement_progress` (world…
  actually the **characters** DB). Delete those rows for a char to fully reset a single achievement.

### Core differences
- **AzerothCore** and **TrinityCore** both read the same DBC layout for 3.3.5; the criteria `Type` ids are
  identical.
- The **command** to grant differs slightly by build: both support `.achievement add <id>`; TrinityCore also
  has `.achievement add all` (use with care).
- A few cores have a build option to load achievement data partly from SQL (`achievement_criteria_data` for
  *scripted* criteria like "while wearing X"). DBC is still the source of truth for the criteria *list*.

### The reward system — `achievement_reward` (grant WITHOUT Eluna)

The lesson keeps saying "the achievement-reward system." Here it is concretely. Both cores read a world-DB
table named **`achievement_reward`** that auto-grants a title, item (by mail), and/or a learned spell **the
moment the achievement completes** — no scripting required. This is the Blizzlike path and you should prefer
it over Eluna for simple "earn achievement → get title/item" rewards.

| Column | What it does | Why / example |
|---|---|---|
| `ID` | the `Achievement.dbc` id to attach the reward to | `9000` — same number as your achievement |
| `TitleA` | title `Mask_ID` granted to **Alliance** | `200` (use the same value in both for a faction-neutral title) |
| `TitleH` | title `Mask_ID` granted to **Horde** | `200`; set to `0` if no title |
| `ItemID` | item mailed to the player | `90060`; `0` for none. **Delivered by in-game mail, not directly to bags** |
| `Sender` | creature entry used as the mail's "from" | any creature id; cosmetic name on the mail |
| `Subject` | mail subject line | `"Cheeky Vanguard Reward"` |
| `Text` | mail body | flavour text |
| `MailTemplateID` *(TC)* | `MailTemplate.dbc` id for a fancy template | TrinityCore only; AC uses `Subject`/`Text` |

> ⚠️ **Column-name drift between cores.** AzerothCore's column is **`Sender`**; on some TrinityCore builds the
> mail-sender column is **`SenderCreature`** and there is an extra `MailTemplateID`. If your import errors on
> an "unknown column," dump the live schema first: `SHOW COLUMNS FROM achievement_reward;` and match exactly.

```sql
-- Auto-grant title 200 + mail item 90060 when achievement 9000 completes.
-- This REPLACES the Eluna OnAchievement handler for simple cases.
DELETE FROM achievement_reward WHERE ID = 9000;
INSERT INTO achievement_reward (ID, TitleA, TitleH, ItemID, Sender, Subject, Text)
VALUES (9000, 200, 200, 90060, 90050, 'Cheeky Vanguard Reward', 'You have earned our highest honour.');
```

Apply with a worldserver **restart** (the reward table is cached at startup; `.reload` does not cover it on
all builds — `.reload achievement_reward` exists on recent AC but is missing on older TC). The full
copy-paste version with the criteria-data scripted-rule example is the downloadable
[achievement_reward SQL](files/23-achievements-titles-factions-achievement-reward.sql).

> 💡 **Three reward paths, when to use which:** (1) `achievement_reward` SQL — Blizzlike, no code, perfect for
> title+item. (2) Eluna `ON_ACHIEVEMENT` (Part 4) — when the reward is dynamic (random loot, broadcast,
> conditional logic). (3) A compiled **C++ `AchievementScript`** (below) — when you ship a module and want the
> logic versioned in source. Pick one; do not grant the same item three times.

### Scripted criteria — `achievement_criteria_data`

Some criteria can't be expressed by `Type` + `Asset_Id` alone — "kill boss X **while wearing** item Y," "do it
**in 25-man** mode," "only count kills **in map** Z." These attach a server-side rule to a *criteria id*:

| Column | What it does | Why / example |
|---|---|---|
| `criteria_id` | the `Achievement_Criteria.dbc` `ID` to gate | `50000` |
| `type` | the rule kind | e.g. `1` = T_CREATURE, `5` = T_PLAYER_DEAD, `13` = T_MAP_DIFFICULTY_VALUE, `21` = T_INSTANCE_SCRIPT |
| `value1` / `value2` | rule parameters | for difficulty: `value1 = 3` (25H), etc. |
| `ScriptName` | a C++ script hook for fully custom logic | only if you compiled a matching `AchievementCriteriaScript` |

This is **optional and advanced** — most custom achievements never need it. DBC remains the source of truth
for the *list* of criteria; this table only adds extra *conditions* to existing criteria rows.

### Granting an achievement on the server — C++ (module path)

If you build a module ([Modules & Packaging](#16-modules)), you can grant an achievement, title, or rep from a
compiled `PlayerScript` / `AchievementScript` instead of Eluna. The downloadable
[C++ AchievementScript reward](files/23-achievements-titles-factions-achievement-script.cpp) shows the
AzerothCore and TrinityCore signatures side by side (they differ — see below) plus
`CompletedAchievement(...)` to force-grant. Build with the usual module rebuild + worldserver restart
([Engine Setup](#01-engine)).

> 💡 **AC vs TC hook signature.** AzerothCore: `void OnAchiComplete(Player* player, AchievementEntry const* achievement)`
> on `AchievementScript`. TrinityCore: the equivalent is `OnAchievementComplete` on `PlayerScript` /
> `AchievementScript` and takes `AchievementEntry const*` too, but include paths and the registration macro
> differ. The downloadable file has both.

---

## Part 2 — Custom Titles

A title is a single row in `CharTitles.dbc`. The text uses a **`%s` placeholder** where the player's name is
substituted, so `"%s the Cheeky"` renders as *"Thrall the Cheeky."* Some titles read better as a prefix:
`"Vanguard %s"` → *"Vanguard Thrall."*

### CharTitles.dbc — the columns
| Column | What it does | Why / example |
|---|---|---|
| `ID` | the title's row id | pick a free high id; used by some grant paths |
| `Name_Lang` | the male/neutral display text, with `%s` | `"%s the Cheeky"` |
| `Name1_Lang` | the female display text (often identical) | `"%s the Cheeky"` |
| `Mask_ID` | the **bit index** used to grant/show it | the number you pass to `.titles add`, Eluna, quests, etc. |

> 💡 **`Mask_ID` vs `ID` — this trips everyone.** The `ID` is just the row number. The `Mask_ID` is the bit
> position in the character's title bitfield (a player "knows" titles as a big bitmask). **Almost every grant
> path wants the `Mask_ID`, not the `ID`.** Keep them the same number when you can to avoid confusion, but
> know which one each tool expects.

### Granting a title — four ways
| How | Command / field | Notes |
|---|---|---|
| **GM command** | `.titles add <Mask_ID>` (and `.titles current <Mask_ID>` to set it active) | fastest for testing; `.titles remove <Mask_ID>` to undo |
| **Quest reward** | `quest_template.RewardTitleId = <Mask_ID>` | auto-granted on turn-in; classic "complete the questline, earn the title" |
| **Achievement reward** | the achievement-reward system, or hook ON_ACHIEVEMENT in Eluna | "earn the achievement, get the title" |
| **Eluna** | `player:SetKnownTitle(maskId)` / `player:UnsetKnownTitle(maskId)` | scriptable on any event (vote reward, boss kill, etc.) |

```sql
-- Grant a title on quest turn-in (server DB only):
UPDATE quest_template SET RewardTitleId = 200 WHERE ID = 90010;  -- 200 = CharTitles Mask_ID
```
```lua
-- Grant a title from Eluna on any event:
player:SetKnownTitle(200)   -- learns the title; the player then picks it in the UI
```

1. Add the `CharTitles.dbc` row; note its `Mask_ID`.
2. Ship the DBC client **and** server; restart/relaunch.
3. Grant it by one of the four paths above.
4. **Verify:** `.titles add <Mask_ID>`, then `/console scriptErrors 1` not needed — just open the character
   sheet → Titles dropdown and confirm your text renders with the name substituted correctly.

> 📸 *Screenshot slot: the Titles dropdown on the character sheet showing the custom "%s the Cheeky" title
> rendered with the player name -> save as assets/shots/23-achievements-titles-factions-title.png*

> ⚠️ **Bit-range limits.** The title bitfield has a finite number of slots in 3.3.5 (the client allocates a
> fixed-size mask, `PLAYER_FIELD_KNOWN_TITLES` = three 64-bit fields ⇒ valid `Mask_ID` roughly **1–192**).
> Don't pick an absurdly high `Mask_ID` — stay in a sane range so the client's bitfield can hold it. If a
> granted title "doesn't show," an out-of-range `Mask_ID` is the usual culprit.

### Where titles are stored, and "known" vs "current"

There is **no `character_titles` table** in 3.3.5. Known titles live as a bitmask in the `chosenTitle` /
`knownTitles` columns on the **`characters`** table (characters DB). Two distinct states matter:

| State | Eluna | GM command | Meaning |
|---|---|---|---|
| **Known** (learned, available in the dropdown) | `player:SetKnownTitle(maskId)` | `.titles add <Mask_ID>` | the title now appears in the character-sheet dropdown |
| **Current** (the one displayed over your head) | `player:SetKnownTitle` then set `PLAYER_CHOSEN_TITLE` | `.titles current <Mask_ID>` | the active title actually shown to others |

A common confusion: a quest's `RewardTitleId` and `achievement_reward.TitleA/H` make the title **known**, but
the player must still **select** it in the UI (or you call `.titles current`) for it to display. "I granted it
but nothing shows over my head" is almost always this — it's known, not current.

> 💡 **`%s` placement and grammar.** `"%s the Cheeky"` → suffix ("Thrall the Cheeky"). `"Vanguard %s"` →
> prefix ("Vanguard Thrall"). The client trims/pads spacing for you; include the space yourself
> (`"%s the Cheeky"`, not `"%sthe Cheeky"`). If `%s` is missing entirely, the name is appended at the end.

---

## Part 3 — Custom Factions & Reputation

Reputation is the long-game progression: kill mobs / do quests for a faction, climb through **standings**, and
unlock rep-gated rewards at the top. Two DBCs drive it: **`Faction.dbc`** (the faction the player gains rep
with, shown in the rep panel) and **`FactionTemplate.dbc`** (who is friendly/hostile to whom — this is what
`creature_template.faction` actually points at).

### The standing ladder
| Standing | Rank id | Raw rep range (cumulative) |
|---|---|---|
| Hated | 0 | -42000 → -6000 |
| Hostile | 1 | -6000 → -3000 |
| Unfriendly | 2 | -3000 → 0 |
| Neutral | 3 | 0 → 3000 |
| Friendly | 4 | 3000 → 9000 |
| Honored | 5 | 9000 → 21000 |
| Revered | 6 | 21000 → 42000 |
| Exalted | 7 | 42000 (cap) |

> 💡 Reputation is stored as **raw points** (-42000 … +42000). "Exalted" = the top 42000. When a quest gives
> `RewardFactionValue1 = 250`, that's 250 *points*, not a standing index. The conditions/standing **bitmask**
> (Part 3, vendor gating) is a *different* numbering — see that table.

### Faction.dbc — the columns
| Column | What it does | Why / example |
|---|---|---|
| `ID` | the faction id | what quests/kills/Eluna reference (e.g. `2100`) |
| `ReputationIndex` | slot in the rep panel (0–127), or `-1` to hide | must be a **unique, unused** index for the bar to appear |
| `ReputationRaceMask[0..3]` | which races see/use this rep | `0` or all-bits = everyone |
| `ReputationClassMask[0..3]` | which classes | usually `0` (all) |
| `ReputationBase[0..3]` | starting rep per race-mask group | e.g. `0` = everyone starts Neutral |
| `ReputationFlags[0..3]` | per-group flags (visible, at-war-able, peace-forced…) | `0x01` visible in panel; `0x02` can declare At War |
| `ParentFactionID` | groups it under a header faction | e.g. all your custom reps under one parent |
| `Name_Lang` | the faction's display name | `"Cheeky Vanguard"` |
| `Description_Lang` | hover text in the rep panel | flavour |

> ⚠️ **`ReputationIndex` must be unique and unused.** Reuse one a Blizzard faction already owns and your bar
> fights with theirs (or doesn't show). The valid range is **0–127**; find a gap (high indices in the 120s are
> usually free in 3.3.5). `-1` makes the faction exist but stay **hidden** from the panel (useful for
> internal/hostility-only factions).

**`ReputationFlags` bits (combine by adding):**

| Bit | Meaning | Why / example |
|---|---|---|
| `0x01` | Visible in the rep panel | set this or the bar never shows |
| `0x02` | Can declare **At War** | lets the player toggle hostility |
| `0x04` | Hidden until first contact | bar appears only after you gain/lose any rep |
| `0x08` | Header / parent only (no own rep) | for `ParentFactionID` groupings |
| `0x10` | Peace forced (cannot be At War) | "always neutral" diplomatic factions |
| `0x20` | Inactive (player can mark it inactive) | declutters the panel |
| `0x80` | Rep gains are **capped** to the configured max | rarely needed for customs |

A normal grindable faction is just `0x01` (visible). Add `0x02` only if you want At-War toggling.

### FactionTemplate.dbc — the columns
`creature_template.faction` does **not** point at `Faction.dbc` — it points at a **FactionTemplate.dbc** row,
which describes how that NPC *relates* to everyone else (and optionally links back to a `Faction.dbc` id for
rep).

| Column | What it does | Why / example |
|---|---|---|
| `ID` | the template id | the number you put in `creature_template.faction` |
| `Faction` | the `Faction.dbc` id this template "belongs to" | links a hostile-mob template to a rep faction so kills can give rep |
| `Flags` | template behaviour bits | e.g. attack-everyone, hostile-to-players |
| `FactionGroup` | which side: Alliance / Horde / Monster / Player | bitmask: `1` player, `2` Alliance, `4` Horde, `8` Monster |
| `FriendGroup` | groups this template is **friendly** to | a bitmask of FactionGroup bits |
| `EnemyGroup` | groups this template is **hostile** to | set the player bit to make a mob aggressive |
| `Friend[0..3]` | specific friendly `Faction.dbc` ids | fine-grained allies |
| `Enemy[0..3]` | specific hostile `Faction.dbc` ids | fine-grained foes |

| Useful ready-made templates (ship with the client) | Behaviour |
|---|---|
| `35` | Friendly to everyone (great for vendors/quest-givers) |
| `7` | "Creature" generic neutral |
| `14` | Generic hostile monster (attacks players of both factions) |
| `1665` / `1666` | Generic Alliance / Horde NPC |

> 💡 You usually need **two** templates for a custom faction's mobs: one for **friendly** NPCs (vendors,
> quest-givers — point them at `35` or a custom friendly template) and one for **hostile** mobs you kill for
> rep (a template whose `EnemyGroup` includes the player bit and whose `Faction` = your `Faction.dbc` id so
> kills count).

### Granting reputation — the four paths
| How | Field / call | Notes |
|---|---|---|
| **Quest turn-in** | `quest_template.RewardFactionId1` + `RewardFactionValue1` | up to 5 factions per quest (`…Id1..Id5`); value is **raw points** |
| **Creature kills** | `creature_onkill_reputation` table | per-creature rep on death; `RewOnKillRepFaction1` = `Faction.dbc` id |
| **Eluna** | `player:ModifyReputation(faction, n)` (add) / `player:SetReputation(faction, n)` (absolute) | scriptable on any event |
| **GM command** | `.modify reputation <factionId> <amount>` | testing only |

```sql
-- Quest grants 250 raw rep with faction 2100 on turn-in:
UPDATE quest_template
SET RewardFactionId1 = 2100, RewardFactionValue1 = 250
WHERE ID = 90010;

-- 15 rep per kill of creature 90040:
INSERT INTO creature_onkill_reputation
  (creature_id, RewOnKillRepFaction1, RewOnKillRepValue1, IsTeamAward1, TeamDependent)
VALUES (90040, 2100, 15, 0, 0);
```

> 💡 **Where rep is stored:** per character in `character_reputation` (the **characters** DB), keyed by
> `faction` (the `Faction.dbc` id) with a `standing` (raw points) and `flags`. Inspect it there if rep "isn't
> moving" — confirm the faction id matches your DBC row.

### Rep-gated rewards — two ways to lock a vendor item
This is the payoff: "reach Exalted with the Cheeky Vanguard to buy their mount." Two implementations:

**A) The `conditions` table (flexible, core-agnostic).** Attach a reputation condition to the vendor item.
`SourceTypeOrReferenceId = 15` (NPC_VENDOR), `ConditionTypeOrReference = 5` (REPUTATION_RANK),
`ConditionValue1 = Faction.dbc id`, `ConditionValue2 = a standing bitmask`:

| Standing | Bit value (for the conditions bitmask) |
|---|---|
| Hated | 1 |
| Hostile | 2 |
| Unfriendly | 4 |
| Neutral | 8 |
| Friendly | 16 |
| Honored | 32 |
| Revered | 64 |
| Exalted | 128 |

Add bits to allow several: `192` = Revered **or** Exalted; `224` = Honored/Revered/Exalted.

```sql
INSERT INTO conditions
  (SourceTypeOrReferenceId, SourceGroup, SourceEntry, ConditionTypeOrReference, ConditionValue1, ConditionValue2, Comment)
VALUES
  (15, 90050, 90060, 5, 2100, 128, 'Cheeky Vanguard reward: Exalted only');  -- vendor 90050, item 90060
```

> ⚠️ **Three different standing numbers — don't mix them.** Storage/quest values are **raw points**
> (-42000…+42000). `ItemExtendedCost.RequiredFactionStanding` is the **0–7 rank** (0 Hated … 7 Exalted). The
> `conditions` `ConditionValue2` is a **bitmask** (1,2,4,8,16,32,64,128). Putting `128` in an ItemExtendedCost
> standing field (or `7` in a conditions bitmask) is a very common, very confusing gating bug.

**B) `ItemExtendedCost.dbc` (the Blizzlike way).** Create an `ItemExtendedCost.dbc` row with a
`RequiredFactionId` + `RequiredFactionStanding` (the **0–7** rank — `7` = Exalted), note its id, then set
`npc_vendor.ExtendedCost` to that id.
The item appears in the list but stays **greyed-out** until the player hits the rank — exactly like a real
faction quartermaster. Use this when you want the proper "reputation required" tooltip; use the `conditions`
route when you want the item hidden entirely until eligible.

**`ItemExtendedCost.dbc` — the columns that matter:**

| Column | What it does | Why / example |
|---|---|---|
| `ID` | the row id you put in `npc_vendor.ExtendedCost` | `2500` |
| `ReqHonorPoints` | honor cost | `0` for a pure rep gate |
| `ReqArenaPoints` | arena-point cost | `0` |
| `RequiredArenaSlot` | arena bracket required | `0` |
| `RequiredItem[0..4]` | token items required (e.g. badges/marks) | `0` for none; set to gate behind a currency item |
| `RequiredItemCount[0..4]` | how many of each token | pairs with `RequiredItem[n]` |
| `RequiredPersonalArenaRating` | rating gate | `0` |
| `RequiredFactionId` | the `Faction.dbc` id to check | `2100` |
| `RequiredFactionStanding` | the **0–7 rank** required | `7` = Exalted |

```sql
-- Sell item 90060 at vendor 90050, gated by ItemExtendedCost.dbc row 2500:
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost)
VALUES (90050, 0, 90060, 0, 0, 2500);  -- ExtendedCost 0 = plain gold price
```

> ⚠️ **Don't double-gate by accident.** If you use route B (ItemExtendedCost) you usually *don't* also need a
> conditions row — pick one. Stacking both can make an item unbuyable for confusing reasons.

### Verifying reputation
- `.modify reputation 2100 42000` — jump yourself to Exalted with faction 2100 to test the gate.
- `.lookup faction Cheeky` — confirm the faction id and that the name loaded from your DBC.
- `.reload conditions` and `.reload npc_vendor` after SQL changes (no restart needed).
- Open the rep panel: the bar should appear under your `ParentFactionID` (or standalone) with the right name.

> 📸 *Screenshot slot: the Reputation panel showing the custom "Cheeky Vanguard" bar at Exalted -> save as
> assets/shots/23-achievements-titles-factions-rep.png*

---

## Part 4 — Tying it together (complete worked example, start to finish)

This is the **Cheeky Vanguard** loop carried all the way through — every DBC row, every SQL statement, every
verify command, in the exact order you'd do them, with the in-game result at each gate. The downloadable
[SQL example](files/23-achievements-titles-factions-example.sql),
[achievement_reward SQL](files/23-achievements-titles-factions-achievement-reward.sql) and
[Eluna helpers](files/23-achievements-titles-factions-grant.lua) are the copy-paste companions.

**Goal:** a custom faction the player grinds (quest + kills) to **Exalted**, which fires a custom achievement
that **mails them a title-and-mount**, and a vendor whose mount item is **greyed out until Exalted**.

**Id plan (write these down first — half of all bugs are a mismatched id):**

| Thing | Id | File / table |
|---|---|---|
| Faction | `2100` | `Faction.dbc` |
| Friendly NPC template (vendor/questgiver) | `35` (stock) | `FactionTemplate.dbc` |
| Hostile mob template (gives kill-rep) | `9100` (new) | `FactionTemplate.dbc` |
| Title `Mask_ID` | `200` | `CharTitles.dbc` |
| Achievement | `9000` | `Achievement.dbc` |
| Criterion | `50000` | `Achievement_Criteria.dbc` |
| ItemExtendedCost | `2500` | `ItemExtendedCost.dbc` |
| Quest | `90010` | `quest_template` |
| Hostile creature entry | `90040` | `creature_template` |
| Vendor creature entry | `90050` | `creature_template` |
| Mount item | `90060` | `item_template` |

### Step 1 — DBC edits (WDBX Editor, on a server you've stopped)

1. **`Faction.dbc`** — add row: `ID = 2100`, `ReputationIndex = 120` (a free slot), `ReputationBase[0] = 0`
   (everyone starts Neutral), `ReputationFlags[0] = 1` (visible), `Name_Lang = "Cheeky Vanguard"`.
2. **`FactionTemplate.dbc`** — add row `ID = 9100`, `Faction = 2100` (links kills to the rep faction),
   `FactionGroup = 8` (Monster), `EnemyGroup = 1` (hostile to players). The vendor reuses stock template `35`.
3. **`CharTitles.dbc`** — add row `ID = 200`, `Name_Lang = "%s the Cheeky"`, `Name1_Lang = "%s the Cheeky"`,
   `Mask_ID = 200`.
4. **`Achievement.dbc`** — add row `ID = 9000`, `Faction = -1`, `Instance_Id = -1`,
   `Title_Lang = "Cheeky Champion"`, `Description_Lang = "Reach Exalted with the Cheeky Vanguard."`,
   `Category = 92` (or your custom tab), `Points = 10`, `IconID = 100`, `Minimum_Criteria = 0`, `Flags = 0`,
   `Reward_Lang = "Title: the Cheeky"`.
5. **`Achievement_Criteria.dbc`** — add row `ID = 50000`, `Achievement_Id = 9000`, `Type = 46`
   (GAIN_REPUTATION), `Asset_Id = 2100`, `Quantity = 42000` (Exalted), `Description_Lang = "Exalted with the Cheeky Vanguard"`.
6. **`ItemExtendedCost.dbc`** — add row `ID = 2500`, `RequiredFactionId = 2100`, `RequiredFactionStanding = 7`
   (7 = Exalted on the 0–7 standing scale used **here**, *not* the conditions bitmask).
7. **Ship every edited DBC to BOTH sides:** copy to the client `Data/patch-4.MPQ` (your custom patch — see
   [Modules & Packaging](#16-modules)) **and** the server `data/dbc/`. Restart worldserver, relaunch the
   client.

### Step 2 — SQL (world DB)

Run [the example SQL](files/23-achievements-titles-factions-example.sql) (rep on quest + kills, vendor,
conditions) **and** [the achievement_reward SQL](files/23-achievements-titles-factions-achievement-reward.sql)
(auto title+mount-mail on achievement 9000). In short:

```sql
-- quest 90010 grants 250 rep + the title on turn-in:
UPDATE quest_template SET RewardFactionId1 = 2100, RewardFactionValue1 = 250, RewardTitleId = 200 WHERE ID = 90010;
-- 15 rep per kill of the hostile mob:
INSERT INTO creature_onkill_reputation (creature_id, RewOnKillRepFaction1, RewOnKillRepValue1, IsTeamAward1, TeamDependent) VALUES (90040, 2100, 15, 0, 0);
-- hostile mob uses the new template; vendor is friendly:
UPDATE creature_template SET faction = 9100 WHERE entry = 90040;
UPDATE creature_template SET faction = 35   WHERE entry = 90050;
-- mount on the vendor, gated Blizzlike via ItemExtendedCost 2500:
INSERT INTO npc_vendor (entry, slot, item, maxcount, incrtime, ExtendedCost) VALUES (90050, 0, 90060, 0, 0, 2500);
-- auto-grant on achievement completion (mails title + mount):
INSERT INTO achievement_reward (ID, TitleA, TitleH, ItemID, Sender, Subject, Text)
VALUES (9000, 200, 200, 90060, 90050, 'Cheeky Vanguard Reward', 'You have earned our highest honour.');
```

### Step 3 — (Optional) Eluna for a toast

Only if you want a server-wide broadcast or dynamic logic, drop in
[the Eluna helpers](files/23-achievements-titles-factions-grant.lua) and `.reload eluna`. If you used
`achievement_reward` above, **remove the title/item lines from the Lua** so you don't grant twice — keep just
the broadcast.

### Step 4 — Verify, in order, and the in-game result you should see

| Command | Expected in-game result |
|---|---|
| `.lookup faction Cheeky` | prints `Cheeky Vanguard` and id `2100` — confirms the DBC loaded |
| `.reset reputation` then open rep panel | a **Cheeky Vanguard** bar appears at Neutral (because `ReputationBase = 0`, `ReputationFlags = 1`) |
| kill creature `90040` a few times | the bar moves +15 each kill; floating combat text shows rep gain |
| `.quest add 90010` → turn it in | bar jumps +250; **"%s the Cheeky" becomes known** (check the Titles dropdown) |
| `.modify reputation 2100 42000` | bar snaps to **Exalted**; the achievement **"Cheeky Champion" toast fires** |
| check your mailbox | a mail from the vendor with the **mount item** (from `achievement_reward.ItemID`) |
| open vendor `90050` | the mount is **buyable** now (was greyed-out / "Requires Exalted" before) |
| `.titles current 200` | **"the Cheeky"** displays over your character |

If any step's result is wrong, jump to the Troubleshooting table below.

> 📸 *Screenshot slot: side-by-side of the rep bar at Exalted, the achievement toast, and the vendor item now
> buyable -> save as assets/shots/23-achievements-titles-factions-loop.png*

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Achievement / title / faction **doesn't exist in-game at all** (`.lookup` finds nothing) | DBC edited on only one side, or the client is reading a different MPQ | Copy the *identical* DBC to **both** client `Data/` MPQ and server `data/dbc/`; confirm your patch MPQ sorts **after** Blizzard's (name it `patch-4.MPQ` or higher / a later letter); restart worldserver **and** relaunch the client |
| Faction exists but **no bar in the rep panel** | `ReputationIndex = -1`, a duplicate index, or `ReputationFlags` has no "visible" bit | Set a **unique** `ReputationIndex` (0–127, pick a gap like 120) and `ReputationFlags[0] = 1`; `.reset reputation` to re-init the char |
| Killing the mob **gives no rep** | mob's `FactionTemplate` not linked to the `Faction.dbc` id, or no `creature_onkill_reputation` row | Set the template's `Faction` field = your `Faction.dbc` id; add/verify the `creature_onkill_reputation` row keyed by `creature_id` |
| Achievement **never completes** despite meeting the goal | wrong criteria `Type`, wrong `Asset_Id`, or `Minimum_Criteria` excludes it | Double-check `Type`/`Asset_Id`/`Quantity` against the reference table; `Minimum_Criteria = 0` means **all** criteria; `.reset achievements` and retry |
| Achievement completes but **no title/item** | `Reward_Lang` is just text — you never wired a real grant | Add an `achievement_reward` row **or** an Eluna `ON_ACHIEVEMENT` handler **or** a C++ script; restart (the reward table caches at startup) |
| Title is **known but doesn't show over the head** | "known" ≠ "current" | Select it in the character-sheet dropdown, or `.titles current <Mask_ID>` / set `PLAYER_CHOSEN_TITLE` |
| Granted title **silently does nothing** | `Mask_ID` out of the client's bitfield range (>192) | Pick a `Mask_ID` in **1–192**; re-grant |
| Vendor item **never greys/ungreys correctly** | mixed `conditions` + `ItemExtendedCost` gating, or `RequiredFactionStanding` uses the wrong scale | Use **one** gate. `ItemExtendedCost.RequiredFactionStanding` is the **0–7** rank; the `conditions` `ConditionValue2` is the **bitmask** (128 = Exalted). Don't cross them |
| SQL import errors `Unknown column 'Sender'` (or `RewardTitleId`) | core column-name drift (AC vs TC build) | `SHOW COLUMNS FROM achievement_reward;` / `FROM quest_template;` and match your live schema exactly |
| `character_achievement` shows it earned but client panel is empty | stale client cache or the DBC row id differs from the SQL/DB id | Ensure the `Achievement.dbc` `ID` and every reference use the **same** number; clear the client `Cache/` (WDB) folder; relaunch |
| `.modify reputation` works but **quest turn-in gives nothing** | `RewardFactionId1` left `0`, or value put in a standing index not raw points | `RewardFactionValue1` is **raw points** (e.g. 250), and `RewardFactionId1` must be the `Faction.dbc` id |

## Common mistakes & gotchas
- **DBC is both sides.** The single most common failure: editing the server `data/dbc/` only (or the client
  MPQ only). The bytes must match on both. Server change without client = "I see it, players don't."
- **`Reward_Lang` grants nothing.** It's descriptive tooltip text. The real grant is `achievement_reward` /
  Eluna / C++. Beginners write "Title: the Cheeky" there and wonder why no title appears.
- **`Mask_ID` ≠ row `ID`.** Almost every grant path (`.titles add`, `RewardTitleId`, `achievement_reward`,
  `SetKnownTitle`) wants the **`Mask_ID`**. Keep them equal to stay sane.
- **Known vs current title.** Grants make a title *known*; the player still selects it (or you `.titles
  current`) to display it.
- **Two standing number systems.** Raw points (-42000…+42000) for storage/quest values; the 0–7 **rank** for
  `ItemExtendedCost.RequiredFactionStanding`; a **bitmask** (1,2,4…128) for `conditions` `ConditionValue2`.
  Mixing these is the classic vendor-gate bug.
- **`creature_template.faction` points at `FactionTemplate.dbc`, not `Faction.dbc`.** To make kills give rep,
  the *template's* `Faction` field must link back to your `Faction.dbc` id.
- **Reload vs restart vs recompile.** `conditions`/`npc_vendor`/`creature_onkill_reputation` → `.reload`.
  Eluna → `.reload eluna`. **DBC, `achievement_reward`** → worldserver **restart** (cached at startup). C++
  scripts/modules → **recompile + restart**.
- **`ReputationIndex` collisions.** Reusing an index a Blizzard faction owns makes your bar fight theirs. Pick
  a free gap (120s are usually free in 3.3.5).
- **Reusing a Blizzard `Achievement.dbc` ID** corrupts `character_achievement` for everyone. Use fresh high
  ids (achievements 9000+, criteria 50000+, titles ~200, factions 2100+).
- **`Minimum_Criteria` semantics are inverted from intuition.** `0` = need **all** criteria; `1` = need **any
  one**. Use `1` for "do X **or** Y."
- **Account-wide flag without account-wide storage.** Setting the `0x10000` flag in 3.3.5 expects the core to
  support account achievements; many WotLK cores treat all achievements per-character regardless. Test before
  relying on it.
- **Title bitfield is finite.** `Mask_ID > 192` silently fails — there are only three 64-bit known-title
  fields on the client.

## FAQ
**Q: Can I grant a title/item on achievement completion without touching Lua or C++?**
Yes — add an `achievement_reward` row keyed by the achievement `ID` (`TitleA`/`TitleH` for the title, `ItemID`
for an item mailed to the player). Restart worldserver. This is the Blizzlike path and needs no scripting.

**Q: My achievement shows in the panel but never completes. Why?**
Almost always a wrong criteria `Type` or `Asset_Id`, or a `Minimum_Criteria` mismatch. Force it with
`.achievement add 9000` to prove the achievement+reward chain works, then `.reset achievements` and fix the
criterion so it earns *organically*. Cross-check the `Type` against the reference table and find a Blizzard
achievement that does the same thing to copy its values.

**Q: What's the difference between `ItemExtendedCost` gating and `conditions` gating for a vendor?**
`ItemExtendedCost` is Blizzlike: the item is **visible but greyed-out** with a "Requires Revered/Exalted"
tooltip until you qualify — uses the **0–7** standing on a DBC row. `conditions` is server-side and **hides**
the item entirely until eligible — uses a **bitmask** (`128` = Exalted). Use ItemExtendedCost for the proper
quartermaster feel; conditions for secret/surprise unlocks. Never both on the same item.

**Q: I granted a title but it isn't showing over my character. Is it broken?**
No — it's *known* but not *current*. Open the character sheet's Titles dropdown and select it, or run
`.titles current <Mask_ID>`. Grant paths only make a title available; the player chooses the active one.

**Q: How do I reset everything to test the loop again cleanly?**
`.reset achievements` (wipes achievement progress), `.reset reputation` (re-inits standings to the DBC base),
`.titles remove <Mask_ID>` (forget the title). For a hard reset, delete the char's rows from
`character_achievement`, `character_achievement_progress`, and `character_reputation` in the **characters** DB
and relog.

**Q: Do AzerothCore and TrinityCore differ for this lesson?**
The DBC layout and criteria `Type` ids are **identical** for 3.3.5. SQL tables mostly match
(`quest_template`, `creature_onkill_reputation`, `conditions`, `npc_vendor`, `achievement_reward`), but
`achievement_reward` has column drift (`Sender` on AC vs `SenderCreature`/`MailTemplateID` on some TC builds),
and the C++ hook signatures/registration macros differ (see the downloadable C++ file). Commands: both have
`.achievement add <id>`; TC adds `.achievement add all`.

**Q: Can the same custom faction give rep with one faction while *losing* rep with a rival?**
Yes. A quest or `creature_onkill_reputation` can list multiple factions with positive and negative values, and
you can give a kill `RewOnKillRepValue` a negative number for the rival. The standard "gain Frenzyheart / lose
Oracles" mechanic is built exactly this way.

## Tools
| Tool | Use |
|---|---|
| **WDBX Editor** | the go-to 3.3.5 DBC editor — open/add/edit rows in all the `.dbc` files above |
| **DBC editors (Taliis / MyDBCEditor)** | older alternatives; WDBX is generally the most reliable |
| **HeidiSQL / MySQL Workbench** | edit `quest_template`, `npc_vendor`, `conditions`, inspect `character_reputation` |
| **Keira3** (AzerothCore) | GUI database editor that knows the quest/vendor/conditions schemas |
| **An MPQ tool** (MPQ Editor) | package edited client DBCs into a `patch-*.MPQ` ([Packaging](#16-modules)) |
| **`.lookup` / `.modify` / `.titles` / `.achievement`** GM commands | grant and verify everything live |

---

## Things to try
- **A title questline** — a 5-quest chain whose final turn-in sets `RewardTitleId`; ties [Story & Quests](#06-story) to a reward.
- **A "kill 1000" counter achievement** — set the achievement `Flags` counter bit; it tracks forever and never "completes," great for leaderboards.
- **A rep-gated mount vendor** — combine `Faction.dbc` + `ItemExtendedCost.dbc` so the mount greys out until Exalted, exactly like a real quartermaster.
- **Daily rep tokens** — a [daily quest](#06-story) that gives a fixed `RewardFactionValue1`, so players grind a faction at a steady pace.
- **An achievement meta** — one achievement with `Type 8` criteria pointing at three others ("earn all three to unlock the title").
- **Hostile custom faction** — a `FactionTemplate.dbc` whose `EnemyGroup` includes both player factions, so your custom mobs attack everyone and killing them gives rep with a *rival* faction.
- **Eluna toast** — broadcast a server-wide message when anyone earns a rare achievement (hook ON_ACHIEVEMENT).

---

## Build checklist
- [ ] `Achievement.dbc` row added (fresh high `ID`, `Faction -1`, `Instance_Id -1`, icon, points, `Minimum_Criteria`)
- [ ] `Achievement_Criteria.dbc` row(s) added with the right `Type` + `Asset_Id` + `Quantity`
- [ ] (optional) `Achievement_Category.dbc` tab for your custom achievements
- [ ] `CharTitles.dbc` row added; `%s` placed correctly; `Mask_ID` noted and in a sane range
- [ ] `Faction.dbc` row added with a **unique** `ReputationIndex` (or `-1` to hide) and visible `ReputationFlags`
- [ ] `FactionTemplate.dbc` rows for friendly **and** hostile NPCs, `Faction` linked back for kill-rep
- [ ] (optional) `ItemExtendedCost.dbc` row for the Blizzlike rep-gated vendor item
- [ ] **Every DBC copied to BOTH the client MPQ and `data/dbc/`**; worldserver restarted; client relaunched
- [ ] SQL applied: quest rep/title, `creature_onkill_reputation`, `npc_vendor` + `conditions`
- [ ] Reward wired **exactly once**: `achievement_reward` row **or** Eluna `ON_ACHIEVEMENT` **or** C++ — not all three
- [ ] Vendor NPC faction set friendly (e.g. `35`) so players can shop
- [ ] Verified live: `.achievement add`, `.titles add`, `.modify reputation`, vendor gate respected
- [ ] AzerothCore vs TrinityCore column/command differences confirmed for your core

---

## ✅ You learned
- **Achievements** = `Achievement.dbc` + `Achievement_Criteria.dbc`, with the **full criteria `Type` table**
  (kill, level, quests, money, rep, explore, loot…), the meaning of `Points`, `IconID`, `Minimum_Criteria`,
  and that `Reward_Lang` is *only text* — the real auto-grant is the **`achievement_reward`** table (or Eluna,
  or a compiled `AchievementScript`).
- **Titles** = `CharTitles.dbc` with the `%s` name placeholder, the crucial **`Mask_ID` vs `ID`** distinction,
  and the **four grant paths** (`.titles add`, quest `RewardTitleId`, achievement reward, Eluna
  `SetKnownTitle`).
- **Factions** = `Faction.dbc` (`ReputationIndex`, base standings, flags) vs **`FactionTemplate.dbc`**
  (friend/enemy masks, what `creature_template.faction` actually points at), the **standing ladder** in raw
  points, **four ways to grant rep**, and **two ways to gate a vendor** (`conditions` bitmask vs
  `ItemExtendedCost.dbc`).
- The **DBC = both sides / SQL = server-only** rule, where each system stores progress, how to **verify and
  reset** each, and the **AzerothCore vs TrinityCore** differences.

Next: [Professions, Skills & Recipes](#24-professions) — teach players to craft your custom gear.
