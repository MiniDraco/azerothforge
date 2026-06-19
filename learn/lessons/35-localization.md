<!-- pass2-complete -->
# Localization & Translation

> **The one idea:** WoW serves text in two parallel pipelines — **server-side DB text** (your custom content, in `*_locale` tables) and **client-side DBC text** (in `_Lang_<locale>` columns shipped inside a `patch-<locale>` MPQ) — and the client's single locale setting picks the right slot in both. Translate both layers, or your players see a half-English game.

![Two parallel localization pipelines in WoW 3.3.5a: the client's locale setting routes both the server-side *_locale DB tables and the client-side DBC _Lang_ columns, with English fallback](assets/35-localization.svg)

If your realm has a non-English playerbase — and most private servers eventually do, because the 3.3.5a scene is huge in France, Germany, Latin America, Russia, China, and Korea — localized text is the difference between "playable" and "home." The good news: **you only have to localize *your custom* content.** Blizzard's base game already ships in every locale, and community translation packs cover the rest. The work is translating the NPCs, items, quests, gossip, and DBC entries *you* added.

This lesson is the complete map: every `*_locale` table and its columns, every DBC `_Lang_` slot, the locale index numbers, the client `Config.wtf` setting, how to ship a `patch-<locale>.MPQ`, the full tool list, and a scalable spreadsheet-driven workflow. Read [Engine Setup](#01-engine) for where the DB and config files live, and [Packaging & Distribution](#18-packaging) for how MPQs reach players.

> 💡 **The golden rule of WoW localization:** the **base table always holds English**; the `_locale` table holds *only* translations. If a translation row is missing for a player's locale, the server silently falls back to the English base row. That means localization can never *break* your content — at worst, untranslated strings show in English. Translate fearlessly.

---

## The locale codes & index numbers (memorize these)

Two forms of the same thing show up everywhere. The **string code** (`frFR`) is what the `*_locale` DB tables and `Config.wtf` use. The **index number** is the integer the client sends on login, what DBC column order follows, and what Eluna's `GetDbLocaleIndex()` returns.

| Index | Code | Language | Notes |
|---|---|---|---|
| `0` | `enUS` | English (US) | The base/default. Lives in the base table, not a locale row. |
| `0` | `enGB` | English (GB) | Shares index 0 / enUS strings — same client build family. |
| `1` | `koKR` | Korean | Big 3.3.5a scene. |
| `2` | `frFR` | French | |
| `3` | `deDE` | German | Largest non-English WotLK scene. |
| `4` | `zhCN` | Chinese (Simplified) | Mainland; often a separate client build. |
| `5` | `zhTW` | Chinese (Traditional) | Taiwan. |
| `6` | `esES` | Spanish (Spain) | |
| `7` | `esMX` | Spanish (Latin America) | The default for most LATAM players. |
| `8` | `ruRU` | Russian | Enormous 3.3.5a scene. |

**Where each form is used, exactly.** The **code** (`frFR`) is what you type into the `locale` column of every `*_locale` table, into `Config.wtf` (`SET locale "frFR"`), and what names the client `Data\<locale>\` folder and `patch-<locale>-Z.MPQ` files. The **index** is what you see in DBC `_Lang_` column *order*, what `player:GetDbLocaleIndex()` returns in Eluna, and what indexes the `locale_*` columns of `acore_string`/`trinity_string`. Mixing them up (e.g. writing `2` into the DB `locale` column instead of `frFR`) silently produces no translation.

> WARNING: **A locale needs a matching client build, not just a Config.wtf line.** `zhCN`, `zhTW`, and `koKR` historically shipped on *separate* client builds. If an Asian-locale player reports "everything is English no matter what I set," confirm their client actually has a `Data\zhCN\` (or `koKR`) folder — a Western 3.3.5a build does not, and you cannot conjure the locale by editing `Config.wtf` alone.

> ⚠️ **enGB vs enUS trips people up.** A "European English" client reports `enGB` and reads from `Data\enGB\`, but its *strings* use enUS index 0. If your only translations are enUS in the base table, enGB clients are fine. If you ship a localized DBC MPQ, an enGB client looks in `Data\enGB\`, **not** `Data\enUS\` — so put a copy there too. This is the #1 "my German friend sees it but my UK friend doesn't" bug.

📸 *Screenshot slot: a `frFR` client showing a custom NPC's translated name/title side-by-side with the same NPC on an enUS client → save as assets/shots/35-localization-1.png*

---

## Layer 1 — Server-side text: the `*_locale` tables

Every world-DB table that holds player-facing text has a companion `_locale` table. Same primary key, plus a `locale` column (the string code) and a copy of each text column. One row **per language**. Download the full annotated set: [files/35-localization-db-locales.sql](files/35-localization-db-locales.sql).

### The complete `*_locale` table map

| Base table | Locale table | What it localizes |
|---|---|---|
| `creature_template` | `creature_template_locale` | NPC `Name` and `Title` (the `<subtitle>`). |
| `item_template` | `item_template_locale` | Item `Name` and `Description` (yellow flavour text). |
| `quest_template` | `quest_template_locale` | Quest `Title`, `Details`, `Objectives`, `EndText`, `CompletedText`, `ObjectiveText1-4`. The bulk of quest text. |
| `quest_offer_reward` | `quest_offer_reward_locale` | The turn-in "reward" speech (`RewardText`). **TrinityCore** splits this out; AzerothCore keeps it on `quest_template`. |
| `quest_request_items` | `quest_request_items_locale` | The "do you have it yet?" text (`CompletionText`). Same TC/AC split. |
| `gossip_menu_option` | `gossip_menu_option_locale` | The clickable menu lines (`OptionText`) and confirm pop-ups (`BoxText`). Keyed by `(MenuID, OptionID)`. |
| `npc_text` | `npc_text_locale` | The NPC's greeting/body text (`Text0_0`…`Text7_1`, up to 8 variants). |
| `page_text` | `page_text_locale` | Readable books/letters (`Text`), one row per page. |
| `points_of_interest` | `points_of_interest_locale` | Map POI tooltip `Name` (quest-helper blips). |
| `creature_text` | `creature_text_locale` | Scripted yells/says/emotes (SmartAI & boss scripts) — `Text`. Keyed by `(CreatureID, GroupID, ID)`. |
| `gossip_menu` (via `npc_text`) | `npc_text_locale` | The greeting body is on `npc_text`, linked through `gossip_menu.text_id` — translate `npc_text_locale`, not `gossip_menu`. |
| `quest_greeting` | `quest_greeting_locale` | The "I have work for you" intro shown *before* the quest list when an NPC has multiple quests (TC; AC on newer commits). `Greeting`. |
| `achievement_reward` | `achievement_reward_locale` | Mail `Subject`/`Body` sent for achievement rewards. |
| `broadcast_text` | `broadcast_text_locale` | **TrinityCore** shared text pool used by emotes, some gossip, scripted lines. |
| `gameobject_template` | *(no locale table in 3.3.5a)* | GO names come from the DBC side — see Layer 2. |
| `mail_level_reward` / event text | varies by core/version | Some reward/event text has locale tables on newer commits. |

> 💡 **Where to find your keys.** `gossip_menu_option_locale` is keyed by `(MenuID, OptionID)`, *not* the NPC entry — look up the menu in `gossip_menu_option` for your NPC first. `npc_text` IDs come from the `gossip_menu` row linking the NPC to its greeting. When in doubt, `SELECT * FROM gossip_menu_option WHERE MenuID = (SELECT gossip_menu_id FROM creature_template WHERE entry = <your_npc>);`.

### What each text column actually shows the player

It pays to know *exactly* where each translated field surfaces in the client, so a translator knows the tone and length budget for each one (a quest `Title` must fit a log line; `Details` can be a paragraph):

| Table.column | Where it appears in-game | Length budget |
|---|---|---|
| `creature_template_locale.Name` | over the NPC's head and in the target frame | short — one or two words |
| `creature_template_locale.Title` | the `<gold subtitle>` under the name | short — a role/epithet |
| `item_template_locale.Name` | item tooltip header, bags, auction house | short |
| `item_template_locale.Description` | the yellow flavour line at the tooltip bottom | one sentence |
| `quest_template_locale.Title` | quest log entry + quest giver `!` tooltip | one line |
| `quest_template_locale.Objectives` | the tracked objective line under the quest in the log | one line |
| `quest_template_locale.Details` | the quest-giver acceptance window body | a paragraph |
| `quest_template_locale.EndText` | the "return to" line at the bottom of the log | one line |
| `gossip_menu_option_locale.OptionText` | the clickable bullet in the gossip window | short, actionable |
| `gossip_menu_option_locale.BoxText` | the confirm pop-up before a paid/risky action | one sentence |
| `npc_text_locale.Text0_0` | the NPC's greeting paragraph above the options | a paragraph |
| `page_text_locale.Text` | one page of a readable book/letter | a page |
| `creature_text_locale.Text` | floating yell/say bubbles during scripts/boss fights | one line each |

> 💡 **Give translators context, not just strings.** A bare "Apply" is ambiguous — apply *what*? Add a comment column in your master sheet ("button on the enchant NPC") so translations read naturally. Length matters too: German is ~30% longer than English, so a `Title` that fits in enUS may overflow the name plate in `deDE` — keep epithets tight.

### Columns shared by every locale table

| Column | Why / example |
|---|---|
| `<primary key>` | `entry` / `ID` / `MenuID`+`OptionID` — must match the base row exactly, or the translation orphans. |
| `locale` | The string code (`'frFR'`). One row per language per key. |
| `<text columns>` | A mirror of the base table's text fields. Only fill the ones you translate; leave others empty. |
| `VerifiedBuild` | Sourcing/build tag (e.g. `12340` for 3.3.5a). Cosmetic for custom rows but conventional to set; `0` is fine. |

> ⚠️ **`entry` vs `ID` is core- and build-dependent.** Older AzerothCore used `entry` on `item_template_locale`; newer schemas use `ID`. TrinityCore standardized on `ID` for most. **Check your live schema** (`SHOW COLUMNS FROM item_template_locale;`) before bulk-inserting, or your script fails on the first row.

### A minimal example

```sql
INSERT INTO `creature_template_locale` (`entry`,`locale`,`Name`,`Title`) VALUES
  (900100,'frFR','Loup Effronte','Predateur Supreme'),
  (900100,'deDE','Frecher Wolf' ,'Apex-Raubtier');
```

Apply it, then in-game as a GM run `.reload creature_template`. **No restart needed** for the `*_locale` tables — they hot-reload with their base table. Log in on a `frFR` client and the wolf is French; everyone else still sees English. See the download for the same treatment of items, quests, gossip, npc_text, page_text, and POIs.

---

## Localizing your scripts' output: `acore_string` / `trinity_string`

When C++ or core systems print a message (command output, scheduled announcements, system notices), they don't hard-code English — they look it up by **numeric ID** in a string table and pick the recipient's locale column. You can add your own IDs and reference them so one broadcast comes out translated *per player*. Download: [files/35-localization-string-class.sql](files/35-localization-string-class.sql).

| Item | AzerothCore | TrinityCore |
|---|---|---|
| Table name | `acore_string` | `trinity_string` |
| English column | `content_default` | `content_default` |
| Locale columns | `locale_koKR` … `locale_esMX` | `locale_koKR` … `locale_esMX` |
| Read from C++ | `GetAcoreString(id, locale)` | `GetTrinityString(id, locale)` |
| Custom ID range | use `200000+` so core updates never collide | same |
| Reload | **restart worldserver** (loaded at startup, not hot-reloadable) | same |

```sql
INSERT INTO `acore_string` (`entry`,`content_default`,`locale_frFR`,`locale_deDE`) VALUES
 (200001,'The event begins in 5 minutes!','L''evenement commence dans 5 minutes !','Das Event beginnt in 5 Minuten!');
```

> 💡 Eluna scripts **do not** use these tables automatically — Eluna prints exactly the bytes you give it. To localize Eluna output, read the player's locale and pick the string yourself (next section).

---

## Localizing Eluna scripts

Eluna is server-side Lua and has no translation layer — a `SendBroadcastMessage("Welcome!")` is English for everyone. To localize, read `player:GetDbLocaleIndex()` (the integer from the table above) and select from your own per-language table, **always with an English fallback**. Full pattern: [files/35-localization-eluna-locale.lua](files/35-localization-eluna-locale.lua).

```lua
local STRINGS = { welcome = {
    [0] = "Welcome, %s!",                 -- enUS fallback (index 0)
    [2] = "Bienvenue, %s !",              -- frFR
    [3] = "Willkommen, %s!",              -- deDE
}}
local function L(player, key, ...)
    local i = player:GetDbLocaleIndex() or 0
    local t = (STRINGS[key][i] or STRINGS[key][0])
    return select("#", ...) > 0 and string.format(t, ...) or t
end
```

> 💡 **Prefer the DB tables when you can.** If a gossip NPC's menu is defined in the DB, translate it in `gossip_menu_option_locale` and let the core localize it for free — don't rebuild the menu in Lua just to translate it. Use Eluna localization only for text that *only* exists in your script (dynamic announcements, computed messages). See [Eluna Scripting](#05-lua) for event IDs.

---

## Layer 2 — Client-side text: DBC `_Lang_<locale>` columns

Some text isn't in the database at all — it's baked into **client DBC files** the player has on disk: spell names and tooltips, achievement names/descriptions, talent text, faction names, glyph text, area names, and game-object display names. For *custom* DBC entries (a custom spell from [Spells](#09-spells), a custom achievement from [Achievements](#23-achievements-titles-factions)), you must translate the DBC's localized columns and ship them to the player.

### How a localized DBC column works

A 3.3.5a localized string isn't one cell — it's a **block of 16 string slots + a 1-column flags field** (17 fields total) embedded in the row. WDBX Editor shows them split out as named columns:

| DBC column (as WDBX shows it) | Index | Fills when you support… |
|---|---|---|
| `Name_Lang_enUS` | 0 | always (your English text) |
| `Name_Lang_enGB` | (alias of 0) | — |
| `Name_Lang_koKR` | 1 | Korean |
| `Name_Lang_frFR` | 2 | French |
| `Name_Lang_deDE` | 3 | German |
| `Name_Lang_zhCN` | 4 | Chinese (Simplified) |
| `Name_Lang_zhTW` | 5 | Chinese (Traditional) |
| `Name_Lang_esES` | 6 | Spanish (Spain) |
| `Name_Lang_esMX` | 7 | Spanish (LATAM) |
| `Name_Lang_ruRU` | 8 | Russian |
| `Name_Lang_Mask` (flags) | 16 | leave as-is / copy from a base row |

The same 16+1 layout repeats for every localized text field on the row (e.g. `Spell.dbc` has `SpellName_Lang_*`, `Rank_Lang_*`, `Description_Lang_*`, `AuraDescription_Lang_*` — each a full block).

### DBCs you'll most often localize

| DBC | Localized fields | Used for |
|---|---|---|
| `Spell.dbc` | `SpellName`, `Rank`, `Description`, `AuraDescription`, `ToolTip` | custom spells/auras |
| `Achievement.dbc` | `Title`, `Description` | custom achievements |
| `GlyphProperties` / `Talent*` | name/description blocks | custom talents/glyphs |
| `Faction.dbc` | `Name`, `Description` | custom reputations |
| `AreaTable.dbc` | `AreaName` | custom zones/subzones |
| `GameObjectDisplayInfo` / `WorldMapArea` | names | GO/map labels |
| `ItemSet.dbc` | `Name` | custom item sets (see [Item Sets & Gems](#28-item-sets-gems)) |
| `SkillLine.dbc` | `DisplayName`, `Description` | custom professions/skills (see [Professions](#24-professions)) |
| `CharTitles.dbc` | `Name`, `Name1` | custom player titles (see [Achievements & Titles](#23-achievements-titles-factions)) |

> ⚠️ **DBC and DB must agree.** A custom spell's *id* lives in both `Spell.dbc` (client) and your `spell_dbc`/scripting (server). If you translate the DBC name but forget the client never gets the new DBC, the player sees the *old* English (or a blank). The DBC is client-side: editing it on the server does nothing until you **ship it in an MPQ** (next section).

---

## Shipping translations to the client: `patch-<locale>.MPQ`

`*_locale` DB rows reach players automatically (they're server-side). **DBC and asset translations do not** — they're files on the player's disk, so you must package them in an MPQ that the client loads at startup. Build script: [files/35-localization-build-patch.ps1](files/35-localization-build-patch.ps1).

### The locale routing rule (the part everyone gets wrong)

The 3.3.5a client reads from **two** locations:

| Client locale | Reads enUS-shared content from | Reads localized content from |
|---|---|---|
| `enUS` | `Data\` → `patch-Z.MPQ` | `Data\enUS\` → `patch-enUS-Z.MPQ` |
| `enGB` | `Data\` → `patch-Z.MPQ` | `Data\enGB\` → `patch-enGB-Z.MPQ` |
| `frFR` | `Data\` → `patch-Z.MPQ` | `Data\frFR\` → `patch-frFR-Z.MPQ` |
| `deDE` | `Data\` → `patch-Z.MPQ` | `Data\deDE\` → `patch-deDE-Z.MPQ` |

So a French client loads `Data\frFR\patch-frFR-4.MPQ`. **If you put your translated DBC only in `Data\patch-4.MPQ`, the French client never sees it** — it looks in the locale folder. Conversely, *locale-neutral* assets (a custom model, an enUS DBC) go in the root `Data\patch-Z.MPQ` and all locales pick them up.

| MPQ naming piece | Meaning / example |
|---|---|
| `patch-` | required prefix the client scans for |
| `<locale>-` | optional locale tag; omit for root `Data\`, include for `Data\<locale>\` |
| `<tag>` | a single char or number setting load order (later = higher priority). Use a free high one: `W`,`X`,`Y`,`Z` or `-2`…`-9`. |
| `.MPQ` | required extension (case-insensitive on Windows) |

> 💡 **Load order = override.** `patch-Z.MPQ` loads *after* `patch-3.MPQ`, so `Z` wins on conflicts. Put your custom content on a high tag so it overrides base files but isn't clobbered by another addon. If your edits "don't apply," another patch is loading after yours — bump your tag.

> ⚠️ **The 4GB / large-MPQ caveat.** A vanilla 3.3.5a exe is 32-bit and crashes when total loaded patch data is large. Apply the **4GB patch** (your HD-Install / launcher tooling does this — see [the WoW HD Remaster](#39-hosting) approach) before shipping big localized DBC packs.

📸 *Screenshot slot: WDBX Editor open on Spell.dbc with the `SpellName_Lang_frFR` column filled for a custom spell → save as assets/shots/35-localization-2.png*

---

## Setting the client locale: `Config.wtf` & `realmlist`

Before any of this is visible, *the player's client* must actually be in the target locale. Two places control it:

| File | Line | Effect |
|---|---|---|
| `WTF\Config.wtf` | `SET locale "frFR"` | Tells the client which `Data\<locale>\` to load and which index to send the server on login. This is the master switch. |
| `WTF\Config.wtf` | `SET textLocale "frFR"` / `SET audioLocale "frFR"` | Some builds split text vs. voice locale. Set both to the same value unless you specifically want English voice. |
| `realmlist.wtf` | `set realmlist logon.yourserver.net` | Unrelated to locale, but a wrong realmlist is the #1 reason "my locale change did nothing" — the player never reached *your* server to get your `*_locale` rows. |

> The client only re-reads `Config.wtf` on launch. After editing it you must **fully close and reopen Wow.exe** — a `/reload` of the UI does not pick up a locale change. A launcher that rewrites `Config.wtf` (like the CheekyLauncher from [the WoW HD Remaster / hosting work](#39-hosting)) is the clean way to offer a locale dropdown to players.

---

## A full worked example: one NPC + quest + item, English → French + German

This is the whole loop end-to-end, exactly as you'd do it for real. It localizes the custom "Cheeky Wolf" (NPC `900100`), its quest "A Cheeky Hunt" (`900300`), and the reward "Cheeky Fang" (item `900200`) into `frFR` and `deDE`. Full runnable script: [files/35-localization-worked-example.sql](files/35-localization-worked-example.sql).

**Step 1 — confirm your key columns (do this first, every time).** Schemas drift between cores and commits:

```sql
SHOW COLUMNS FROM creature_template_locale;   -- entry? Name? Title?
SHOW COLUMNS FROM item_template_locale;       -- entry vs ID lives or dies here
SHOW COLUMNS FROM quest_template_locale;
```

If `item_template_locale` shows `ID` (not `entry`), edit the item statement below accordingly. Skipping this is the single most common reason a bulk insert dies on row 1.

**Step 2 — find the gossip keys** (they are *not* the NPC entry):

```sql
SELECT gossip_menu_id FROM creature_template WHERE entry = 900100;   -- e.g. 60010
SELECT MenuID, OptionID, OptionText FROM gossip_menu_option WHERE MenuID = 60010;
SELECT text_id FROM gossip_menu WHERE entry = 60010;                 -- e.g. 70010 -> npc_text id
```

**Step 3 — insert the translations** (AzerothCore shape; `REPLACE` so re-runs are safe):

```sql
REPLACE INTO `creature_template_locale` (`entry`,`locale`,`Name`,`Title`) VALUES
  (900100,'frFR','Loup Effronte','Predateur Supreme'),
  (900100,'deDE','Frecher Wolf' ,'Apex-Raubtier');

REPLACE INTO `item_template_locale` (`entry`,`locale`,`Name`,`Description`) VALUES
  (900200,'frFR','Croc Effronte','Arrache de la gueule d''un loup trop fier.'),
  (900200,'deDE','Frecher Zahn' ,'Aus dem Maul eines allzu stolzen Wolfes gerissen.');

REPLACE INTO `quest_template_locale`
  (`ID`,`locale`,`Title`,`Details`,`Objectives`,`EndText`,`ObjectiveText1`) VALUES
  (900300,'frFR','Une Chasse Effrontee',
    'Ce loup nargue mes gardes depuis des jours. Va lui apprendre les manieres, <name>.',
    'Tuer le Loup Effronte.','Reviens me voir quand c''est fait.','Loup Effronte tue');
-- (deDE row + gossip_menu_option_locale + npc_text_locale: see the download)
```

**Step 4 — TrinityCore only:** the `EndText` above belongs on `quest_offer_reward_locale.RewardText` instead, and the "do you have it yet?" line on `quest_request_items_locale.CompletionText`. On AzerothCore leave it where it is.

**Step 5 — reload (no restart for `*_locale`):**

```
.reload creature_template
.reload item_template
.reload quest_template
.reload gossip_menu_option
.reload npc_text
```

**Step 6 — switch a test client to French** (`Config.wtf` → `SET locale "frFR"`), fully restart Wow.exe, log in.

**Expected result:** the wolf is `Loup Effronte <Predateur Supreme>`; the quest log reads *Une Chasse Effrontee* with French body and objective; the reward tooltip says *Croc Effronte* with its French flavour line. Your other account, still on `enUS`, sees everything in English — proving the per-field fallback. Run the gap query in [files/35-localization-audit.sql](files/35-localization-audit.sql) and it should return zero missing-`frFR` rows for the `900xxx` range.

---

## The scalable workflow: one sheet → all the SQL

Hand-writing `INSERT`s across nine tables and eight languages is how localization rots. The professional approach: keep **one master spreadsheet** (one row per string, one column per language), hand it to translators, and **generate** the locale SQL from it on demand. Generator: [files/35-localization-sheet-to-sql.py](files/35-localization-sheet-to-sql.py).

```
table,key,field,enUS,frFR,deDE,ruRU
creature_template_locale,900100,Name,Cheeky Wolf,Loup Effronte,Frecher Wolf,Derzkiy Volk
creature_template_locale,900100,Title,Apex Predator,Predateur Supreme,Apex-Raubtier,Vysshiy Hischnik
item_template_locale,900200,Name,Cheeky Fang,Croc Effronte,Frecher Zahn,Derzkiy Klyk
```

Run `python 35-localization-sheet-to-sql.py translations.csv > locales.sql`. It emits one `REPLACE INTO` per `(table, key, locale)`, skips the enUS column (that stays in the base table), and only emits languages that were actually filled — so partial translations are safe. Re-run it any time the sheet changes; the SQL is always a faithful, regenerable artifact (never hand-edit the output).

> 💡 **Why `REPLACE` not `INSERT`.** `REPLACE INTO` overwrites an existing `(key, locale)` row, so re-running after a translator fixes a typo just updates it — no "duplicate key" errors, no manual `DELETE`.

---

## AzerothCore vs TrinityCore — the differences that bite

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| Quest turn-in/request text | on `quest_template_locale` (`EndText`, `CompletedText`) | split into `quest_offer_reward_locale` / `quest_request_items_locale` |
| Script string table | `acore_string` | `trinity_string` |
| `broadcast_text_locale` | present but less central | central shared text pool (emotes, scripted lines) |
| Key column drift | some tables `entry`, some `ID` | mostly `ID` |
| Locale column set | identical 8 languages (`koKR`…`ruRU`) | identical |
| DBC side | identical (it's client data; core-agnostic) | identical |

> 💡 The **DBC/MPQ layer is core-agnostic** — it's pure client data. Only the **DB layer** differs between cores. If you switch cores, your DBC patch carries over unchanged; only your SQL needs the column/table tweaks above.

### Migrating locale data between cores

If you move a project from TrinityCore to AzerothCore (or vice-versa), the *content* is the same but the *plumbing* differs. A practical migration path:

- **Consolidate quest text.** TC keeps turn-in text in `quest_offer_reward_locale.RewardText` and request text in `quest_request_items_locale.CompletionText`. On AC, fold those into `quest_template_locale.EndText` / `CompletedText`. A simple `JOIN` on `(ID, locale)` regenerates the AC rows from the TC tables.
- **Rename the string table.** `trinity_string` → `acore_string` is a straight table rename; the column set is identical, so `INSERT ... SELECT` copies it over wholesale.
- **Re-check key columns.** Run `SHOW COLUMNS FROM <table>_locale` on the destination and adjust your generator's `SINGLE_KEY` map (in the Python script) if a key flipped between `entry` and `ID`.
- **DBCs need nothing.** Copy your `patch-<locale>` MPQs as-is — the client doesn't know or care which core authored them.

> ⚠️ Don't blindly copy `*_locale` rows for *base-game* content between forks — the two cores ship slightly different base text and IDs, and you'll create mismatches. Migrate **only your custom rows** (the high entry/ID range you reserved), exactly as you'd migrate your custom base tables.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Text still English after inserting locale rows | Client not actually in that locale | Edit `Config.wtf` → `SET locale "frFR"`, **fully restart Wow.exe** (UI reload won't do it), and confirm the realmlist points at *your* server. |
| Some fields translated, others English on the same NPC | Only some columns filled — the per-field English fallback kicking in | Fill the missing column (e.g. `Title`) in the locale row; empty/NULL cells always fall back to the base English. |
| `.reload` ran but text didn't change | `*_locale` for that table hot-reloads with its **base** table — you reloaded the wrong one, *or* it's a string table | Reload the *base* table (`.reload creature_template`, not a "_locale" name). For `acore_string`/`trinity_string` you must **restart worldserver**. |
| Bulk `INSERT` dies on the first row: "Unknown column 'entry'" | Schema uses `ID`, not `entry` (or vice-versa) on that locale table | `SHOW COLUMNS FROM <table>_locale;` and match exactly — the key column drifts between cores/commits. |
| "Duplicate entry for key PRIMARY" when re-running SQL | You used `INSERT` and the `(key, locale)` row already exists | Use `REPLACE INTO` (or `INSERT ... ON DUPLICATE KEY UPDATE`); never hand-`DELETE` first. |
| German friend sees the translation, UK friend doesn't | enGB client reads `Data\enGB\`, not `Data\enUS\` | Drop a copy of your DBC patch into `Data\enGB\` too (or have UK players use an `enUS` client). |
| Custom **spell/achievement** name still English on a French client | DBC translation never reached the client | The DBC is client-side: edit `_Lang_frFR` in WDBX, pack `patch-frFR-Z.MPQ`, and place it in `Data\frFR\` — editing the DBC on the server does nothing. |
| Translated DBC ignored even though the MPQ is in `Data\frFR\` | Another patch with a higher tag loads after yours and overrides it | Bump your MPQ tag (`patch-frFR-Z.MPQ` loads after `-4`); later tag wins. |
| Client crashes after adding a big localized DBC pack | 32-bit exe out of address space | Apply the **4GB patch** before shipping large DBC packs (see [hosting/launcher tooling](#39-hosting)). |
| Gossip option text won't translate | You keyed `gossip_menu_option_locale` by NPC entry instead of `(MenuID, OptionID)` | Look up the menu via `creature_template.gossip_menu_id`, then key by `(MenuID, OptionID)`. |
| Accented characters show as `é` / boxes in-game | SQL imported as latin1, not UTF-8, or the file saved as the wrong encoding | Set your connection charset to `utf8`/`utf8mb4`, save CSV/SQL as UTF-8, and ensure the column collation is `utf8`. |

---

## Common mistakes & gotchas

- **Editing the base table thinking it's the translation.** English lives in the base table; *only* translations go in `*_locale`. If you overwrite the base `Name` with French, every locale that lacks a row now falls back to French.
- **Putting the index number in the `locale` column.** The DB `locale` column wants the **code** (`'frFR'`), not the index `2`. The index is only for DBC order / Eluna / the `acore_string` columns.
- **Forgetting strings tables need a restart.** `*_locale` tables hot-reload; `acore_string`/`trinity_string` are loaded once at startup — you must restart worldserver.
- **Translating the DBC but never shipping it.** DBC edits are client-side files. Until they're in an MPQ in the right `Data\<locale>\` folder, the player sees nothing new.
- **Wrong `Data\` folder for the locale.** Localized files go in `Data\<locale>\`, locale-neutral assets in root `Data\`. A French DBC in root `Data\patch-Z.MPQ` is invisible to a French client.
- **enGB →  enUS for files.** Same strings (index 0) but a *different folder*. Ship to `Data\enGB\` too if you support UK clients.
- **AC vs TC quest text.** AzerothCore keeps turn-in/request text on `quest_template_locale`; TrinityCore splits it into `quest_offer_reward_locale` / `quest_request_items_locale`. Translating the wrong table = blank turn-in.
- **`entry` vs `ID` assumption.** Don't assume; `SHOW COLUMNS` before every bulk insert.
- **Custom IDs colliding with core updates.** Use `200000+` for `acore_string`/`trinity_string` entries and your reserved high range (`900000+`) for content, so a DB update never overwrites your rows.
- **Machine-translating without native review.** DeepL gets you 80% there; in-game tone, length, and `<name>`-token grammar (gendered articles in FR/DE) need a human pass.
- **Leaving `<name>`/`$N`/`$C` tokens untranslated *or* mangled.** Keep the token verbatim — translate the words *around* it. A translated `<nom>` token just prints literally.

---

## FAQ

**Q: Do I have to translate Blizzard's base-game quests and NPCs?**
No. The base client already ships in every locale, and the `*_locale` tables come pre-populated for base content. You only translate the *custom* content you added (your reserved high entry/ID range). Touching base rows risks mismatches with your core's shipped text.

**Q: A player changed `Config.wtf` to `frFR` and nothing changed. Why?**
Three usual causes: (1) the client wasn't fully restarted (it only reads `Config.wtf` at launch); (2) you only added DB `*_locale` rows but the missing text was a *DBC* string, which needs an MPQ; or (3) you never added a `frFR` row for that specific string, so it correctly falls back to English.

**Q: Can I localize without giving players any files?**
Yes — for everything in the **DB layer** (`*_locale` tables: creatures, items, quests, gossip, npc_text, page_text, POIs). Those are server-side and reach the player automatically. Only **DBC/asset** translations (custom spells, achievements, factions, zones) require shipping a `patch-<locale>.MPQ`.

**Q: What's the difference between `acore_string` and `gossip_menu_option_locale`?**
`gossip_menu_option_locale` translates *content text defined in the DB* (a clickable gossip line). `acore_string`/`trinity_string` translate *engine/command output* referenced by numeric ID from C++ (e.g. `.command` feedback, scheduled announcements). Eluna uses neither automatically — you localize Eluna output yourself with `GetDbLocaleIndex()`.

**Q: If I support 4 languages, do I need 4 rows per string?**
You need one locale row per language *you actually translated* — and never an enUS locale row (English stays in the base table). Untranslated languages simply fall back to English, so partial coverage is safe and never breaks anything.

**Q: Will localized content slow my server down?**
Negligibly. `*_locale` tables are loaded into memory at startup like their base tables; a lookup is a hash hit keyed on locale. The cost is disk/MPQ size on the *client* side for big DBC packs, which is where the 4GB patch matters. See [Performance Tuning](#34-performance).

**Q: How do I find which of my custom strings are still untranslated?**
Run the coverage queries in [files/35-localization-audit.sql](files/35-localization-audit.sql) — a `LEFT JOIN` of each base table to its `_locale` for a given locale, filtered to your custom range, returns exactly the rows still missing.

**Q: My accented characters show as garbage (`é`, `□`). What's wrong?**
An encoding mismatch. Save your SQL/CSV as UTF-8, set the DB connection charset to `utf8`/`utf8mb4`, and confirm the locale column's collation isn't latin1. For DBC, WDBX writes the correct bytes as long as you typed real Unicode into the cell.

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **WDBX Editor** | Open/edit DBC files; shows `_Lang_<locale>` columns as named fields; export back to `.dbc`. The standard DBC tool. | github.com/WowDevTools/WDBX-Editor |
| **HeidiSQL** | Browse/edit the `*_locale` tables, run generated SQL, eyeball missing translations. | heidisql.com |
| **MySQL Workbench / DBeaver** | Heavier DB clients; good for bulk export/import of locale rows to CSV. | mysql.com / dbeaver.io |
| **MPQEditor (Ladislav Zezula)** | Pack the staged DBC/asset tree into `patch-<locale>-Z.MPQ`; console mode for scripting. | zezula.net |
| **Ladik's CascView / MPQ tools** | Inspect existing locale MPQs to see how base game lays out `Data\<locale>\`. | zezula.net |
| **Your `_HD-Tools` MPQ scripts** | The drop-and-go MPQ packing from your HD remaster — reuse it for locale MPQs. | local toolkit |
| **Google Sheets / Excel + the Python generator** | The master translation sheet → `35-localization-sheet-to-sql.py` → SQL. | sheets + included script |
| **DeepL / community translators** | Draft translations; *always* have a native speaker review (machine output reads "off" in-game). | deepl.com / your community |
| **Existing locale packs** | Pre-translated base-game DBC/MPQ sets — so you only localize *custom* content. | the 3.3.5a modding community |

---

## Things to try

- **Translate one NPC end-to-end.** Add `frFR` rows for a custom mob's `Name`/`Title`, `.reload creature_template`, set a test account's client to `SET locale "frFR"`, and confirm it's French while your enUS account is English. The fastest way to *get* the two-layer model.
- **Force the fallback.** Translate only `Name` (not `Title`) for one mob. Log in on `frFR` — the name is French, the title is English. That's the per-field English fallback proving itself; useful to know nothing breaks if a string is missing.
- **Localize a custom spell's tooltip.** Fill `SpellName_Lang_deDE` and `Description_Lang_deDE` in `Spell.dbc` via WDBX, pack `patch-deDE-4.MPQ`, drop it in `Data\deDE\`, and hover the spell on a German client.
- **Drive everything from the sheet.** Put three strings in a CSV, run the Python generator, apply the output, and confirm all three appear. Then change one cell and re-run — see `REPLACE` update it cleanly.
- **Catch your gaps.** Write a query that finds base rows with no matching locale row for a language you claim to support, e.g. `creature_template ct LEFT JOIN creature_template_locale cl ON cl.entry=ct.entry AND cl.locale='frFR' WHERE ct.entry>=900000 AND cl.entry IS NULL`. Your untranslated-content checklist, auto-generated — the full set (orphan rows, duplicates, per-language coverage %) is in [files/35-localization-audit.sql](files/35-localization-audit.sql).
- **Walk the full chain.** Run [files/35-localization-worked-example.sql](files/35-localization-worked-example.sql) against a custom NPC/quest/item you made, reload, and flip a client to `frFR` — the fastest way to see both layers and the fallback at once.
- **Per-player Eluna greeting.** Drop [the Eluna locale script](files/35-localization-eluna-locale.lua) in and watch each test account get greeted in its own language on login.

---

## Localization checklist

- [ ] Decided the supported language set **up front** (translating as you author beats back-filling)
- [ ] Master translation **spreadsheet** exists; one row per string, one column per language
- [ ] `*_locale` rows added for every custom creature / item / quest / gossip / npc_text / page_text / POI
- [ ] Verified key columns (`entry` vs `ID`) against the live schema before bulk-inserting
- [ ] Quest turn-in/request text handled for your core (TC: the `quest_offer_reward`/`request_items` locale tables)
- [ ] Script messages moved into `acore_string` / `trinity_string` with custom IDs (`200000+`)
- [ ] Eluna output localized via `GetDbLocaleIndex()` **with an English fallback**
- [ ] Custom DBC entries have their `_Lang_<locale>` columns filled in WDBX
- [ ] DBCs packed into `patch-<locale>-Z.MPQ` and placed in the correct `Data\<locale>\` folder
- [ ] enGB copy provided if you support UK English clients
- [ ] 4GB patch applied before shipping large localized DBC packs
- [ ] Reloaded (`.reload <table>`) or restarted (string tables) as appropriate, then verified on a real localized client
- [ ] Gap query run ([the audit pack](files/35-localization-audit.sql)): no claimed-but-missing translations, no orphan/duplicate locale rows
- [ ] Client `Config.wtf` actually set to the test locale and Wow.exe **fully restarted** before verifying
- [ ] Locale data backed up with the rest of the world DB (see [Backups](#32-backups))

---

## ✅ You learned

- The **two-layer model**: server-side `*_locale` tables (your DB content) and client-side DBC `_Lang_<locale>` columns (shipped in a `patch-<locale>` MPQ), both selected by the client's one locale setting.
- The **locale codes and index numbers** (`enUS`=0 … `ruRU`=8) and the enGB/enUS gotcha.
- The **complete `*_locale` table map** and shared columns, with the English-base / translation-row fallback rule.
- Localizing **script output** (`acore_string` / `trinity_string`) and **Eluna** (per-player, with fallback).
- The **DBC localized-string layout** (16 slots + flags) and the DBCs you'll actually translate.
- The **`patch-<locale>.MPQ` routing rule** — localized files live in `Data\<locale>\`, not the root.
- The **tools**, **AzerothCore vs TrinityCore** differences, and a **spreadsheet-driven workflow** that scales.

Next: [Animations & Advanced Visual FX](#36-animations-fx) — bring your localized world to life.
