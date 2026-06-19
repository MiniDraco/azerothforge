<!-- pass2-complete -->
# Custom Currencies & Economy

> **The one idea:** in 3.3.5 you don't need to invent a "currency" — you make an **item** and *charge it
> like money* with `ItemExtendedCost.dbc`. Everything else (true currencies, the UI slot, the whole economy)
> is built on top of that one move: **mint a thing players want, then build sinks that take it back.**

![Two ways to make a currency in 3.3.5a — a token item or a true CurrencyTypes.dbc currency — plus the faucet/wallet/sink loop that keeps the economy alive](assets/29-currencies.svg)

Every memorable private server has *its own money*: Cheeky Coins, Donor Tokens, Event Marks, Vote Points,
PvP Marks. Gold inflates and feels generic; a custom currency lets you sell **cosmetics, mounts, boosts, and
prestige** without touching gear power balance — and it gives players a reason to log in. This lesson is the
*complete* guide: both ways to build a currency, every DBC field and DB column that matters, how to mint it
(faucets) and burn it (sinks), how to price vendors with it, and how to **measure and defend** the economy
so it doesn't collapse into inflation. Read [Items](#03-item) and [Vendors & Loot](#07-vendors-loot) first —
this lesson assumes you can already make an item and an NPC vendor.

> 💡 **Two paths, one decision.** **Path A (token item)** = an `item_template` you treat as money; pure SQL +
> one DBC row; no client crash risk; works everywhere. **Path B (true currency)** = a `CurrencyTypes.dbc`
> entry that shows in the top Currency tab; prettier, but needs a matched client DBC patch and double the
> bookkeeping. **Use Path A unless you specifically need the Currency-tab UI.** The diagram above shows both.

---

## Path A — the token **item** (recommended for 99% of servers)

This is how Blizzard's own badge/emblem/honor vendors work, and it needs **zero core changes**. Three moves:

1. **Make the token** — an `item_template` row that is stackable, has **`SellPrice = 0`** (so it can't be
   dumped to a vendor for gold), and a nice icon.
2. **Earn it (faucet)** — drop it from creatures, hand it out as a quest reward, or grant it from
   [Eluna](#05-lua) with `player:AddItem`.
3. **Spend it (sink)** — add **one** `ItemExtendedCost.dbc` row that says "this price = N of item X", then set
   a vendor's `npc_vendor.ExtendedCost` to that row id.

Download the ready-to-apply token: **[files/29-currencies-token-item.sql](files/29-currencies-token-item.sql)**.

### The token's `item_template` fields that actually matter

| Field | Set it to | Why / example |
|---|---|---|
| `entry` | a free custom id (≥ 90000) | the id you reference everywhere; e.g. `91000` "Cheeky Coin" |
| `class` / `subclass` | `0` / `0` | generic; it just sits in bags as a stack |
| `name` | your currency name | shows in tooltip and bags |
| `displayid` | a coin/icon model id | `6639` is a coin pile; browse displayids in DBC or wow.tools |
| `Quality` | `0`–`7` | colour of the name; `4` = epic purple for prestige feel |
| `stackable` | e.g. `1000` | how many fit one bag slot — set ≥ your max realistic balance |
| `MaxCount` | `0` or a cap | `0` = unlimited owned; set `50000` to hard-cap a wallet |
| **`SellPrice`** | **`0`** | **critical** — stops players selling the token to a vendor for gold |
| `BuyPrice` | `0` (usually) | leave 0; a token isn't bought for gold |
| `bonding` | `1` for BoP | set Bind-on-Pickup if the currency must **not** be tradable/AH-able; `0` = freely traded |
| `Flags` | `0` (or `+4096`) | add `4096` (Conjured) only if you want it to vanish on logout |
| `FlagsExtra` | `0` | leave default; not needed for a plain token |
| `InventoryType` | `0` | `0` = not equippable; a currency is bag-only, never worn |
| `BuyCount` | `1` | how many you'd get per "buy" if ever sold for gold — irrelevant when `BuyPrice = 0` |
| `Material` | `1` | sound/feel when picked up; `1` is fine, purely cosmetic |
| `RequiredLevel` | `0` | `0` = anyone can hold it; raise if a starter zone shouldn't see it |
| `ScriptName` | empty | leave blank for a token; only used if you bind a C++/Eluna item script |
| `duration` | `0` | seconds before the item auto-deletes; **set this** (e.g. `2592000` = 30 days) for a *self-expiring* event token — no cleanup job needed |
| `Description` | flavour text | "Spend it at the Cheeky Quartermaster." |

> ⚠️ **Always set `SellPrice = 0`.** If you forget, players will vendor your currency for gold — instantly
> converting your token economy into the gold economy you were trying to escape, and creating an infinite
> gold faucet if you also drop the token freely.

### Spending it: `ItemExtendedCost.dbc`

`npc_vendor.ExtendedCost` is a foreign key into `ItemExtendedCost.dbc`. Each DBC row is a **non-gold price**:
a mix of up to **5 items**, plus **honor**, **arena points**, and an optional **arena-rating gate**. To charge
"50 Cheeky Coins" you add **one row** and point your vendor at it. Full column reference and editing steps:
**[files/29-currencies-extendedcost.txt](files/29-currencies-extendedcost.txt)**.

| DBC column | Meaning | Why / example |
|---|---|---|
| `ID` | the row id | what you put in `npc_vendor.ExtendedCost`; pick a free id like `5000` |
| `HonorPoints` | honor cost | `1500` to also charge honor; `0` for none |
| `ArenaPoints` | arena-point cost | for PvP vendors |
| `ArenaBracket` | `0`/`1`/`2`/`3` | rating gate: none / 2v2 / 3v3 / 5v5 (PvP vendors — see [PvP & Battlegrounds](#26-pvp)) |
| `RequiredArenaSlot` | usually `0` | legacy slot field; leave `0` for any custom currency |
| `RequiredItem[0..4]` | item entries charged | **slot 0 = your token `91000`** (0-indexed!); up to 5 different items |
| `RequiredItemCount[0..4]` | how many of each | slot-0 count `50` = "50 Cheeky Coins" |
| `RequiredPersonalArenaRating` | min rating to buy | `0` for PvE currencies |
| `ItemPurchaseGroup` | reserved | leave `0`; unused on 3.3.5 |

> ⚠️ **Client DBC and server DBC must be identical.** Edit `ItemExtendedCost.dbc`, ship it to **every player**
> inside a patch MPQ (see [Textures & MPQ](#02-texture) / [Packaging](#18-packaging)) **and** drop the same
> file in the server's `dbc/` folder, then restart. If only one side has row 5000, the price shows wrong or the
> buy silently fails.

### Wiring the vendor

Set `npc_vendor.ExtendedCost` to your DBC row and the item shows its price as a **stack of your token icon**.
Ready vendor stock: **[files/29-currencies-vendor.sql](files/29-currencies-vendor.sql)**.

| `npc_vendor` column | Meaning | Why / example |
|---|---|---|
| `entry` | the vendor creature's entry | `900401` Cheeky Quartermaster |
| `slot` | display order | `0,1,2…`; `0` lets the server order |
| `item` | item_template entry being sold | `49623` (Shadowmourne) etc. |
| `maxcount` | stock limit | `0` = unlimited; `1` = a unique mount |
| `incrtime` | restock seconds per unit | only used when `maxcount > 0` |
| **`ExtendedCost`** | DBC row id = the price | `5000` → "50 Cheeky Coins"; reuse one row across many items |
| `VerifiedBuild` | keep `0` | for custom rows |

> 💡 **Gold + token together.** `ExtendedCost` (tokens/honor) and the item's `BuyPrice` (gold) **stack** on the
> same purchase. Want "50 coins *and* 100g"? Set both. Want token-only? `BuyPrice = 0`.

### Reusing and scaling ExtendedCost rows

One DBC row is a *price*, not a price-per-item — so **one row can price hundreds of items**. Build a small
"price book" of rows once and reference them forever:

| DBC row id | What it means | Use it for |
|---|---|---|
| `5000` | 50 × token `91000` | common cosmetics, single transmog pieces |
| `5001` | 100 × token `91000` | uncommon pieces, pets |
| `5002` | 250 × token `91000` | rare mounts |
| `5003` | 1000 × token `91000` | prestige / "whale" items |
| `5010` | 50 × token + 1500 honor | hybrid PvE/PvP vendor |

Pick row ids in a band well above the Blizzard rows (those run up into the ~2900s on 3.3.5), so a future core
update never overwrites yours. Document your price book in a comment in the vendor SQL so future-you remembers
what `5002` means.

📸 *Screenshot slot: the Cheeky Quartermaster's vendor window showing an item priced as "50 Cheeky Coin" → save as assets/shots/29-currencies-vendor.png*

---

## Worked example — "Cheeky Coin" from zero to in-game

This is the whole Path A loop, in order, exactly as you'd type it. The full script is
**[files/29-currencies-walkthrough.sql](files/29-currencies-walkthrough.sql)**; here's the narrative with the
expected result at every step. Scenario: a coin (`91000`) that **drops from a world boss**, **can't be vendored
for gold**, and **buys a cosmetic mount (50 coins) and a transmog tabard (10 coins)** at NPC `900401`.

1. **Mint the token (world DB).** Insert `item_template` entry `91000` "Cheeky Coin" with `SellPrice = 0`,
   `bonding = 1` (BoP, so it can't be traded or duped between accounts), `stackable = 1000`, `displayid = 6639`.
   *Result so far:* nothing in-game yet — the item just exists.

2. **Make the vendor (world DB).** Insert `creature_template` entry `900401` "Cheeky Quartermaster" with
   `npcflag = 128` (VENDOR), `faction = 35` (friendly to all). Spawn it where you stand with the GM command
   `.npc add 900401`. *Result:* an NPC stands there but sells nothing.

3. **Add the price rows in `ItemExtendedCost.dbc` — on BOTH sides.** Edit the DBC in WDBX Editor and add:
   - row `5000` = `RequiredItem[0]=91000`, `RequiredItemCount[0]=50` (the mount price);
   - row `5004` = `RequiredItem[0]=91000`, `RequiredItemCount[0]=10` (the tabard price).
   Save it into your **client** patch MPQ (every player gets it) **and** copy the identical file to the
   **server** `dbc/` folder. **Restart `worldserver`** — DBC is read once at startup, *not* on `reload`.
   *Result:* the prices now "exist" but no vendor uses them yet.

4. **Stock the vendor (world DB).** Insert two `npc_vendor` rows for `entry 900401`: slot 0 sells the mount
   item with `ExtendedCost = 5000`, slot 1 sells the tabard with `ExtendedCost = 5004`. Run
   `.reload npc_vendor` (this one *is* reloadable — only the DBC needed a restart). *Result:* open the
   Quartermaster and the mount shows **"50 [coin icon]"**, the tabard **"10 [coin icon]"**.

5. **Wire the faucet (world DB).** Add a `creature_loot_template` row so world boss `900500` drops 5 coins
   (`MinCount = MaxCount = 5`, `Chance = 100` for testing — lower it for live). Run
   `.reload creature_loot_template`. *Result:* killing `900500` drops 5 Cheeky Coins.

6. **Test the full loop.** As GM, `.additem 91000 60` to top up, kill the boss to confirm the drop, then buy:
   the mount removes 50 coins and is learned; the tabard removes 10. Finally try to sell a coin to any normal
   merchant — **it has no sell value** (`SellPrice = 0`), proving the gold-leak is closed.

That's a complete, self-contained custom economy: a faucet (boss drop), a sink (cosmetic vendor), and a
sell-proof token, with no core recompile.

---

## Path B — a "real" currency (`CurrencyTypes.dbc`)

A **true currency** lives in the **Currency tab** of the character pane (like Honor, Arena Points, Emblems of
Frost). It is **not a bag item** — the balance is stored server-side in `character_currency` and shown by a
client UI that is driven by DBCs. That's prettier, but it means you must ship a **matched client DBC patch to
every player** and a recompile-free **but** crash-prone data change. Full walkthrough:
**[files/29-currencies-true-currency.txt](files/29-currencies-true-currency.txt)**.

### The DBC files involved

| DBC | Key columns | Why / example |
|---|---|---|
| `CurrencyTypes.dbc` | `ID` | the currency id you pass to `ModifyCurrency`/`GetCurrency`; pick a free id (Blizzard's run up to ~400s on 3.3.5) |
| `CurrencyTypes.dbc` | `ItemID` | the `item_template` entry that supplies the currency's **name, icon, and tooltip** — you still need that DB row |
| `CurrencyTypes.dbc` | `Category` | FK into `CurrencyCategory.dbc` — which heading it sits under in the tab |
| `CurrencyTypes.dbc` | `BitIndex` | the bit-slot the client uses to track it; **must be unique** across all currencies — a collision blanks the tab or crashes the client |
| `CurrencyCategory.dbc` | `ID` | category id referenced by `CurrencyTypes.Category` |
| `CurrencyCategory.dbc` | `Flags` | `0` = normal section; controls collapse/visibility behaviour |
| `CurrencyCategory.dbc` | `Name_Lang[16]` | the localized section heading, e.g. "Cheeky Currencies"; fill index `0` (enUS) at minimum (see [Localization](#35-localization)) |
| `item_template` (DB) | the `ItemID` row | still needed so the client can pull the currency's name, `displayid` icon, and tooltip — set its `Quality` for the name colour too |

### Granting & spending a true currency

| Method | Where | Why / example |
|---|---|---|
| `player:ModifyCurrency(id, amount)` | [Eluna](#05-lua) | positive grants, negative removes; `ModifyCurrency(400, 50)` |
| `player:GetCurrency(id)` | Eluna | read a balance before spending (server-side gate) |
| `.modify currency 400 50` | GM command (TrinityCore-style) | quick test grant; AC syntax may differ |
| `character_currency` table | DB | per-character storage of record — columns below |

**`character_currency` columns (the storage of record):**

| Column | Meaning | Why / example |
|---|---|---|
| `guid` | character GUID | which character owns this balance |
| `currency` | the `CurrencyTypes.dbc` `ID` | which currency this row is; one row per (guid, currency) |
| `totalCount` | the lifetime/total held | the number the player sees in the tab |
| `weekCount` | earned this week | drives weekly caps (Conquest-style); `0` if you don't cap |
| `flags` | client flags | usually `0`; controls "seen"/header state |

> ⚠️ **Hand-editing `character_currency` needs a relog.** Like inventory rows, the client caches the balance.
> Edit it only while the character is **offline**, or change it via `ModifyCurrency` on a live character instead.

| Why-not column | Where | Note |
|---|---|---|
| `ItemExtendedCost.RequiredCurrency[]` | DBC | exists on Cata+ clients, **not** 3.3.5 — so true-currency vendor pricing in 3.3.5 still leans on the item path |

> ⚠️ **The 3.3.5 catch.** Because 3.3.5's `ItemExtendedCost.dbc` has **no currency columns**, the cleanest way
> to *charge* at a vendor is still a **token item**. Many servers therefore run a true currency *for the pretty
> UI number* **and** a parallel token item *for vendor pricing* — double bookkeeping. That overhead is exactly
> why **Path A is recommended**. Pick Path B only when the top-bar UI slot is genuinely worth it.

> 💡 **`BitIndex` collisions crash the client.** Every `CurrencyTypes.dbc` row needs a unique `BitIndex`. Pick
> a high unused value; if the Currency tab is blank or the client crashes at login, that's the usual culprit
> (or client/server DBC mismatch).

---

## Faucets — minting the currency

A **faucet** is anything that *creates* currency. You have four, in rough order of control:

| Faucet | How | Why / example |
|---|---|---|
| **Loot drop** | `creature_loot_template` row for the token (see [Vendors & Loot](#07-vendors-loot)) | passive farming; tune `Chance` carefully — it's your main inflation lever |
| **Quest reward** | `quest_template` `RewardItem` (or `RewardCurrency` for true currencies) | one-time, controllable; great for "complete the campaign → 100 coins" (see [Story & Quests](#06-story)) |
| **Achievement reward** | grant via [Eluna](#05-lua) on the achievement-earned hook | tie a prestige currency to milestones — see [Achievements, Titles & Factions](#23-achievements-titles-factions) |
| **Eluna grant** | `player:AddItem(91000, n)` / `player:ModifyCurrency(id, n)` | scripted rewards: boss kills, dailies, events, vote callbacks |
| **GM / event hand-out** | `.additem 91000 50` or `.send items` | manual prizes, compensation, contests |

Scripted faucets (boss reward, once-per-day daily, plus a token **sink** NPC) are in
**[files/29-currencies-faucets.lua](files/29-currencies-faucets.lua)** — and **every grant re-checks
conditions server-side**, the rule from [Security](#33-security): never let a forged client packet farm
currency.

> 💡 **Eluna event ids used in the example:** `4` = `CREATURE_EVENT_ON_DIED`, `18` = `PLAYER_EVENT_ON_CHAT`,
> gossip `1` = `ON_HELLO`, `2` = `ON_SELECT`. See [Eluna Scripting](#05-lua) for the full event list.

> ⚠️ **A faucet with no gate is an exploit.** A "claim your daily" command that just does `AddItem` can be
> spammed forever. Gate it on a **server-side record** (a timestamp in `GetData`/`SetData` or a custom table),
> check it *before* granting, and write it *after*. The Lua example shows the pattern.

---

## Sinks — burning the currency

A **sink** *destroys* currency (it doesn't move it between players — it leaves the economy). Without sinks,
balances only ever grow → **inflation** → your currency becomes worthless. The big ones:

| Sink | How | Why / example |
|---|---|---|
| **Cosmetic vendors** | `npc_vendor` + `ExtendedCost` priced in tokens | the healthiest sink — drains currency for mounts/transmog/titles with **zero power impact** |
| **Service NPCs** | Eluna gossip that `RemoveItem`s then grants a buff/teleport/rename | "20 coins → flight blessing" (in the faucets Lua) |
| **Repair cost** | `Rate.RepairCost` in `worldserver.conf` | the #1 *gold* sink; `1.5`–`2.0` meaningfully drains gold |
| **Auction House cut** | `Rate.Auction.Cut` / `Rate.Auction.Deposit` | the AH commission is destroyed gold; a live market is a passive sink |
| **Respec / talent reset** | core default (cost climbs with use) | keep it nonzero so re-speccing is a real cost |
| **Mount / riding / training** | trainer costs | early-game gold sinks — don't zero them out |
| **High-cost prestige items** | a 5000-coin mount nobody *needs* | gives whales something to chase, draining the top of the wealth curve |

The economy dials live in `worldserver.conf` — copy what you need from
**[files/29-currencies-sink-rates.conf](files/29-currencies-sink-rates.conf)** (see [Server Config &
Rates](#30-server-config) for the complete list).

| `worldserver.conf` key | Faucet/Sink | Why / example |
|---|---|---|
| `Rate.Drop.Money` | faucet | gold per kill; raise = more inflation |
| `Rate.Drop.Item.Poor … Epic` | faucet | grey-item drops become vendor gold; a hidden faucet |
| `Rate.Quest.Money.Reward` | faucet | gold from quest turn-ins |
| `Rate.Quest.Money.Max.Level.Reward` | faucet | quest gold while at max level |
| `Rate.RepairCost` | **sink** | strongest tunable gold sink |
| `Rate.Auction.Cut` | **sink** | AH commission destroyed on sale |
| `Rate.Auction.Deposit` | **sink** | partial sink on unsold listings |
| `Rate.Auction.Time` | tuning | auction duration scaling |
| `StartPlayerMoney` | faucet | gold a new character begins with |

> 💡 **Cosmetic-first is the golden rule.** Spend your currency on **looks, not power** — mounts, transmog,
> titles, pets, toys. Players sink huge amounts chasing prestige, and you never unbalance gear or PvP. A
> currency that only buys best-in-slot gear breaks your server within a week.

---

## AzerothCore vs TrinityCore — where it differs

| Topic | AzerothCore | TrinityCore |
|---|---|---|
| Token-item path | identical | identical |
| DBC location (server) | `<build>/data/dbc/` (the path set by `DataDir` in `worldserver.conf`, then `/dbc/`) | `<datadir>/dbc/` |
| `npc_vendor` table name | `npc_vendor` | `npc_vendor` (same) |
| `npc_vendor` PvP column | no `PlayerConditionID` style extras | has extra cols on some 3.3.5 builds — match your schema, don't assume |
| `creature_loot_template` column case | `Entry`, `Item`, `Reference`, `Chance`, `GroupId`, `MinCount`, `MaxCount` | same column names; **older TC dumps used `item`/`ChanceOrQuestChance`** — check your build's schema before bulk-inserting |
| `ItemExtendedCost.dbc` schema | same (17 cols, build 12340) | same |
| `character_currency` columns | `guid`, `currency`, `totalCount`, `weekCount`, `flags` | `guid`, `currency`, `totalCount`, `weekCount`, `flags` — but **column set varies by fork**; `DESCRIBE character_currency;` before scripting |
| GM currency command | provided by module (e.g. `mod-account-currency`); base AC has **no** built-in `.currency` | `.modify currency <id> <amount>` is built in |
| GM additem (token path) | `.additem 91000 50` | `.additem 91000 50` (same) |
| Eluna currency methods | `ModifyCurrency`/`GetCurrency` exist **only if** your Eluna build exposes them; many AC Eluna builds don't fully wire 3.3.5 currencies — **token path is safer on AC** | same caveat; verify on your build |
| AH bot for market seeding | `mod-ah-bot` (official AC module) | 3rd-party AH bot script |
| Custom-id safety band | items `≥ 90000`, ExtendedCost rows `≥ 5000`, creatures `≥ 900000` | same convention recommended |

> 💡 Neither core needs a **source recompile** for currencies — both paths are **data only** (DB rows + DBC
> files). That's why even C++-shy admins can do all of this.

> ⚠️ **On AzerothCore, prefer the token item even for "real currency" feel.** Base AC ships **no** GM currency
> command and its Eluna currency bindings are inconsistent across builds, so Path B often means installing a
> module *and* doing the DBC work. Unless you specifically need the top-bar tab, Path A on AC is far less
> fragile. Always run `DESCRIBE character_currency;` and confirm `ModifyCurrency` exists before committing to
> Path B.

---

## Tools

| Tool | What it does | Where to get it |
|---|---|---|
| **HeidiSQL / MySQL Workbench** | edit `item_template`, `npc_vendor`, run the economy-audit SQL | heidisql.com / mysql.com |
| **WDBX Editor** | open/edit `ItemExtendedCost.dbc`, `CurrencyTypes.dbc` directly | github (WDBXEditor) |
| **DBC2CSV / CSV2DBC** | round-trip DBCs through a spreadsheet for bulk edits | github |
| **CASCExplorer / MPQ tools** | extract DBCs from the client; repackage into a patch MPQ | github / your `_HD-Tools` set |
| **Eluna** | server-side faucets/sinks, gossip service NPCs, daily gates | AzerothCore/TrinityCore Eluna module |
| **Keira3** | web GUI for editing creatures/items/vendors/loot visually | github (azerothcore/Keira3) |
| **mod-ah-bot** | seeds the Auction House so the market (a sink) actually works | AzerothCore modules |
| **wow.tools / displayid lists** | find icon `displayid`s for your token | wow.tools |

---

## Things to try

- **A vote-points currency.** Your [website](#31-website) vote callback grants a token via SOAP/Eluna; spend
  it at a "Voter's Vault" vendor. Gate the grant server-side so the callback can't be replayed
  ([Security](#33-security)).
- **A tiered prestige currency.** "Honor Marks" earned only from world bosses, buying a 5000-mark mount —
  pure prestige sink that drains your richest players.
- **An event currency that expires.** Hand out "Brewfest Tokens" during an event ([Events &
  Triggers](#27-events-triggers)); after it ends, an Eluna job (or a manual audit-SQL wipe) removes leftovers
  so they don't pollute next year.
- **Convert gold → token at an exchange NPC.** Gossip NPC: "Trade 10,000g for 1 coin" — a *massive* gold sink
  that bootstraps your token economy off existing gold.
- **Measure before/after.** Run the economy-audit SQL, change one `Rate.*`, wait a week, run it again. Watch
  total money supply and the wealth-bracket distribution actually move.
- **A double price.** Make one item cost `50 coins + 1500 honor` by filling both `RequiredItem[0]` and
  `HonorPoints` in the same `ItemExtendedCost.dbc` row.

📸 *Screenshot slot: HeidiSQL running query #1 from the audit SQL, showing total realm gold trending → save as assets/shots/29-currencies-audit.png*

---

## Measuring & defending the economy

You can't balance what you can't see. **[files/29-currencies-economy-audit.sql](files/29-currencies-economy-audit.sql)**
gives you: total money supply, wealth-bracket distribution, total tokens in circulation, top hoarders, true-
currency balances, AH activity, and an **emergency wipe** if you over-mint during testing.

- **Watch the money supply trend**, not the snapshot. Gold/tokens steadily climbing with flat sinks = building
  inflation. Add a sink before prices spiral.
- **Hunt dupes.** A single character with 100× everyone else's tokens is a dupe/exploit tell — investigate
  before it floods the market. The "top holders" queries surface them.
- **Defend the faucets.** Every Eluna/SOAP grant must validate **server-side** (alive, eligible, not already
  claimed). A forged "I killed the boss" packet or a replayed vote callback is the classic currency exploit —
  see [Security](#33-security).
- **Back up before economy surgery.** Wipes and rate changes are hard to undo; snapshot the DB first
  ([Backups](#32-backups)).

> ⚠️ Editing balances by hand (`item_instance` deletes, `character_currency` updates) requires players to
> **relog** for their client to refresh. Never hand-edit a logged-in character's inventory rows.

### Economy design in one page

Three forces decide whether your economy feels good:

| Force | What it is | How to tune it |
|---|---|---|
| **Mint rate** | currency entering per player per hour | loot `Chance`, quest rewards, daily amounts, `Rate.*` faucets |
| **Burn rate** | currency leaving per player per hour | vendor prices, service-NPC costs, repair/AH/respec sinks |
| **Velocity** | how fast it changes hands | a live AH (mod-ah-bot) and player-to-player trade keep it circulating |

A healthy server keeps **mint ≈ burn** at the population's average play rate, so a casual player can afford
*something* every session but a no-lifer can't trivialise the prestige tier in a day. The classic mistakes:

- **All faucet, no sink** → numbers balloon, prices spiral, the currency becomes meaningless within weeks.
- **All sink, no faucet** → players grind forever for nothing, get bored, and leave.
- **Power for sale** → a token-bought best-in-slot item destroys gear progression and PvP balance overnight.
  Keep the currency on **cosmetics, convenience, and prestige**.

> 💡 **Stagger your sinks across the wealth curve.** Cheap cosmetics drain new players; a 1000-coin mount
> drains veterans; an exchange NPC drains gold hoarders. One sink can't reach everyone — layer several so
> every tier of player always has something to spend on.

### Common problems and fixes

| Symptom | Likely cause | Fix |
|---|---|---|
| Vendor shows the item for **gold**, not tokens | `npc_vendor.ExtendedCost` is `0` or the DBC row is missing | set `ExtendedCost` to your row id; confirm the row exists on the server `dbc/` |
| Buying **silently fails** / "you can't afford that" | client DBC and server DBC don't match | ship the *same* `ItemExtendedCost.dbc` to both sides; restart |
| Players are **selling the token for gold** | `SellPrice` isn't `0` on the token | set `item_template.SellPrice = 0` |
| Token **stacks won't combine** past a small number | `stackable` too low | raise `stackable` (e.g. `1000`) |
| (Path B) **Currency tab blank** or client crash at login | `BitIndex` collision or DBC mismatch | give every `CurrencyTypes.dbc` row a unique `BitIndex`; match client/server DBC |
| Daily/vote reward can be **claimed repeatedly** | grant isn't gated server-side | store + check a timestamp/record *before* granting (see faucets Lua) |
| Hand-edited balance **doesn't show** in-game | client cache | have the player relog; never edit a logged-in character's rows |
| Vendor window is **empty** / shows nothing | `npc_vendor` rows didn't load, or `npcflag` lacks `128` (VENDOR) | run `.reload npc_vendor`; confirm `creature_template.npcflag & 128`; re-spawn the NPC if you changed the template |
| Edited the DBC but the **new price never appears** | you used `.reload` instead of a full restart | DBC is read **only at worldserver startup** — stop and restart the server, don't `reload` |
| Price shows **"50" but a different icon** than your coin | the item used in `RequiredItem[0]` differs from your token, or its `displayid` is wrong | point `RequiredItem[0]` at the exact token entry; the price icon is the token's `displayid` |
| Loot drops **0 coins** or wrong amount | `Chance` is `0`, or `MinCount`/`MaxCount` blank, or wrong `Entry` | set `Chance` (1–100), `MinCount`/`MaxCount` ≥ 1, and `Entry` = the creature's entry; `.reload creature_loot_template` |
| Buying says **"Item cannot be found"** / item missing | the *sold* item entry in `npc_vendor.item` doesn't exist in `item_template` | create the sold item first; ExtendedCost only sets the price, not the product |
| Coins **vanish on logout** unexpectedly | token has `Flags` bit `4096` (Conjured) or a `duration` set | clear Conjured / `duration` unless you *want* expiry |
| (Path B) `.modify currency` says **unknown command** | you're on AzerothCore (no built-in currency command) | use a module's command, or grant via Eluna `ModifyCurrency`, or test on TC |

---

## Common mistakes & gotchas

- **`reload` does NOT reload DBCs.** `.reload npc_vendor` / `.reload creature_loot_template` work because those
  are DB tables. `ItemExtendedCost.dbc`, `CurrencyTypes.dbc`, and friends are loaded **once at startup** — any
  DBC change requires a **full `worldserver` restart**.
- **Both client AND server need the same DBC.** The client renders the price; the server validates the
  purchase. If only one side has your row, the price shows wrong *or* the buy silently fails. Ship the *identical*
  file to the client patch MPQ **and** the server `dbc/` folder.
- **`SellPrice = 0` is non-negotiable.** Any nonzero sell price turns your token into a gold faucet the moment a
  player right-clicks it at a merchant. This is the single most common economy-breaking mistake.
- **ExtendedCost is a *price*, not a per-item field.** One row = one price you can reuse on hundreds of items.
  Don't make a new DBC row for every product — build the small "price book" and reference it.
- **Charge slot is `RequiredItem[0]`, not `RequiredItem[1]`.** The arrays are **0-indexed**. Putting the token in
  slot 1 and leaving slot 0 empty produces a broken/zero price.
- **AC vs TC column case & names.** `creature_loot_template` and `character_currency` schemas drift between
  forks and dump ages. `DESCRIBE <table>;` before bulk-inserting rather than copying another server's SQL blind.
- **Custom-id collisions.** Stay in your bands — items `≥ 90000`, ExtendedCost rows `≥ 5000`, creatures
  `≥ 900000` — so a future core DB update never overwrites your rows. Blizzard ExtendedCost ids run into the
  ~2900s; staying ≥ 5000 keeps you clear.
- **Faucets without a server-side gate are exploits.** A "claim daily" gossip that just `AddItem`s can be spammed.
  Always check-then-write a timestamp/record **server-side** (see [Security](#33-security)).
- **`BitIndex` collisions (Path B) crash the client at login.** Every `CurrencyTypes.dbc` row needs a unique
  `BitIndex`. A blank Currency tab or a login crash is almost always this or a client/server DBC mismatch.
- **BoP vs tradable is a design choice, not a default.** `bonding = 0` lets players trade/AH the token (good for
  a market currency, bad for an anti-dupe one). `bonding = 1` (BoP) locks it to the earner. Decide deliberately.
- **Editing a *logged-in* character's rows does nothing visible.** `item_instance` and `character_currency` are
  cached client-side; the player must relog. Edit offline characters only.

---

## FAQ

**Q: Should I use Path A (token item) or Path B (true currency)?**
A: Use **Path A** unless you specifically want the number to appear in the top **Currency tab** of the character
pane. Path A is pure SQL + one DBC row, can't crash the client, and works identically on AzerothCore and
TrinityCore. Path B needs a matched client DBC patch, a unique `BitIndex`, and — because 3.3.5's
`ItemExtendedCost.dbc` has no currency columns — you *still* usually need a parallel token item just to price
vendors. That double bookkeeping is rarely worth one UI slot.

**Q: Why does my vendor show the item priced in gold instead of my token?**
A: `npc_vendor.ExtendedCost` is `0`, or the DBC row it points at doesn't exist on the server. Set `ExtendedCost`
to your row id, confirm the row is in the server's `dbc/ItemExtendedCost.dbc`, then **restart** (not reload).

**Q: Can one item cost both my token AND gold?**
A: Yes. `ExtendedCost` (tokens/honor/arena) and the sold item's `BuyPrice` (gold) **stack** on the same
purchase. Set both for "50 coins *and* 100g"; set `BuyPrice = 0` for token-only.

**Q: Can one item cost two *different* tokens at once?**
A: Yes — one `ItemExtendedCost.dbc` row holds up to **5 different items** in `RequiredItem[0..4]` with matching
counts. E.g. `RequiredItem[0]=91000 (50)` + `RequiredItem[1]=91001 (10)` charges both in a single buy.

**Q: How do I make an event token that disappears after the event?**
A: Three options. (1) Set the item's `duration` field (seconds) so each coin auto-deletes — fully hands-off.
(2) An [Eluna](#05-lua) job that `RemoveItem`s leftovers when the event ends. (3) A manual audit-SQL wipe.
Option 1 is cleanest for "Brewfest Tokens" style currencies — see [Events & Triggers](#27-events-triggers).

**Q: My DBC edit isn't taking effect even though I saved it — what's wrong?**
A: Two usual causes: you ran `.reload` (DBCs only load at **startup** — restart `worldserver`), or you edited
only one side (the client patch MPQ and the server `dbc/` file must be **byte-identical** rows). Confirm both,
restart, and clear the client cache (delete the client's `Cache/` folder) if the price still looks stale.

**Q: How do I stop players duping or farming my currency?**
A: Make the token **BoP** (`bonding = 1`) so it can't be traded/AHed, gate every scripted faucet on a
**server-side** check (alive, eligible, not already claimed — never trust a client packet), and run the
economy-audit SQL to spot a character holding 100× everyone else. See [Security](#33-security) and
[Backups](#32-backups) before any economy surgery.

---

## Your currency checklist

- [ ] Token `item_template` created with **`SellPrice = 0`**, sane `stackable`, nice `displayid`
- [ ] `ItemExtendedCost.dbc` row added on **both** client patch MPQ **and** server `dbc/`, then restarted
- [ ] Vendor wired: `npc_vendor.ExtendedCost` points at the DBC row; price shows the token icon in-game
- [ ] At least one **faucet** live (loot/quest/Eluna) — and **gated server-side** so it can't be spammed
- [ ] At least one strong **sink** live (cosmetic vendor / service NPC / repair cost)
- [ ] Cosmetic-first: currency buys looks/prestige, **not** raw power
- [ ] (Path B only) `CurrencyTypes.dbc` `BitIndex` unique; client/server DBC match; tab shows correctly
- [ ] Economy-audit SQL bookmarked; money supply + wealth distribution checked on a schedule
- [ ] DB backed up before any wipe or rate change

---

## ✅ You learned

- The robust **token-item + `ItemExtendedCost`** currency (Path A): make a `SellPrice 0` item, add one DBC
  row, point a vendor at it — no core changes.
- Every field that matters on `item_template`, `ItemExtendedCost.dbc`, and `npc_vendor`, with why/example.
- **Path B** — true `CurrencyTypes.dbc` currencies for the top-bar UI slot — and the 3.3.5 catch that makes
  Path A simpler.
- **Faucets vs sinks**: the full list of ways to mint and burn, plus the `worldserver.conf` rate dials.
- **Cosmetic-first** economy design, AzerothCore vs TrinityCore differences, the real tools, experiments to
  try, and how to **measure and defend** the economy server-side.

Next: [Server Config & Rates](#30-server-config) — the start of the operations module, where these economy
dials live alongside every other tunable on your realm.
