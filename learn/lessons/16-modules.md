<!-- pass2-complete -->
# The Module Ecosystem

Before you hand-build a feature, check whether someone already shipped it. **AzerothCore's module system** lets
you bolt on huge, polished features — transmog, AI party bots, auction-house bots, solo scaling, account-wide
mounts — by dropping a folder into `modules/` and rebuilding. This is the single biggest force-multiplier on the
platform, and this lesson is the *complete* guide: exactly how the system works, the precise commands for both
**Docker** and **source** builds, an **exhaustive catalogue** of the popular modules (what each adds and *why*
you'd want it), how to **write your own**, and the sanity rules that keep a module realm buildable.

⬇ Downloads: [16-modules-install.sh](files/16-modules-install.sh) (the install commands for Docker + source) ·
[16-modules-skeleton.cpp](files/16-modules-skeleton.cpp) (the minimum C++ for your own module) ·
[16-modules-transmog-walkthrough.sh](files/16-modules-transmog-walkthrough.sh) (the full worked example, start to finish) ·
[16-modules-remove.sh](files/16-modules-remove.sh) (how to cleanly remove a module)

![The AzerothCore module lifecycle: git clone into modules, re-run cmake and rebuild, import SQL, copy conf.dist to conf — then the feature is live](assets/16-modules.svg)

> **A module is a self-contained folder under `modules/` carrying its own C++, SQL, and config.** Adding one is
> always the same four steps — **clone → rebuild → SQL → conf** — and because the C++ is *compiled into* the
> worldserver, adding or removing a module **always** means a rebuild. Read [Engine Setup](#01-engine) for where
> the repo lives and [Server Config & Rates](#30-server-config) for how `.conf` files work.

> ⚠️ **This is an AzerothCore superpower — TrinityCore has no equivalent.** TrinityCore features are compiled
> into the core or added as hand-written [C++ scripts](#20-cpp); there is no drop-in `modules/` folder. The
> module list below is AzerothCore-specific. (The *concept* of a ScriptMgr hook is similar on both — see Lesson 20.)

---

## How the module system works

When you run CMake, AzerothCore **auto-discovers every folder matching `modules/mod-*/`**, compiles the C++ under
its `src/`, registers its scripts, copies its `conf/*.conf.dist` into your config directory, and queues its
`data/sql/` files for the database updater. You never edit the core itself — you just add folders and rebuild.

The four steps, **every single time**, for **every** module:

| Step | What you do | What it does | Notes |
|---|---|---|---|
| **1. Clone** | `git clone <repo>` into `modules/` | drops the module's source into the build tree | folder name must start with `mod-` |
| **2. Rebuild** | re-run CMake + compile (Docker: `--build`) | compiles the module **into** the worldserver binary | non-optional — modules are not hot-loaded |
| **3. SQL** | import the module's SQL | adds tables / NPCs / spells the feature needs | **most auto-import** on next boot via the DB updater |
| **4. Config** | copy `*.conf.dist` → `*.conf`, edit | exposes the feature's toggles | restart worldserver to apply |

> 💡 **Why "rebuild" and not "reload"?** Module logic is **C++ compiled into the worldserver**, so the binary
> itself changes. Only [Eluna](#05-lua) Lua scripts hot-reload (`.reload eluna`). A new module = a new binary =
> a rebuild. There is no way around this; budget the compile time.

### Where things live

| Thing | Source build | Docker build |
|---|---|---|
| Module folders | `azerothcore-wotlk/modules/mod-*/` | same |
| Build output | `$HOME/azeroth-server/` (your `CMAKE_INSTALL_PREFIX`) | inside the container image |
| Module configs (`.conf`) | `$HOME/azeroth-server/etc/modules/` | `azerothcore-wotlk/env/dist/etc/modules/` |
| A module's bundled SQL | `modules/mod-*/data/sql/` | same |
| Applied-SQL record | `acore_world` / `acore_characters` `updates` table | same |

---

## Installing a module — the exact commands

Pick the path that matches your install. Both are in the downloadable
[16-modules-install.sh](files/16-modules-install.sh); the example uses **mod-transmog** but the steps are
identical for any module.

### Docker (recommended for beginners)

```bash
cd azerothcore-wotlk/modules
git clone https://github.com/azerothcore/mod-transmog.git
cd ..
docker compose up -d --build      # --build is what forces the recompile
```

The `--build` flag is the whole trick: it re-runs CMake (discovering the new folder) **and** rebuilds the image.
Omit it and Docker reuses the old image — your module simply won't be there. SQL auto-imports on boot.

### Source build

```bash
cd azerothcore-wotlk/modules
git clone https://github.com/azerothcore/mod-transmog.git
cd ../build
cmake ../ -DCMAKE_INSTALL_PREFIX=$HOME/azeroth-server/ -DSCRIPTS=static -DMODULES=static
make -j $(nproc)        # recompiles the worldserver using all CPU cores
make install
```

Then copy the config and restart:

```bash
cp $HOME/azeroth-server/etc/modules/transmog.conf.dist \
   $HOME/azeroth-server/etc/modules/transmog.conf
# edit transmog.conf, then start the worldserver
```

> 💡 **You must re-run CMake, not just `make`.** CMake is what scans for new `modules/mod-*/` folders. If you
> only run `make`, the build won't know the module exists. (Docker's `--build` re-runs CMake for you.)

> ⚠️ **SQL is usually automatic, but verify.** Most modules ship SQL under `data/sql/` and the DB updater applies
> it on the next worldserver start. A few README files say "apply this SQL manually" — when in doubt, check the
> module's README and confirm with `SELECT * FROM updates WHERE name LIKE '%transmog%';` in `acore_world`.

> 📸 *Screenshot slot: worldserver console showing "Loading Transmogrification..." on boot -> save as assets/shots/16-modules-console-load.png*

### The CMake flags that matter for modules

The source `cmake` line carries flags that directly control whether modules build and how. Know what each does:

| Flag | Value | Why / example |
|---|---|---|
| `-DMODULES` | `static` (default) | Builds module C++ **into** the worldserver binary — what you want. `dynamic` builds `.so`/`.dll` plug-ins and is **not the supported AzerothCore path**; stick with `static`. |
| `-DSCRIPTS` | `static` | Same idea for the core's own script library; keep `static` so modules link against it cleanly. |
| `-DCMAKE_INSTALL_PREFIX` | e.g. `$HOME/azeroth-server/` | Where `make install` drops the server **and** where module `.conf.dist` files land (`etc/modules/`). If yours differs, your conf path differs. |
| `-DCMAKE_BUILD_TYPE` | `Release` (default) / `Debug` | `Debug` makes the compile far slower and the binary larger; only use it when you need a backtrace from a crashing module. |
| `-DTOOLS_BUILD` | `none` (default) | Build map-extractor tools; unrelated to modules — leave off unless re-extracting maps. |
| `-DWITH_WARNINGS` | `0` | A noisy upstream module can spew warnings; turn off only to reduce log clutter, never to hide a real error. |

> 💡 **Module SQL paths the updater watches.** A module's SQL must live under `data/sql/db-world/`,
> `data/sql/db-characters/`, or `data/sql/db-auth/` (the `base/` and `updates/` subfolders) for the DB updater to
> auto-apply it. SQL dropped anywhere else is **ignored** — that's the #1 reason a "the module shipped SQL but it
> never ran" bug happens. See [Database Internals](#01-engine) for how the `updates` table tracks applied files.

### The official catalogue

Browse the maintained, searchable list of modules here:
**https://www.azerothcore.org/catalogue.html** — each entry links its GitHub repo, README, and any required SQL.

---

## The exhaustive module catalogue

These are the popular, widely-run modules. Repo names are `azerothcore/<name>` on GitHub unless noted. Each row
says **what it adds** and **why you'd want it / a concrete example**.

### Headline / can't-live-without

| Module | What it adds | Why / example |
|---|---|---|
| **mod-eluna** | The Lua scripting engine baked into the core as a module | Everything in [Lesson 05](#05-lua) onward runs on this — install it first; it's the foundation for your custom AI, quests, teleporters, and rewards |
| **mod-transmog** | Transmogrification: change an item's *appearance* without changing its stats; adds a transmog NPC/vendor (Ironforge/Stormwind by default) | Let players wear your [custom-art items](#03-item) as appearances; the #1 most-requested QoL feature on any private realm |
| **npcbots** | Hireable AI party/raid members spawned as NPCs you recruit and command | Solo players can run 5-mans and raids; great for testing your own [dungeons & bosses](#12-dungeons-bosses) alone. (Heavier, deeply customizable) |
| **mod-playerbots** | AI bots that behave like real *players* — they quest, group, use the AH, fill battlegrounds | Makes a tiny server feel alive and populated; an alternative to npcbots with a different design philosophy (pick one, not both) |

### Difficulty & solo-friendliness

| Module | What it adds | Why / example |
|---|---|---|
| **mod-solocraft** | Auto-scales a dungeon/raid's difficulty (your stats) to your *current group size* | Solo or duo players can clear group content without bots; numbers tune so a 1-player "25-man" is doable |
| **mod-autobalance** | Dynamically rescales *creatures* (health/damage) to the number of players in the instance | Smooth difficulty for any group size; pairs with or substitutes for solocraft depending on the feel you want |
| **mod-individual-progression** | A "Classic-like" progression curve gated by content phase, per character | Recreate the vanilla→TBC→WotLK journey on a single 3.3.5 realm; XP, gear, and content unlock in era order |

### Economy & loot

| Module | What it adds | Why / example |
|---|---|---|
| **mod-ahbot** (auction-house bot) | A bot that lists and buys items so the auction house is populated | A live economy on a low-pop realm; players can actually buy/sell instead of staring at an empty AH |
| **mod-aoe-loot** | Loot all nearby corpses with one click/keybind | Removes the tedium of looting after AoE grinding — a near-universal QoL pick |
| **mod-reagent-bank** | A dedicated bank tab/NPC for crafting reagents | Frees bag/bank space for crafters; quality-of-life for any economy-focused server |
| **mod-premium** | A "premium/VIP" account tier with configurable perks | Reward donors or supporters with toggled benefits (define perks in its conf); ties into your [website](#30-server-config) economy |

### Convenience & character power

| Module | What it adds | Why / example |
|---|---|---|
| **mod-learn-spells** | Auto-teaches class spells/abilities on level-up (and often mounts/riding) | New/returning players skip the trainer grind; great for fast-leveling or fresh-start realms |
| **mod-account-mounts** / **all-mount** | Account-wide mount collection and/or an "all mounts" vendor | Alts share the account's mounts; or hand every player every mount via a vendor — your call per realm |
| **mod-arac** (All Races All Classes) | Unlocks every race/class combination (e.g. Tauren Mage, Gnome Hunter) | Off-the-wall character builds players love; **note:** needs an accompanying client **patch (MPQ)** so the client accepts the combos — server-only isn't enough |
| **mod-instance-reset** | Lets players reset instances on demand / removes some lockout friction | Faster farming and testing; configure cooldowns so it isn't abused |

### PvP & events

| Module | What it adds | Why / example |
|---|---|---|
| **mod-1v1-arena** | A 1v1 arena bracket with its own queue and ratings | Duel-style ranked PvP; popular on PvP realms that want solo competitive play |
| **mod-low-level-rbg** | Rated/low-level battlegrounds below the normal bracket | PvP content for leveling players; keeps low-levels engaged in BGs |
| **mod-cta-switch** ("Call to Arms" switch) | Forces/rotates the Call-to-Arms (bonus-honor) battleground on a schedule | Steer players into specific BGs to keep queues popping on a small realm |
| **mod-breaking-news** | A "breaking news" banner on the character-select / login screen | Announce maintenance, events, or patch notes to every player the moment they log in |

> 💡 **Don't install everything.** A focused set — say **mod-eluna + mod-transmog + npcbots (or playerbots) +
> mod-solocraft + mod-ahbot + mod-aoe-loot** — instantly makes a tiny server feel populated and full-featured.
> That's exactly why "repacks" bundle these. More modules = longer builds and more moving parts to debug.

> ⚠️ **Pick *one* bot module and *one* scaling approach.** Running both npcbots **and** mod-playerbots, or
> stacking conflicting scaling modules, leads to weird interactions or build conflicts. Choose the design you
> want and commit to it.

### Also widely run (admin / quality-of-life)

| Module | What it adds | Why / example |
|---|---|---|
| **mod-npc-buffer** | A buffer NPC that hands out class/raid buffs and resistances on demand | Saves players hunting for buffs before a run; near-universal on testing and casual realms |
| **mod-boss-announcer** | Server-wide announcement when a world/raid boss is killed | Builds community hype on a small realm; pairs with your [custom bosses](#12-dungeons-bosses) |
| **mod-anticheat** | Detects speed/teleport/fly hacks and flags or kicks offenders | Essential the moment your realm is public-facing; logs suspicious movement for review |
| **mod-gm-related-stuff** / **mod-pvpstats** | Extra GM convenience commands / persistent PvP kill stats | Admin quality-of-life and a PvP leaderboard you can surface on your [website](#30-server-config) |
| **mod-server-auto-shutdown** | Scheduled automatic restarts | Keep memory fresh and apply nightly maintenance without manual babysitting |
| **mod-pocket-portal** / **mod-fireworks-on-level** | Cosmetic player conveniences (portable portals, level-up fireworks) | Low-stakes flavor players enjoy; safe first modules to practice the install loop on |

> 📸 *Screenshot slot: the official catalogue page at azerothcore.org/catalogue.html -> save as assets/shots/16-modules-catalogue.png*

---

## Worked example — mod-transmog, clone to in-game, start to finish

This is the whole loop for **one** module, end to end, with the exact commands, the config keys you'll actually
touch, the SQL checks, and the in-game result. The full copy-paste version is
[16-modules-transmog-walkthrough.sh](files/16-modules-transmog-walkthrough.sh). Pick the Docker **or** the source
block — they reach the same place.

**1. Clone** (and optionally pin a commit, since transmog has no version tags):

```bash
cd ~/azerothcore-wotlk/modules
git clone https://github.com/azerothcore/mod-transmog.git
# pin it so an upstream change can't surprise you:
# (cd mod-transmog && git checkout <known-good-commit-sha>)
```

**2. Rebuild.** Docker:

```bash
cd ~/azerothcore-wotlk
docker compose up -d --build        # --build re-runs CMake AND rebuilds the image
```

…or source (note the re-run of `cmake`, not just `make`):

```bash
cd ~/azerothcore-wotlk/build
cmake ../ -DCMAKE_INSTALL_PREFIX=$HOME/azeroth-server/ -DSCRIPTS=static -DMODULES=static
make -j $(nproc) && make install
```

**3. Config.** Source users copy the dist file; Docker users edit the one already in `env/dist/etc/modules/`:

```bash
cp ~/azeroth-server/etc/modules/transmog.conf.dist \
   ~/azeroth-server/etc/modules/transmog.conf
```

Then set the keys you care about (defaults are sensible; these are the ones people change first):

```ini
Transmogrification.Enable               = 1      # master switch
Transmogrification.RequireToken         = 0      # 1 = charge an item per mog
Transmogrification.TokenEntry           = 49426  # which item (Emblem of Frost) if RequireToken=1
Transmogrification.AllowMixedArmorTypes = 0      # 1 = mog plate appearance onto cloth, etc.
```

**4. Boot and verify.** On start, the worldserver console prints `Loading Transmogrification...`. Confirm the SQL
landed and the NPC exists, in your SQL client against `acore_world`:

```sql
SELECT * FROM acore_world.updates WHERE name LIKE '%transmog%';        -- rows present = SQL applied
SELECT entry, name FROM acore_world.creature_template WHERE entry = 190010;  -- the transmog NPC
```

**5. In-game result.** Log in, travel to a capital city (the module's SQL spawns the transmog NPC in
Ironforge/Stormwind for Alliance, Orgrimmar/Undercity for Horde — or summon it as a GM with `.npc add 190010`).
Talk to it → **Transmogrify** → put a plain weapon in the slot, pick a fancy appearance you own → **Apply**. The
weapon's **stats are unchanged but its model is now the fancy one.** That's the feature live for every player on
the realm — and it's the same five steps for *any* module on the catalogue.

> 💡 **Want to mog your *own* art?** Make a [custom-art item](#03-item), give a player a copy, then transmog a
> basic weapon's appearance into it — proof that modules and your hand-built content stack on the same item layer.

---

## Troubleshooting — if it didn't work

| Symptom | Likely cause | Fix |
|---|---|---|
| Module folder is there but the feature never loads / console never prints "Loading …" | You ran `make` but **not** `cmake` again, so the build never discovered the folder | Re-run the full `cmake ../ -D…` line, then `make && make install`. Docker users: include `--build`. |
| Docker rebuilt but the module still isn't present | You ran `docker compose up -d` **without** `--build`, so the old image was reused | `docker compose up -d --build`; for a stubborn cache add `--no-cache` to a `docker compose build` first. |
| Build fails: `undefined reference to Add<mod>Scripts` / linker error | The module's `_loader.cpp` symbol name doesn't match the folder, or you copied a skeleton without renaming `Addmod_…Scripts()` | Make the loader symbol exactly `Add<foldername-with-underscores>Scripts`, e.g. folder `mod-myfeature` → `Addmod_myfeatureScripts`. |
| Compile gets "Killed" / `c++: internal compiler error` partway through | Out of RAM — `-j $(nproc)` ran too many parallel compilers on a small box | Lower parallelism: `make -j2` or `make -j1`; add swap; modules roughly need ~1.5 GB RAM per parallel job. |
| Feature loads but a table/column is missing error appears | Module SQL didn't auto-apply (wrong path, or `updates` already has a stale row) | Confirm SQL is under `data/sql/db-world|db-characters/` `base/`; check `SELECT * FROM updates WHERE name LIKE '%mod%';`; re-import manually per the README if absent. |
| Config keys ignored / feature uses defaults no matter what you set | You edited `.conf.dist` instead of `.conf`, or edited the wrong copy (Docker vs source path) | Edit the live `.conf` in your `etc/modules/` (source) or `env/dist/etc/modules/` (Docker); restart worldserver. |
| mod-arac installed, server-side works, but client crashes / can't make the combo | Missing the required **client patch (MPQ)** — server-only isn't enough for new race/class combos | Install the mod-arac client patch into the client's `Data/` folder; see [Distributing a Patch (MPQ)](#18-packaging). |
| Two bot or two scaling modules installed → erratic stats, double-scaling, or build conflict | Conflicting modules stacked (npcbots + playerbots, or solocraft + autobalance done wrong) | Remove one — pick a single bot module and a single scaling approach; rebuild with [16-modules-remove.sh](files/16-modules-remove.sh). |
| Removed the module folder but the feature/NPC is still in-game | Removal needs a rebuild **and** the SQL/tables stay in the DB (AC never rolls SQL back) | Rebuild after deleting the folder; drop leftover tables/NPCs by hand — see [16-modules-remove.sh](files/16-modules-remove.sh). |

---

## Common mistakes & gotchas

- **`make` is not enough — you must re-run `cmake`.** Only CMake scans `modules/` for new `mod-*` folders. This
  is the single most common "my module isn't there" mistake. Docker's `--build` re-runs CMake for you; plain
  `up -d` does not.
- **Editing `.conf.dist` does nothing.** The build copies `*.conf.dist` → `*.conf`; the server reads the `.conf`.
  Edit the `.conf`. (And edit the *right one*: source uses `etc/modules/`, Docker uses `env/dist/etc/modules/`.)
- **Adding *or removing* a module needs a rebuild.** The C++ is compiled in. There is no `.reload module`. Only
  [Eluna](#05-lua) Lua hot-reloads (`.reload eluna`).
- **Removing a module doesn't clean the database.** AzerothCore never rolls SQL back. Tables, spawned NPCs, and
  `updates` rows persist until you drop them yourself.
- **The folder name must start with `mod-`.** CMake's glob is `modules/mod-*/`. A folder named `transmog`
  (without the prefix) is silently skipped.
- **Don't `git clone` a module *inside* another module, or as a nested git repo you forget about.** Clone flat
  into `modules/`. Keep your whole `modules/` tree under one git repo for rollback.
- **mod-arac (and any model/race/class-changing module) needs a client patch too.** Server-side is half the job;
  the client must accept the new combos via an MPQ — see [Distributing a Patch (MPQ)](#18-packaging).
- **Pick one bot module and one scaling module.** npcbots **or** playerbots; solocraft **or** autobalance (or a
  deliberate, tested combination). Stacking blindly causes double-scaling or link conflicts.
- **Don't add five modules then boot once.** Add **one at a time**, rebuild, confirm boot + in-game, then the
  next — otherwise you can't tell which one broke the build.
- **`-DMODULES=dynamic` is a trap.** It's not the supported path on AzerothCore; keep `static`.
- **Big module + tiny box = OOM during compile.** npcbots and playerbots are heavy; drop `-j` and add swap on a
  small VPS or the compiler gets killed mid-build.
- **TrinityCore has no `modules/` folder at all.** Don't copy an AzerothCore module into a TrinityCore tree
  expecting it to build — it won't. See the AC-vs-TC notes below.

---

## FAQ

**Q: Do I have to recompile every time I just want to *toggle* a module off?**
A: No — set its `*.Enable = 0` in the `.conf` and restart the worldserver; most modules guard their hooks behind
an enable flag. But to truly **remove** the code (or add a new module), yes, you rebuild.

**Q: Can I install a module on a running live server without downtime?**
A: No. The new module changes the worldserver binary, so you must rebuild and restart. Build and test on a
dev/test realm first, then swap the binary during a maintenance window.

**Q: Will modules survive when I update AzerothCore itself?**
A: Your `modules/` folders are separate from the core, so they stay — but after a big core update a module may no
longer compile against the new core API. Update each module (`git pull` in its folder) to a commit that matches
your core, then rebuild. This is exactly why you **pin versions**.

**Q: How do I know which database a module's SQL went into?**
A: Look at the path inside the module: `data/sql/db-world/` → `acore_world`, `data/sql/db-characters/` →
`acore_characters`, `data/sql/db-auth/` → `acore_auth`. The DB updater records each applied file in that
database's `updates` table. See [Database Internals](#01-engine).

**Q: A module's README says "apply this SQL manually." Why didn't the auto-importer handle it?**
A: Auto-import only covers SQL under the watched `data/sql/db-*/{base,updates}/` paths. Some modules ship
optional or one-off SQL outside those folders on purpose — import those by hand with HeidiSQL/MySQL into the
database the README names.

**Q: Can I use AzerothCore modules on TrinityCore?**
A: No. AzerothCore's drop-in `modules/` system doesn't exist on TrinityCore. You'd have to port the module's
logic into a hand-written script under `src/server/scripts/` and compile it with the core — the ScriptMgr hook
style is similar, so the *logic* often ports, but the packaging does not. See [C++ Core Scripting](#20-cpp).

**Q: How many modules is "too many"?**
A: There's no hard cap, but every module adds compile time and a potential conflict surface. Repacks commonly run
6–12. The practical limit is your build RAM/time and your patience debugging interactions — add deliberately, not
maximally.

---

## Modules + your custom content = best of both

Modules and your hand-built content stack cleanly — they're the same SQL/Lua/DBC layers you've been learning:

- Use **mod-transmog** so players can wear your [custom-art items](#03-item) as appearances.
- Use **npcbots / mod-playerbots** to test your custom [dungeon & boss](#12-dungeons-bosses) solo before launch.
- Use **mod-solocraft** so your custom group content is reachable by solo players.
- Layer your own [Eluna](#05-lua) scripts on top of any module — e.g. an event script that buffs players who
  beat your boss while a bot group is present.

When you have reusable logic worth sharing, **package it as your own module** (next section) instead of loose
Lua/SQL — it installs the same clean way for everyone else.

---

## AzerothCore vs TrinityCore — the concrete differences

The top-of-lesson callout said TrinityCore has no module system; here's exactly what that means in practice when
you go to add a feature on each core:

| Aspect | AzerothCore | TrinityCore |
|---|---|---|
| Add a feature without touching the core | Drop a `modules/mod-*/` folder, rebuild | **No equivalent** — edit/add files under `src/server/scripts/` and recompile the core |
| Auto-discovery | CMake globs `modules/mod-*/` automatically | You register the script in the `ScriptLoader` (`src/server/scripts/<group>/<group>_script_loader.cpp`) by hand |
| Bundled config | Module ships `conf/*.conf.dist`, auto-copied to `etc/modules/` | Add your keys to `worldserver.conf.dist` and read them with `sConfigMgr` — no per-feature conf file |
| Bundled SQL auto-import | Yes — DB updater watches `data/sql/db-*/{base,updates}/` | **No module SQL pipeline**; you maintain SQL separately and apply it (the core's own `updates` mechanism is for core SQL, not your drop-ins) |
| Config reader API | `sConfigMgr->GetOption<T>("Key", default)` | `sConfigMgr->GetIntDefault/GetBoolDefault/GetStringDefault("Key", default)` — different method names |
| ScriptMgr hook classes (`PlayerScript`, `WorldScript`, etc.) | Same names, AC adds extra `OnAfter…`/`OnBefore…` hooks | Same core hooks; AC's extended hook set may not exist on TC, so a 1:1 port can need adjusting |
| Catalogue of ready features | Large official catalogue of drop-in modules | None — features are shared as patches/diffs or full forks |

> ⚠️ **Don't drop an AzerothCore module folder into a TrinityCore tree.** TC's CMake won't look for it, the
> `sConfigMgr->GetOption<>` calls won't compile against TC, and the SQL won't auto-import. Port the *logic* into a
> TC core script instead — see [C++ Core Scripting](#20-cpp) — and read [Engine Setup](#01-engine) for how the two
> source trees differ.

---

## Writing your own module

A module is *just a folder* that follows the layout CMake expects. The fastest start is to clone the official
**skeleton-module** (https://github.com/azerothcore/skeleton-module) and rename it. The full minimum C++ is in
[16-modules-skeleton.cpp](files/16-modules-skeleton.cpp); here's the structure and the essential pieces.

### Folder layout

```
modules/mod-myfeature/
├── CMakeLists.txt                 # boilerplate; marks this dir as a module
├── README.md                      # what it does + required SQL/conf
├── conf/
│   └── myfeature.conf.dist        # your config keys (copied to .conf on build)
├── data/sql/
│   ├── db-world/base/             # auto-imported world-DB SQL
│   └── db-characters/base/        # auto-imported character-DB SQL
└── src/
    ├── myfeature_loader.cpp       # declares Addmod_myfeatureScripts()
    └── myfeature.cpp              # your actual script(s) / hooks
```

| File / folder | What it does |
|---|---|
| `CMakeLists.txt` | Tells the build this folder is a module; usually short boilerplate copied from the skeleton |
| `conf/*.conf.dist` | Your config keys; AzerothCore copies it to `.conf` so users can tune your feature |
| `data/sql/db-world/base/` | SQL applied to `acore_world` (NPCs, items, gossip) — auto-imported by the DB updater |
| `data/sql/db-characters/base/` | SQL applied to `acore_characters` (per-character tables your feature needs) |
| `src/*_loader.cpp` | Declares the single `Add<mod>Scripts()` symbol the core calls to register your scripts |
| `src/*.cpp` | Your logic: `WorldScript`, `PlayerScript`, `CreatureScript`, etc. (ScriptMgr hooks) |

### The essential C++ (abridged — full file linked above)

```cpp
#include "ScriptMgr.h"
#include "Player.h"
#include "Chat.h"
#include "Configuration/Config.h"

// Read a config key from myfeature.conf:
class MyFeature_World : public WorldScript {
public:
    MyFeature_World() : WorldScript("MyFeature_World") {}
    void OnAfterConfigLoad(bool /*reload*/) override {
        _enabled = sConfigMgr->GetOption<bool>("MyFeature.Enable", true);
    }
    static bool _enabled;
};
bool MyFeature_World::_enabled = true;

// Greet players on login when enabled:
class MyFeature_Player : public PlayerScript {
public:
    MyFeature_Player() : PlayerScript("MyFeature_Player") {}
    void OnLogin(Player* player) override {
        if (!MyFeature_World::_enabled) return;
        ChatHandler(player->GetSession()).SendSysMessage("Hello from mod-myfeature!");
    }
};

// The ONE symbol the core calls to register your scripts:
void Addmod_myfeatureScripts() {
    new MyFeature_World();
    new MyFeature_Player();
}
```

Drop the folder under `modules/`, rebuild (clone → rebuild → SQL → conf, same as any module), and your feature
loads alongside the official ones. Because it's real C++, you get full engine access — far more than [Eluna](#05-lua)
exposes — at the cost of needing a rebuild to change it.

> 💡 **Prototype in Eluna, productionize as a module.** Iterate fast in hot-reloadable [Lua](#05-lua), then, once
> the logic is stable and worth sharing, port it into a module's C++ for performance and clean distribution.

> ⚠️ **TrinityCore has no module folders.** On TrinityCore you write the equivalent script under
> `src/server/scripts/` and compile it with the core — see [C++ Core Scripting](#20-cpp). The ScriptMgr hook
> style (`PlayerScript::OnLogin`, etc.) is nearly identical, so the *logic* ports; only the packaging differs.

---

## Tools worth having

| Tool | Use |
|---|---|
| **git** | Clone modules into `modules/`; keep your `modules/` tree under version control for rollback |
| **CMake + make / Docker** | Re-run CMake to discover modules, then compile (Docker `--build` does both) |
| **The catalogue** (azerothcore.org/catalogue.html) | Find vetted modules, repos, and their required SQL/conf |
| **skeleton-module** (GitHub) | The starting template for writing your own module |
| **HeidiSQL / MySQL Workbench** | Confirm a module's SQL applied (`updates` table) and inspect the tables it adds |
| **mod-eluna** | Prototype feature ideas in hot-reloadable Lua before committing to a C++ module |
| **A dev/test realm** | Add modules one at a time and confirm the build + boot before touching live |
| **[16-modules-remove.sh](files/16-modules-remove.sh)** | The clean-removal recipe — delete folder, rebuild, then drop leftover DB tables if you want a pristine database |

## Things to try

- **Build a "populated tiny realm"** — install mod-eluna + mod-transmog + npcbots + mod-solocraft + mod-ahbot,
  rebuild once, and watch a one-player server feel like a community.
- **Transmog your own art** — make a [custom-art item](#03-item), then transmog a basic weapon into it to prove
  modules and your content stack.
- **Pin a version** — `git checkout <tag>` a module to a specific commit, then deliberately roll forward later;
  practice the rollback so a bad upstream change can't surprise you.
- **Clone skeleton-module** and add a one-line "welcome" `PlayerScript::OnLogin` message — your first module.
- **Diff a module's SQL** before importing so you know exactly which NPCs/items/tables it adds to your DB.
- **Read one popular module's source** (mod-transmog is approachable) to learn real-world ScriptMgr patterns.
- **Practice a clean removal** — install a harmless cosmetic module (mod-fireworks-on-level), then remove it with
  [16-modules-remove.sh](files/16-modules-remove.sh) and confirm the rebuild drops the feature *and* you know how
  to clear its DB leftovers.

---

## Module sanity checklist

- [ ] Cloned into `modules/` with a `mod-*` folder name
- [ ] **Re-ran CMake** (not just `make`) so the module was discovered — Docker users used `--build`
- [ ] Worldserver console shows the module loading on boot
- [ ] SQL applied (auto-import confirmed in the `updates` table, or imported manually per the README)
- [ ] `*.conf.dist` copied to `*.conf` and toggles reviewed
- [ ] Added **one module at a time** and confirmed the build + boot before adding the next
- [ ] Read each module's **README** for required SQL, conf keys, and client-patch needs (e.g. mod-arac)
- [ ] **Version-pinned** each module (tag/commit) and kept `modules/` under git for rollback
- [ ] Avoided conflicting pairs (e.g. two bot modules, or two scaling systems)
- [ ] Verified the feature in-game (visit the NPC / run the command) before going live
- [ ] Know how to **remove** a module cleanly (delete folder → rebuild → drop leftover DB tables if desired)

---

## ✅ You learned

- **How the module system works** — auto-discovery of `modules/mod-*/`, and the unchanging four steps
  **clone → rebuild → SQL → conf** — plus *why* a rebuild is mandatory (C++ compiled into the worldserver).
- The **exact commands** for both **Docker** (`docker compose up -d --build`) and **source**
  (`git clone` → re-run CMake → `make` → copy `.conf.dist`), and **where** module folders, configs, and SQL live.
- An **exhaustive catalogue** of popular modules — eluna, transmog, npcbots, playerbots, solocraft, autobalance,
  individual-progression, ahbot, aoe-loot, reagent-bank, premium, learn-spells, account-mounts/all-mount, arac,
  instance-reset, 1v1-arena, low-level-rbg, cta-switch, breaking-news — each with what it adds and why.
- How modules **stack with your custom content**, how to **write your own module** (folder layout + the loader +
  a ScriptMgr hook), the **catalogue link**, and the **sanity rules** that keep a module realm buildable.
- That **TrinityCore has no drop-in modules** — the equivalent is hand-written, compiled-in [C++](#20-cpp).

Next: [Custom UI & Interface AddOns](#17-ui-addons) — the client-side Lua/XML layer players actually see.
