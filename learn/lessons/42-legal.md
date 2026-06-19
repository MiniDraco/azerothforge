<!-- pass2-complete -->
# Legal, Ethics, Safety & Donations

> **The one idea:** a private 3.3.5a realm lives in a copyright grey-to-red area, and the single
> biggest thing that turns "grey" into "red" is **money** — so run a small, quiet, non-commercial,
> player-first community, and you keep both the legal risk and the harm to your players near the floor.

![The risk ladder of a private realm: the WoW IP reality on one side, a low-to-high risk ladder (quiet hobby → cover-costs donations → cosmetic perks → public profile → selling power) leading to the typical worst case (a cease & desist), and the player-first data duties you owe](assets/42-legal.svg)

> ⚠️ **This lesson is information, NOT legal advice.** It is the honest, practical landscape as it
> is generally understood — not a legal opinion, and not a guarantee. Laws differ by country and
> change over time. For anything that actually matters to *you* — a letter, a payment, a partnership,
> a real decision — **talk to a qualified lawyer in your own jurisdiction.** Nothing here creates a
> lawyer–client relationship, and following it does not make you immune to anything.

This is the part most modding guides skip entirely. You've learned to build content
([Items](#03-item), [Custom Creature](#04-creature)), script behavior ([Eluna Scripting](#05-lua)),
tune the world ([Server Config & Rates](#30-server-config)), stand up a [website](#31-website),
keep [backups](#32-backups), and lock the box down ([Security](#33-security)). Running a realm is the
*last* skill: doing it **honestly and responsibly**, so you don't hurt yourself and you don't hurt
the people who trust you with their accounts. Let's make it exhaustive.

---

## 1. The IP reality — be honest with yourself

World of Warcraft, its client, art, sounds, names, and lore are **Blizzard Entertainment's
intellectual property** (copyright + trademark). A private server combines a few distinct things,
and it helps to separate them because they don't carry the same weight:

| Thing | Whose IP | Risk read | Why / example |
|---|---|---|---|
| **The emulated server software** (AzerothCore / TrinityCore) | Open-source community code (clean-room) | Lower on its own | The *cores themselves* are open-source projects you can legally download and compile ([Engine Setup](#01-engine)). Running software isn't the same as distributing Blizzard's art. |
| **The game client** (`WoW.exe`, MPQs, art) | Blizzard | Higher if *you* distribute it | Players generally must already own a legitimate 3.3.5a client. Hosting/handing out Blizzard's client files is direct copyright distribution — avoid it. |
| **Game content/data** (maps, DBC, spells, models) | Blizzard | Grey | Your server uses Blizzard's data to emulate the game. This is the heart of the grey area. |
| **Your *own* custom content** | **You** | Yours to license | A custom item, a hand-written [quest](#06-story), an original [Lua script](#05-lua), your website code — these are your work. You own them; Blizzard's assets you do not. |
| **Trademarks / branding** | Blizzard | Higher when commercial/public | Calling yourself "Official WoW" or using Blizzard logos invites trademark trouble on top of copyright. Don't imply affiliation. |

**The honest summary:** emulation of a live game like this is generally considered **copyright
infringement**, and rights-holders have at times sent cease-and-desist letters and pursued legal
action — historically **most aggressively against servers that make money or get big and loud.**
That is the landscape. It is neither "totally fine" nor "you'll be sued tomorrow."

> 💡 **The mental model that keeps you safe:** treat your realm as a **hobby and a community
> project, not a business.** Almost every good legal *and* ethical decision falls out of that one
> frame. Building your finances, identity, or future around it is where people get hurt.

> ⚠️ **Don't be reckless, and don't panic.** Both extremes are wrong. Reckless (selling power,
> mass-advertising, distributing the client) maximizes risk. Panicking (assuming you'll be jailed
> for a hobby server) is also wrong. The healthy middle is *small, quiet, non-profit, player-first*.

---

## 2. The risk ladder — what actually moves the needle

Not all realms carry the same risk. The diagram above is a **ladder**: the higher you climb, the
more legal attention you invite. Here is the full ladder with the "why" for each rung.

| Rung (low → high risk) | What it looks like | Why it raises/lowers risk |
|---|---|---|
| **Quiet non-profit hobby realm** | Friends + community, no money, low profile | Lowest realistic posture. No commercial motive, small footprint, easy to comply if asked. |
| **"Cover-costs" donations, no perks** | Optional gifts toward the VPS, **nothing** given back | Money appears, which is the first risk multiplier — but no profit and no perks keeps it modest. Still carries risk. |
| **Donations with cosmetic perks** | Optional gifts → a tabard, a title, a pet color | Now there's an exchange-shaped thing. Cosmetic-only and fairness-preserving, but you're closer to looking like a store. |
| **Public profile / heavy advertising** | Big marketing, server lists, paid promotion, growth focus | Visibility itself is a risk multiplier — loud + popular gets noticed. |
| **Selling power / pay-to-win** | Gold, levels, gear, stats, advantages for money | **Highest risk.** Clearly commercial, profiting off someone else's IP — the exact posture that historically draws the most aggressive action. Also destroys your game's fairness. |

**The one variable that dominates all others is money — specifically, profit and commercialization.**
A quiet free realm and a paid pay-to-win realm are not in the same legal universe even though they
run the same software.

> 💡 **Lower-profile = lower-risk levers you can actually pull:** don't bundle/distribute the client;
> don't use Blizzard logos or imply you're "official"; don't run aggressive paid ads; keep the
> community size sane; never make money the point. Each one nudges you down the ladder.

📸 *Screenshot slot: your realm's landing page showing a clear "fan project, not affiliated with
Blizzard, non-commercial" non-affiliation banner → save as assets/shots/42-legal-1.png*

---

## 3. The typical worst case — a cease & desist (C&D)

For a hobby realm, the realistic worst-likely outcome is a **cease & desist letter**: a request to
**stop** (shut the realm down, take the software/site offline). For non-commercial hobby servers,
**the norm is to comply, and that's usually the end of it** — it is rarely a lawsuit when there's no
money to chase. Commercial/pay-to-win servers expose themselves to more (demands for damages, going
after revenue, processor action).

**What a C&D realistically asks for and how hobby operators respond:**

| C&D typically asks | Common hobby response |
|---|---|
| Stop operating the infringing server | Take it offline by the deadline |
| Stop distributing the software/content | Pull downloads/repos named in the letter |
| Stop using the marks/branding | Remove logos, "official" wording |
| (If commercial) account for profits / pay damages | This is where a **lawyer** becomes essential |

**If a letter ever arrives, don't improvise.** I've put a calm, step-by-step playbook in a
downloadable file so you're not making decisions in a panic:
[42-legal-incident-response.md](files/42-legal-incident-response.md). The short version: read it
fully, don't argue publicly, **stop taking donations immediately**, comply with the named items if
you intend to (most do), and **if money was ever involved or damages are threatened, get a lawyer
before you respond to anything.**

> ⚠️ **Don't try to "lawyer back" a rights-holder over email.** A hobbyist arguing fair-use theories
> with a corporate legal team is a losing, expensive game. Comply or consult a real lawyer — those are
> the two sane paths.

---

## 4. Donations — the danger zone, decoded

Servers cost real money (a VPS, a domain, backups aren't free), so donations are extremely common.
They are also **where hobby projects get into the most trouble**, because money is the risk
multiplier from §2. Here's the full set of rules-of-thumb, each with the *why*.

| Donation rule | What it means in practice | Why it matters |
|---|---|---|
| **Non-commercial framing** | "Help cover hosting," never "store/shop/buy" | Profit motive is the thing that historically draws action; framing + reality should both be non-commercial. |
| **No pay-to-win, ever** | No gold, levels, gear, stats, currency, or advantage for money | The single highest-risk posture *and* it wrecks game fairness. This is the bright line you never cross. |
| **Cosmetic-or-nothing perks** | At most a tabard/title/pet — and ideally obtainable in-game too | Keeps the game fair; the safer line is *fewer or no* perks at all. |
| **Transparency** | Post running costs + totals publicly | Trust > revenue. Players forgive a free hobby; they resent a hidden cash grab. |
| **Optional & no pressure** | Non-donors get the identical game and support | Avoids any "you bought an advantage" reality or perception. |
| **No financial dependence** | Don't rely on donation income to live | Processors freeze; realms close. Build nothing fragile on it. |
| **Refundable gifts** | Treat donations as gifts that grant nothing | Reinforces "not a purchase," which is both safer and more honest. |

### The payment-processor reality
This trips people up the most: **PayPal, Stripe, and card networks can freeze or close accounts**
tied to activity that infringes a third party's IP. Many simply won't knowingly touch fan-server
money. So even setting aside Blizzard entirely, **your donation pipeline can vanish overnight** with
your funds locked. Never build the realm's survival around it.

I've written two ready-to-publish templates so you start from a safe, honest baseline:
- A **donation/support page** that states the rules above plainly:
  [42-legal-donation-disclaimer.md](files/42-legal-donation-disclaimer.md)
- A **terms of service** with the non-affiliation + "no money owed to you" language:
  [42-legal-terms-of-service.md](files/42-legal-terms-of-service.md)

### A code guardrail so "cosmetic-only" actually holds
Good intentions slip. To make the no-pay-to-win line *technically* enforced, here's an
[Eluna](#05-lua) guardrail that only lets a donation-fulfilment script grant items from a
**cosmetic allow-list**, refuses (and logs) anything else, and audits every grant —
[42-legal-no-paytowin-check.lua](files/42-legal-no-paytowin-check.lua). Wire your perk delivery
through `SafeGrantPerk(player, itemEntry)` instead of a raw `player:AddItem`, and even a careless GM
can't hand out power. (See [Items](#03-item) for how item entries map to gear, and
[Vendors & Loot](#07-vendors-loot) for the reward plumbing this replaces.)

> 💡 **The healthiest model, stated once:** you eat the hosting cost as a hobby; donations (if any)
> are optional, transparent, cost-sharing gifts with **nothing pay-to-win**. The moment money becomes
> a *motive* rather than a *cost to cover*, both the legal math and the community math get worse.

### A donation do / don't reference table
Print this and treat it as the acceptance criteria before you turn donations on. The full
ticky-box version (plus a refund/chargeback stance and a dispute runbook) is in
[42-legal-donation-policy-checklist.md](files/42-legal-donation-policy-checklist.md).

| DO | DON'T | Why / example |
|---|---|---|
| Frame as "help cover hosting" | Say "store / shop / buy / purchase" | Profit *framing* is part of what draws attention; the words you choose matter as much as the reality. |
| Publish real monthly cost **and** running total | Hide totals or commingle with personal money | "$22/mo cost, $18 received" builds trust; an unaccounted pot looks like a cash grab. |
| Cosmetic-or-nothing perks (tabard/title/pet) | Sell gold, levels, XP, gear, stats, rep, currency | Cosmetics keep the game fair; power-for-money is the single highest-risk *and* most fairness-destroying posture. |
| Route perks through the cosmetic allow-list | Hand out perks via raw `.additem` / `player:AddItem` | A guardrail (below) means even a careless GM can't grant power; willpower fails, code doesn't. |
| Keep a personal float so the realm survives a freeze | Depend on donations to pay your own bills | Processors freeze fan-server accounts; build nothing fragile on that income. |
| State a refund stance ("gifts, refundable on request") | Fight chargebacks by stripping earned progress | A chargeback is the processor's call; never retaliate on a player's non-donated progress. |
| Read the processor's AUP before you start | Assume PayPal/Stripe will quietly tolerate it | Many won't knowingly touch IP-infringing fan money; the AUP tells you the rules before your funds are locked. |

---

## 5. Player safety & data — your real responsibilities

Even a hobby has duties to the people who hand you a username and password. This is where "legal"
and "doing right by your players" merge — and it's the part you have the *most* direct control over.

### 5.1 Protect account data (passwords)
WoW 3.3.5a authentication uses **SRP6** (Secure Remote Password). Modern AzerothCore/TrinityCore
store a **verifier + salt** in the `account` table — **never a plaintext password.** Even staff can't
read a player's password. Your jobs:

| Data field (auth `account`) | What it is | Your duty |
|---|---|---|
| `salt` | Per-account random salt (binary) | Keep it; it's part of SRP6. Never expose. |
| `verifier` | SRP6 password verifier (binary) — **not** a recoverable password | Never log, never display, never give the website read access to it. |
| `sha_pass_hash` *(legacy schemas only)* | Old SHA1 hash format | If you still have this column, **migrate to SRP6** — do not stay on it. |
| `email` / `reg_mail` | Optional contact for recovery/2FA | Collect only if needed; protect it; let players delete it. |
| `last_ip` | Last login IP (anti-cheat/ban) | Transient personal data — prune old values per your retention policy. |
| `lock_country` / IP lock | Ties account to a country/IP | A *player-protective* anti-theft feature — offer it. |

> ⚠️ **Never store, log, or transmit plaintext passwords — anywhere.** Not in a custom registration
> script, not in a debug log, not in a Discord webhook. A leaked plaintext password harms the player
> on *every other site they reused it on*. SRP6 exists precisely so you never hold one.

### 5.2 Collect the minimum
You likely only need a **username + SRP6 verifier**, and *optionally* an email. Don't hoard personal
data: less data = less to leak, less to be responsible for, fewer obligations under privacy law.

The downloadable [42-legal-data-privacy.sql](files/42-legal-data-privacy.sql) gives you ready
queries to: confirm no plaintext passwords exist, **count exactly what personal data you hold**,
prune stale IPs/logs, **export everything you hold on one account** (a data-access request), handle a
**delete-my-account** (erasure) request safely, and create a **read-only website user** so a site bug
can't dump credentials.

### A data-protection checklist (with the "why")
The minimum every realm that holds a username + (optionally) an email should be able to tick.
Each row maps to a concrete capability you can demonstrate today.

| Check | What "done" looks like | Why / example |
|---|---|---|
| **Zero plaintext passwords** | `account` has `salt`/`verifier` only; no `sha_pass_hash`, no custom plaintext column | A leak of plaintext harms players on *every other site they reused it* — SRP6 means you never hold one. |
| **Verifier never leaves the DB** | Website DB user can't read `verifier`; nothing logs it; no Discord webhook prints it | The verifier is sensitive even though it's not the password; treat it like one. |
| **Minimal collection** | Registration takes username + verifier, email optional | Less data = less to leak and fewer privacy-law obligations. |
| **Read-only website user** | Site connects with a least-privilege DB account | A SQL-injection bug then can't dump or alter credentials ([Security](#33-security)). |
| **IP/log retention policy** | `last_ip` and auth logs pruned on a schedule | Old IPs are stale personal data with no upside; prune them so a breach exposes less. |
| **Data-access capability** | You can export everything you hold on one account in minutes | EU/UK GDPR & CA CCPA grant a right of access; the export query in the privacy SQL does it. |
| **Erasure capability** | `.account delete <name>` proven on a throwaway account | The "right to be forgotten" path; use the command so dependent rows are cleaned too. |
| **Breach plan** | Contain → assess → reset → notify steps saved, not improvised | A verifier/email breach is real harm; the incident playbook walks the steps calmly. |
| **Published privacy note** | A short, honest "what we collect, why, how long, how to delete" page | Required-ish under GDPR/CCPA and just decent; start from the template. |

### 5.3 Privacy basics
If you collect emails or take donations, players deserve a short, honest **privacy note**: what you
collect, why, how long, and how to delete it. Depending on where your players live (e.g. **EU/UK
GDPR, California CCPA**), real data-protection rules may apply — including breach notification and the
right to access/erase data. Start from the template:
[42-legal-privacy-policy.md](files/42-legal-privacy-policy.md).

### 5.4 Minors & conduct
Game communities attract **all ages**. That brings real duties:
- Have **clear conduct rules** and enforce them (harassment, hate speech, threats → out).
- Provide a **way to report abuse** that a human actually reads.
- Be aware of child-data rules (**COPPA** in the US ~under 13; EU member-state ages 13–16). Don't
  knowingly collect data from kids below your local threshold; remove accounts if notified.
- Moderate. A toxic realm is both an ethical failure and a community-killer.

The [42-legal-terms-of-service.md](files/42-legal-terms-of-service.md) template includes baseline
conduct + reporting language you can adapt.

### 5.5 Security *is* safety
Everything in [Security](#33-security) — MySQL bound to localhost, a non-root limited DB user,
hardened SSH, [backups](#32-backups), brute-force auto-ban — is **not just uptime, it's protecting
your players' data.** A breach of emails/verifiers is a real harm to real people. If a breach happens,
the incident playbook ([42-legal-incident-response.md](files/42-legal-incident-response.md)) walks
the contain → assess → reset → notify steps.

📸 *Screenshot slot: HeidiSQL/MySQL Workbench showing the `account` table with `salt`/`verifier`
columns and NO plaintext password column → save as assets/shots/42-legal-2.png*

---

## 6. AzerothCore vs TrinityCore — where it differs for this lesson

The legal/ethics picture is **identical** for both — same IP, same risk ladder, same donation rules,
same player duties. The differences are only in *where the knobs live*:

| Concern | AzerothCore | TrinityCore | Note |
|---|---|---|---|
| Auth DB name | `acore_auth` | `auth` | Adjust the SQL in `42-legal-data-privacy.sql` accordingly. |
| Characters DB | `acore_characters` | `characters` | Same. |
| Password storage | SRP6 `salt`/`verifier` | SRP6 `salt`/`verifier` | Both modern; legacy `sha_pass_hash` is deprecated on both. |
| Delete account command | `.account delete <name>` | `.account delete <name>` | Use the command, not raw SQL, so dependents are cleaned. |
| Eluna availability | Bundled/common | Module/branch | The guardrail Lua assumes [Eluna](#05-lua) is installed. |
| Brute-force / anti-cheat | `authserver.conf` / mod-anticheat | `authserver.conf` / built-in | See [Security](#33-security) — protects player data. |

> 💡 **License hygiene that's actually yours to control:** both cores are open-source (AGPL-family).
> If you modify the core itself and *distribute your modified core*, those licenses have obligations
> (publishing source). That's a copyright duty pointing *the other way* — toward the open-source
> community, not Blizzard — and it's the one license you can fully, cleanly comply with. Keep your
> custom C++ changes in shareable form and credit the projects.

---

## 7. Worked example — a donation-dispute incident, start to finish

Theory is easy; the messy middle is where realms get hurt. Here's a realistic, end-to-end
incident on a quiet AzerothCore realm "Hobbithollow" — a donor demanding power, then a
chargeback — walked all the way to resolution with the exact tools, commands, and log lines.

**The setup.** Donations are *on*, framed as cost-sharing, with one cosmetic perk (a tabard).
Perk delivery is wired through the No-P2W guardrail's `SafeGrantPerk(player, itemEntry)`
([42-legal-no-paytowin-check.lua](files/42-legal-no-paytowin-check.lua)). Monthly cost ($22)
and total are posted publicly.

**Day 0 — the request.** A donor ("Garruk") gives $40 and opens a ticket: *"I donated, give
me a Shadowmourne and 50k gold or refund me."* This is the pay-to-win pressure that the bright
line in §4 exists for.

**Step 1 — the line holds in code, automatically.** A new GM, trying to be helpful, attempts:

```
.send items Garruk "Thanks!" 49623   # Shadowmourne entry
```

That bypasses the guardrail, so realm policy says perks must go through the script. When the
GM instead uses the proper fulfilment path, the guardrail refuses and logs:

```
[no-p2w] DENIED grant: item 49623 to Garruk (acct 1042) by GM "Newbie" — not on cosmetic allow-list
```

The cosmetic tabard (allow-listed) would have logged `GRANTED`. **The code enforced the policy
the new GM didn't yet know.** (See the audit-log design in the guardrail file.)

**Step 2 — the human response.** You reply in the ticket, calmly, with the pre-written stance
from your donation page: *"Thank you for supporting hosting! Donations are voluntary gifts to
cover server costs — they're never purchases of in-game power, for everyone's fairness. The
tabard perk has been applied. If you'd rather have a refund, just say so and I'll process it,
no problem."* No argument, no power granted, refund offered.

**Step 3 — the chargeback.** Garruk doesn't reply and files a PayPal chargeback for the $40.
You **do not** retaliate. You:
1. Move it out of public channels (it was already a ticket — good).
2. Pull the fulfilment log for his account:
   ```
   [donation] acct 1042 Garruk: tabard(entry 31405) GRANTED 2026-06-04 by SafeGrantPerk
   [donation] acct 1042 Garruk: item 49623 DENIED (not cosmetic)
   ```
3. Apply your stated stance (**refund + revoke perk**): accept the chargeback rather than
   contest, and revoke the tabard so accounting stays clean.
   ```
   .send items <yourself> "revoke" -- or remove via the perk script's revoke path
   ```
4. Note the account so it can't donate again, and move on.

**The outcome.** You lost a $40 chargeback fee and a cosmetic tabard — **not game balance, not
fairness, not a single point of player power.** Because you never sold power, the harm ceiling
was tiny by design. The new GM learned the policy. Your transparency total updates honestly
("$40 received, $40 refunded"). Nothing about your legal posture changed because no power was
ever exchanged.

**Why this works:** the guardrail made the bright line *technical*, the pre-written stance made
the human response *calm*, and the cosmetic-only rule made the worst case *cheap*. That is the
whole point of §4 made concrete. For the moderation side of incidents like a harassment report
or an exploit wave, see [Staff & Moderation](#40-staff-moderation); for the donor-acquisition
pressures that create these situations, see [Growth](#41-growth).

> 💡 **The lesson of the walkthrough:** none of the hard moments required a lawyer, because none
> of them involved selling power or fighting a rights-holder. Keep the realm in that posture and
> almost every incident resolves at the cost of a tabard.

---

## 8. A launch-week legal & safety readiness timeline

The cheapest time to wire up the legal/safety pieces is **before** the first registration — not
after you've already exposed players. Here's the countdown in brief; the full ticky-box version
(with cross-links) is in [42-legal-launch-week-legal-readiness.md](files/42-legal-launch-week-legal-readiness.md).

| When | Do this | Why now, not later |
|---|---|---|
| **T-7d** | Pick your risk-ladder rung; draft the non-affiliation banner; adapt privacy/ToS/donation templates | Posture decisions are cheap on paper, expensive after launch. |
| **T-5d** | Run the data inventory; verify SRP6 (no plaintext); create the read-only website DB user | You can't protect data you haven't measured or a column you didn't know existed. |
| **T-3d** | Publish conduct rules + an abuse-report path; define GM ranks; test `.account delete` | Moderation scaffolding must exist before strangers arrive ([Staff & Moderation](#40-staff-moderation)). |
| **T-1d** | Confirm MySQL on localhost + hardened SSH; confirm backups restore; dry-run a data-access export | Hardening *is* player-data protection ([Security](#33-security), [Backups](#32-backups)). |
| **Launch** | Publish the banner first; watch logs for brute-force; announce *measured*, not a paid-ad blitz | Profile is a risk multiplier — go quiet-loud, not loud-loud ([Growth](#41-growth)). |
| **+7d** | Re-run data inventory and prune; review moderation incidents; post first transparency total | Realms quietly start hoarding data and raising profile; catch it in week one. |

> ⚠️ **The trap is doing this after launch.** Once players have registered, every gap (a plaintext
> column, no erasure path, no report channel) is now a gap that affects *real* accounts you already
> took responsibility for. Front-load it.

---

## 9. Troubleshooting — when it goes wrong, and how to recover

Operations break in predictable ways. Symptom → likely cause → fix. None of these require panic;
all of them are cheaper if you prepared per §8.

| Symptom | Likely cause | Fix / recovery |
|---|---|---|
| **A cease & desist letter arrives** | You got noticed — usually profile + (especially) money | Don't improvise or "lawyer back" over email. Open the [incident playbook](files/42-legal-incident-response.md): read fully, **stop donations immediately**, comply with named items if you intend to (hobby norm), and **get a lawyer if money/damages are involved**. |
| **PayPal/Stripe freezes the donation account** | Processor flagged IP-infringing fan-server activity; funds locked | This is *expected*, not a crisis — if you kept a personal float (§4), the realm survives. Don't reopen under a new account doing the same thing; reconsider whether donations are worth it at all. |
| **Donor demands power or threatens chargeback** | Donations created an exchange expectation | Hold the line (§7 walkthrough): never grant power, offer a refund, route perks through the [guardrail](files/42-legal-no-paytowin-check.lua), never retaliate on earned progress. |
| **A player demands "delete all my data"** | A valid erasure / right-to-be-forgotten request | Use `.account delete <name>` (cleans dependents), confirm characters are gone, and remove any out-of-DB copies (logs, Discord PII). The [privacy SQL](files/42-legal-data-privacy.sql) helps you verify. |
| **You discover a plaintext-password column** | Legacy schema or a careless custom registration script | This is your #1 fix: migrate to SRP6 (`salt`/`verifier`), drop the plaintext column, and **force a password reset** if it was ever populated; treat past exposure as a breach. |
| **A breach: emails/verifiers may be exposed** | Compromised host, leaked backup, or web bug ([Security](#33-security)) | Run the breach path in the [incident playbook](files/42-legal-incident-response.md): contain → assess scope → reset credentials → **notify affected players honestly** (and regulators if GDPR/CCPA applies). |
| **An exploit/dupe wave skews the economy** | A bug or RMT abuse exploited at scale | Triage with [Staff & Moderation](#40-staff-moderation) tools (`.ban`, `.mute`), patch the bug, and restore from a clean [backup](#32-backups) if the economy is unrecoverable — which is *why* you test backups. |
| **Donations quietly become the realm's reason to exist** | Money crept from "cost to cover" to "motive" | Step back down the risk ladder (§2): cap or pause donations, re-publish costs vs. total, and re-anchor on "hobby, not business." |
| **"Right to be forgotten" but you still have logs/backups with their data** | Erasure done in DB only; backups/exports retain PII | Document a retention window for backups, prune logs per policy, and don't *re-import* a deleted account from an old backup. Note this in your privacy policy. |

---

## 10. Common mistakes & gotchas

- **Treating "no profit" as "no risk."** Even cover-costs donations introduce money, the #1 risk
  multiplier (§2). Non-profit lowers risk; it doesn't zero it.
- **Selling "just a little" power.** A "small" XP boost or starter gold for money is still
  pay-to-win — it crosses the bright line *and* breaks fairness. There is no safe small version.
- **Distributing the client to "help new players."** Handing out `WoW.exe`/MPQs is direct
  copyright distribution — far riskier than running the open-source core. Tell players to bring
  their own legitimate 3.3.5a client.
- **Building finances around it.** Quitting nothing, but counting on donation income, or letting
  the realm fund your bills — processors freeze and realms close; that fragility hurts you.
- **Hoarding data "just in case."** Every extra email/IP/log is more to leak and more to be
  responsible for. Collect the minimum; prune the rest.
- **Holding a plaintext password anywhere** — a custom register script, a debug log, a Discord
  webhook. SRP6 exists so you never do; one leak harms players on every site they reused it.
- **No abuse-report path.** "DM a mod sometimes" isn't moderation. A toxic, unmoderated realm is
  both an ethical failure and a community-killer ([Staff & Moderation](#40-staff-moderation)).
- **Implying you're "official"** or using Blizzard logos — that adds trademark trouble on top of
  copyright for zero benefit. Always run a clear non-affiliation notice.
- **Improvising at the worst moment.** Reading a C&D for the first time, *then* deciding what to
  do, leads to panic mistakes. Have the playbook and a drafted shutdown message saved in advance.
- **Forgetting the cores' own license.** If you modify and *redistribute* the core, the AGPL-family
  license obliges you to publish source — a duty you can and should cleanly meet.
- **Confusing "delete in DB" with "erased."** Backups, logs, and Discord still hold the data;
  erasure means handling those too (§9).

---

## 11. FAQ

**"Is running a private 3.3.5a server legal?"**
Honestly: emulating a live game like WoW is generally considered copyright infringement, and the
client/content/marks are Blizzard's. The cores themselves are open-source. It's a grey-to-red area,
**not** "totally fine" and **not** "you'll be sued tomorrow." Commercialization is what historically
draws the most aggressive action. This is information, not legal advice — for *your* situation, ask a
lawyer.

**"Can I accept donations to cover my VPS?"**
Many hobby realms do, but understand the trade-offs: money is the #1 risk multiplier (§2), and your
processor can freeze fan-server funds overnight. If you do it, keep it non-commercial, transparent,
cosmetic-or-nothing, optional, and never something you financially depend on. Tick the whole
[donation policy checklist](files/42-legal-donation-policy-checklist.md) first.

**"Are cosmetic-only perks safe?"**
Safer than selling power, not magically "safe." They keep the *game* fair (the ethics win) and avoid
the pay-to-win posture (the risk win). The genuinely lowest-risk option is *fewer or no* perks at all.
If you offer them, enforce cosmetic-only in code with the [guardrail](files/42-legal-no-paytowin-check.lua),
not willpower.

**"What actually happens if Blizzard notices me?"**
For a quiet non-commercial hobby realm, the realistic worst-likely outcome is a **cease & desist**
asking you to stop — and the hobby norm is to comply, which usually ends it (there's no money to
chase). Commercial/pay-to-win realms expose themselves to far more (damages, going after revenue).
Keep the [incident playbook](files/42-legal-incident-response.md) handy and never argue fair-use over
email.

**"A player asked me to delete all their data — do I have to?"**
If they're in a place with GDPR (EU/UK) or CCPA (California), there's a real right to erasure; even
where there isn't, it's the decent thing. Use `.account delete <name>` so dependent character rows are
cleaned, then handle copies outside the DB (logs, backups per your retention window, Discord PII). The
[privacy SQL](files/42-legal-data-privacy.sql) helps you verify nothing's left.

**"Can someone steal my players' passwords from my database?"**
Not the passwords themselves — modern AzerothCore/TrinityCore store an SRP6 `salt`/`verifier`, not a
recoverable password, so even *you* can't read them. But the verifier and emails are still sensitive,
so bind MySQL to localhost, use a least-privilege web user, and harden the host ([Security](#33-security)).
If you ever find a plaintext column, that's your #1 emergency fix.

**"Do I need a lawyer to run a hobby realm?"**
Not to *run* one quietly. But the moment something real happens — a C&D, a threatened lawsuit,
anything involving money or damages, a partnership, or a serious data breach — yes, talk to a
qualified lawyer in your own jurisdiction. This lesson is information to help you stay out of those
situations, not a substitute for one.

**"Is it safer on AzerothCore or TrinityCore?"**
The legal and ethics picture is **identical** — same IP, same risk ladder, same donation rules, same
player duties. Only the *knobs* differ (DB names, where Eluna lives, command spellings) — see §6.
Pick the core for technical reasons, not legal ones.

---

## 12. Tools

These are the real tools that help you operate honestly and protect players. (None of them make a
grey-area realm "legal" — they reduce harm and risk and keep you organized.)

| Tool | What it does | Where to get it |
|---|---|---|
| **A real lawyer** | The only source of actual legal advice for your situation | Local bar association / referral service |
| **HeidiSQL / MySQL Workbench** | Inspect `account` to verify SRP6, count personal data, run the privacy SQL | heidisql.com / dev.mysql.com |
| **`.account delete` (core command)** | Correctly erase an account + dependents for erasure requests | Built into AzerothCore/TrinityCore |
| **This lesson's `42-legal-data-privacy.sql`** | Audit/export/prune/erase player data, make a read-only web user | [download](files/42-legal-data-privacy.sql) |
| **Privacy policy template** | A starting privacy note to adapt | [download](files/42-legal-privacy-policy.md) |
| **Terms of service template** | Non-affiliation + "no money owed" + conduct baseline | [download](files/42-legal-terms-of-service.md) |
| **Donation page template** | States no-P2W, cosmetic-only, transparency, processor reality | [download](files/42-legal-donation-disclaimer.md) |
| **Incident/C&D playbook** | Calm steps for a legal notice or a data breach | [download](files/42-legal-incident-response.md) |
| **No-P2W Eluna guardrail** | Enforces cosmetic-only perks in code + audit log | [download](files/42-legal-no-paytowin-check.lua) |
| **Donation policy do/don't checklist** | Acceptance criteria + refund/chargeback stance + dispute runbook | [download](files/42-legal-donation-policy-checklist.md) |
| **Launch-week readiness timeline** | T-7 → launch+7 countdown for legal/safety setup | [download](files/42-legal-launch-week-legal-readiness.md) |
| **A payment processor's policies** | Read their AUP before accepting donations (they can freeze you) | PayPal/Stripe AUP pages |
| **GDPR/CCPA official summaries** | Understand if/where data law applies to your players | gdpr.eu / oag.ca.gov |
| **Cloudflare** | Hides origin IP / lower profile + free HTTPS for your privacy page | cloudflare.com |

---

## 13. Things to try

Concrete, low-stakes experiments to make the abstract real:

- **Run the data inventory.** Execute the count query in
  [42-legal-data-privacy.sql](files/42-legal-data-privacy.sql) and write down *exactly* what personal
  data your realm holds (emails? IPs? how many?). Most operators are surprised it's more than they
  thought — then prune it.
- **Verify SRP6 with your own eyes.** Open the `account` table in HeidiSQL and confirm you see
  `salt`/`verifier` (binary), **not** a readable password. If you find a plaintext column, that's your
  #1 fix.
- **Do a dry-run data-access request.** Pick a test account and run the export query — could you hand
  a player everything you hold on them in five minutes? If not, you have a process gap.
- **Do a dry-run erasure.** Create a throwaway account, then `.account delete` it and confirm its
  characters are gone. This is your real "right to be forgotten" path.
- **Wire the P2W guardrail.** Install [42-legal-no-paytowin-check.lua](files/42-legal-no-paytowin-check.lua),
  add one cosmetic item to the allow-list, then *try* to grant a powerful item through it — watch it
  refuse and log. Now your good intention is enforced by code, not willpower.
- **Publish a non-affiliation banner.** Add "fan project, not affiliated with Blizzard,
  non-commercial" to your landing page and Discord. It's honest, sets expectations, and lowers profile.
- **Draft your shutdown message now.** Write the one-paragraph "we're closing" note in advance and
  keep it with your [backups](#32-backups). If a C&D ever comes, you're acting calmly, not scrambling.
- **Stress-test transparency.** Post your monthly hosting cost publicly. If you'd be uncomfortable
  showing where donation money goes, that discomfort is telling you something.
- **Run the launch-week countdown.** Walk the [readiness timeline](files/42-legal-launch-week-legal-readiness.md)
  even on an already-live realm — treat any unticked box as a gap to close this week.
- **Rehearse the donation-dispute walkthrough.** Re-read §7, then simulate it: try to grant a
  powerful item through the guardrail and watch it deny + log. You now know exactly how a chargeback
  or power-demand resolves before one ever happens.

---

## 14. A sane operating posture (the summary)

- **Non-commercial hobby, run quietly, player-first.** That one frame answers most questions.
- **No pay-to-win, ever.** Donations (if any) = transparent cost-sharing, cosmetic-or-nothing,
  optional, no pressure, no financial dependence.
- **Minimal data, secured properly** (SRP6, localhost MySQL, backups), with a short privacy note.
- **Clear rules, real moderation, a reporting path** — protect minors and everyone else.
- **Don't distribute Blizzard's client; don't imply you're "official."** Own your custom content;
  respect the cores' open-source licenses if you redistribute core changes.
- **Know a C&D is possible and that complying is the norm.** Keep the playbook handy.
- **For real legal questions, consult a real lawyer — not a tutorial.**

---

## ✅ Your legal-&-ethics checklist
- [ ] I treat the realm as a **non-commercial hobby**, not a business
- [ ] No Blizzard client/assets distributed by me; no "official"/logo branding
- [ ] A **non-affiliation notice** is visible on my site/Discord
- [ ] **No pay-to-win** anything; perks (if any) are cosmetic-or-nothing
- [ ] Donations are optional, transparent (costs posted), and grant no power
- [ ] I understand my **payment processor can freeze fan-server funds**
- [ ] Passwords are **SRP6** (`salt`/`verifier`); **zero** plaintext anywhere
- [ ] I collect the **minimum** data and have pruned stale IPs/logs
- [ ] I have a **privacy note** and a **terms/conduct** page published
- [ ] I can fulfill a **data-access** and an **erasure** request
- [ ] DB/host hardened ([Security](#33-security)) and **backups tested** ([Backups](#32-backups))
- [ ] Clear conduct rules, moderation, and an **abuse-reporting** path; minor-data rules respected
- [ ] A **C&D / breach playbook** and a drafted shutdown message are saved
- [ ] For anything serious, I will **consult a real lawyer**

---

## ✅ You learned
- The **honest IP landscape**: emulation is a copyright grey-to-red area, the cores are open-source
  but Blizzard's client/content/marks are not, and **commercialization is the dominant risk multiplier**.
- The **risk ladder** from quiet hobby to pay-to-win, and that the **typical worst case is a cease &
  desist** that hobby realms usually comply with.
- Why **donations must stay non-commercial / no pay-to-win / cosmetic-or-nothing**, the
  **payment-processor freeze risk**, and how to enforce cosmetic-only perks in code.
- Your **real player duties**: SRP6 (never plaintext), minimal collection, a privacy note,
  data-access/erasure handling, moderation, minor safety, and that **security is safety**.
- The **tools, experiments, and a complete checklist** — plus that this is information, **not legal
  advice; consult a lawyer.**

---

# 🍻 That's the whole journey — build it, ship it, *and* run it
You can now create any content, script any behavior, build whole worlds, **and** launch, host,
moderate, grow, and **responsibly + honestly** run a community around it. The ModKit is complete.
Go make something people love — keep it small, keep it fair, and take care of the people who show up. 🏰
