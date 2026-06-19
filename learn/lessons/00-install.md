<!-- pass2-complete -->
# Install the Toolkit

> **The one idea:** modding 3.3.5 is really *two pipelines* — a **client/asset** pipeline (extract → edit
> art & data → repack into a `patch-*.MPQ`) and a **server** pipeline (clone a core → edit the database →
> write scripts → run a realm). This lesson sets up the **one workbench** that feeds both, so you are never
> blocked mid-lesson hunting for a tool.

![The ModKit toolkit: a one-click installer fans out to winget apps and portable tools, which feed the client asset pipeline and the server pipeline](assets/00-install.svg)

Before we make anything, we get the tools. There is a one-click PowerShell installer that grabs the bulk of
them, a short manual list for the big/account-gated ones, and a verify script that proves each one works.
Budget **about 15 minutes** of mostly-unattended download time and your workbench is ready for every lesson
in the course. You do not need *all* of these for every lesson — the [reskin lesson](#02-texture) only needs
the texture tools; the modeling lessons add Blender — but installing the lot now means you never stop to fetch
something later.

> 💡 **Why a "toolkit" and not just one program?** There is no single "WoW mod editor." A 3.3.5 mod touches
> half a dozen file formats (`.MPQ`, `.blp`, `.m2`, `.dbc`, `.sql`, `.lua`), and each format has its own
> best-in-class tool. The skill is knowing *which tool owns which format* — that map is the real lesson here.

---

## The two pipelines (so the tools make sense)

Every tool below exists to move an asset along one of two roads. Internalize this and the install list stops
being a random pile and becomes a labeled toolbox.

| Pipeline | You start with | Tools in order | You end with | Delivered via |
|---|---|---|---|---|
| **Client / asset** | Blizzard's data or your art | wow.export → Blender/BLP2PNG → WDBX/M2Mod → MPQ Editor | a `patch-MOD.MPQ` | dropped in the player's `Data\` folder |
| **Server** | a fresh core | Git → HeidiSQL/Keira3 → VS Code (SQL/Lua) → the running worldserver | DB rows + Eluna scripts | applied to your realm DB |

The [build pipeline lesson](#18-packaging) automates the hand-off between them with `build.ps1`. For now just
know: **anything a player *sees* (models, textures, icons) ships in an MPQ; anything the server *decides*
(stats, spawns, loot, scripts) lives in the database.** Some things — like a new creature — need *both*: a
DisplayID in a `.dbc` packed into an MPQ, plus a `creature_template` row in the DB. See [Custom Creature](#04-creature)
for that full round-trip.

> ⚠️ **3.3.5a specifically.** WotLK uses an *older* generation of every file format. Modern tools (the latest
> wow.export, Blender 4.x add-ons) can usually *target* 3.3.5, but always confirm a tool supports the WotLK
> versions: **DBC** (not the newer DB2), **M2 version 256–257**, and **BLP2**. A Shadowlands-era export will
> not load in a WotLK client.

---

## The one-click installer

In the `WoW-ModKit` folder, right-click **`install-toolkit.ps1`** → *Run with PowerShell*, or run it from a
terminal. It uses **winget** for the big GUI apps and downloads the portable tools into `00-tools/`.

```powershell
# from the WoW-ModKit folder
powershell -ExecutionPolicy Bypass -File install-toolkit.ps1
```

A copy you can read and re-run lives here: [files/00-install-toolkit.ps1](files/00-install-toolkit.ps1). It is
**best-effort** (one failed download will not abort the rest) and **idempotent** (safe to re-run; it overwrites
each tool's folder cleanly). At the end it prints a green/red summary so you can see exactly what landed.

If `winget` is missing, open the Microsoft Store and update **App Installer**, then re-run — or install the big
apps by hand with [files/00-install-winget.txt](files/00-install-winget.txt).

> 💡 **`-ExecutionPolicy Bypass`** only relaxes the policy for *this one run* — it does not weaken your machine
> globally. It is the standard way to run a trusted local script without permanently changing PowerShell's
> policy.

📸 *Screenshot slot: the installer's final green/red "Summary" block in the PowerShell window → save as assets/shots/00-install-1.png*

---

## What the installer installs (system apps)

These four go in via **winget** and end up on your system PATH, so you can call them by name anywhere.

| App | What it does for modding | Where it comes from | First lesson that needs it |
|---|---|---|---|
| **Git** | clone the AzerothCore/TrinityCore source + modules; version-control *your* mod so you can roll back a bad edit | `winget install Git.Git` | [Engine Setup](#01-engine) |
| **VS Code** | edit `.lua`, `.sql`, `.conf`, `.toc`; syntax highlighting, find-in-files, integrated terminal | `winget install Microsoft.VisualStudioCode` | [Eluna Scripting](#05-lua) |
| **Blender** | author/edit 3D models and bake textures; runs the WoW import/export add-ons | `winget install BlenderFoundation.Blender` | the modeling lessons |
| **HeidiSQL** | fast Windows GUI to browse/edit the `world`, `auth`, and `characters` MySQL databases | `winget install HeidiSQL.HeidiSQL` | [Items](#03-item) |

Two more are **optional** but smooth the road; the installer leaves them commented so you opt in:

| Optional app | Why you might want it | Command |
|---|---|---|
| **Node.js (LTS)** | runtime required to build and run **Keira3**, the web DB editor | `winget install OpenJS.NodeJS.LTS` |
| **Docker Desktop** | the *easiest* way to stand up a dev realm — a container instead of compiling a core | `winget install Docker.DockerDesktop` |

> 💡 **VS Code extensions worth adding** (Extensions panel, `Ctrl+Shift+X`): **Lua** (sumneko/Lua language
> server) for Eluna autocompletion, **SQLTools** to run queries from the editor, and **MagicPython**/**PowerShell**
> for the build scripts. None are required, all save time.

---

## The prerequisite the toolkit does *not* install: a database **server**

This trips nearly everyone, so it gets its own section. **HeidiSQL and Keira3 are database *clients* — they
are not a database.** They connect to a MySQL-compatible *server* that must already be running. The toolkit
installs the editors; it does **not** install the server, because most people get their server from the core
itself (the Docker image bundles one) and you should not run two competing MySQL services on one machine.

You need a server in exactly one of these ways:

| Your path | Where the DB server comes from | Action here |
|---|---|---|
| **Docker dev realm** (easiest) | the AzerothCore/TrinityCore Docker stack ships a MySQL container | install **nothing** extra — it comes up in [Engine Setup](#01-engine) |
| **Source build** | you install MySQL/MariaDB yourself | run `00-install-prereqs.ps1` (below) **before** [Engine Setup](#01-engine) |
| **Already have MySQL** | an existing service on `127.0.0.1:3306` | just point HeidiSQL/Keira3 at it |

For the source-build path there is a second helper script that installs the **server-side prerequisites** the
asset toolkit leaves out — the database engine **and** the C++ build chain a core needs to compile:

```powershell
# only if you will COMPILE a core (skip entirely if you use Docker)
powershell -ExecutionPolicy Bypass -File 00-install-prereqs.ps1
```

A copy lives at [files/00-install-prereqs.ps1](files/00-install-prereqs.ps1). It installs:

| Prereq | Why you need it | Exact version that works on 3.3.5a |
|---|---|---|
| **MySQL Server** | the actual database HeidiSQL/Keira3/worldserver talk to | **MySQL 8.0** (AC + TC). MariaDB **10.5/10.6** also works for AC; TC also accepts MySQL 5.7 |
| **CMake** | generates the Visual Studio project that builds the core | **3.16+** (3.21+ recommended) |
| **Visual Studio 2022** | the C++ compiler (MSVC) that actually compiles the core | 2022 Community + **Desktop development with C++** workload |
| **Boost** | C++ library the core links against | **1.78+** (set `BOOST_ROOT`) |
| **OpenSSL** | encryption the auth/world servers require | **3.x, Win64 full** (set `OPENSSL_ROOT_DIR`) |

> ⚠️ **Pick the server *once*.** If Docker's MySQL and a hand-installed MySQL both listen on **3306**, one
> will fail to start. If you go Docker, do **not** also install MySQL with the prereqs script. The exact
> connection values you will use everywhere downstream: host `127.0.0.1`, port **3306**, user `root`, plus the
> password you set during MySQL setup (Docker's default AC password is `password`). Write that password down —
> [Engine Setup](#01-engine) needs it immediately.

> 💡 **WotLK client build is `12340`.** Whichever core you run must serve the **3.3.5a / build 12340** client.
> Keep that number handy: WDBX uses it to pick DBC definitions, and your `realmlist` / client version must match
> or you get *"This account is not valid for this version."*

---

## What the installer downloads (portable tools → `00-tools/`)

These have no installer — they are unzipped into `00-tools/` and run in place. This keeps them versioned with
your kit and out of your system folders.

| Tool | Owns this format | What you do with it | Source |
|---|---|---|---|
| **Ladik's MPQ Editor** | `.MPQ` | open Blizzard's `patch-*.MPQ`, extract files, and **repack your own** `patch-MOD.MPQ` | zezula.net |
| **listfiles** | (companion) | the master filename list MPQ Editor uses so archives show *real* paths, not hashes | zezula.net |
| **wow.export** | `.m2`/`.wmo`/`.blp`/maps | extract models, textures, and map tiles from the client to OBJ/PNG/BLP | github.com/Kruithne/wow.export |
| **WDBX Editor** | `.dbc` | open and edit client DBC tables — the **DisplayID / item-visual / spell-visual** layer | github.com/WowDevTools/WDBXEditor |
| **BLP2PNG / BLPConverter** | `.blp` ↔ `.png` | convert textures both ways so you can edit in any image editor, then convert back for the client | github.com/wotlk-cloud/BLP2PNG |

After it runs you should see, under `00-tools/`: `MPQEditor/`, `wow.export/`, `WDBXEditor/`, `BLP2PNG/`, and
`listfiles.zip`. The full annotated link list is in `00-tools/LINKS.md` (a copy is
[files/00-install-LINKS.md](files/00-install-LINKS.md)).

---

## Install yourself (account / GUI / add-on)

A handful of tools are best installed by hand — they need an account, a GUI installer, or they are add-ons that
live *inside* Blender.

| Tool | What it does | Get it from |
|---|---|---|
| **WoWbject Importer** | Blender add-on: imports wow.export OBJ/M2 with materials wired up correctly | github.com/ThatAsherGuy/WoWbjectImporter |
| **WoW Blender Studio** | Blender add-on: full M2/WMO **import *and* export** workflow — the modeling lessons' workhorse | gitlab.com/skarnproject/blender-wow-studio |
| **M2Mod** | converts/edits WotLK `.m2` models — re-rig, port a model to 3.3.5, fix bones | github.com/M2Mod/m2mod |
| **Keira3** | web DB editor purpose-built for AzerothCore/TrinityCore world tables (forms instead of raw SQL) | github.com/azerothcore/Keira3 |
| **Docker Desktop** | optional dev-realm runtime (see above) | docker.com/products/docker-desktop |

**Installing a Blender add-on:** download the add-on's `.zip` (do *not* unzip it), open Blender →
*Edit → Preferences → Add-ons → Install…* → pick the zip → tick the checkbox to enable it. It now appears in
Blender's sidebar (`N` key) under its own tab.

**Running Keira3 (needs Node.js):**
```bash
git clone https://github.com/azerothcore/Keira3
cd Keira3
npm install
npm start          # opens the editor at http://localhost:4200
```

> 📚 **Bookmark this:** the [WoTLK Modding Wiki](https://wotlkdev.github.io/wiki/) is the community reference
> for file formats and deeper techniques. We point at it throughout the course.

---

## The ModKit folder layout

The installer drops portable tools into `00-tools/`, but the whole kit follows a numbered layout so the build
script knows where everything is. Learn it once:

| Folder | Holds | You touch it when |
|---|---|---|
| `00-tools/` | the portable tools above + `LINKS.md`, `TOOLS.md` | running any extract/pack step |
| `10-engine/` | the cloned core + your dev-realm files | [Engine Setup](#01-engine) |
| `20-source/` | **your work**, the part kept in Git | every authoring lesson |
| `20-source/textures/` | your `.png`/`.blp` source art | [Textures](#02-texture) |
| `20-source/models/` | your `.obj`/`.m2` model work | modeling lessons |
| `20-source/dbc/` | edited `.dbc` tables (DisplayIDs, etc.) | [Items](#03-item), [Custom Creature](#04-creature) |
| `20-source/sql/` | your `.sql` DB changes | most data lessons |
| `20-source/lua/` | your Eluna scripts | [Eluna Scripting](#05-lua) |
| `20-source/client/` | client-only files staged for the MPQ | [Packaging](#18-packaging) |
| `30-build/` | the build output: `patch-MOD.MPQ` + `server-deploy/` | running `build.ps1` |

> 💡 **Why numbered folders?** They sort in the order you *use* them (tools → engine → source → build) and the
> prefix doubles as a stable name `build.ps1` can reference without ambiguity. The same numbering scheme names
> the lessons.

---

## AzerothCore vs TrinityCore — toolkit differences

The asset tools (MPQ Editor, wow.export, WDBX, Blender, BLP, M2Mod) are **core-agnostic** — they operate on the
*client* and do not care which server you run. The differences show up only on the **server** side:

| Concern | AzerothCore | TrinityCore |
|---|---|---|
| Easiest install | Docker image (one command) or scripted source build | source build (CMake + Visual Studio) |
| Recommended DB editor | **Keira3** is built and maintained by the AC team | HeidiSQL/Keira3 both work; TC has its own DB conventions |
| Eluna scripting | ships as a module you add | available as a fork/module; check your build |
| Module ecosystem | large, `git clone` into `modules/` then rebuild | fewer drop-in modules; more C++-script-oriented |
| Beginner friendliness | higher — this course defaults to AC | very capable, slightly steeper setup |
| **Default DB names** | `acore_world`, `acore_characters`, `acore_auth` | `world`, `characters`, `auth` |
| **Server binaries** | `worldserver` / `authserver` | `worldserver` / `authserver` (same names, different builds) |
| **Repo to clone** | `github.com/azerothcore/azerothcore-wotlk` | `github.com/TrinityCore/TrinityCore` (branch **3.3.5**) |
| **Custom-content folder** | `data/sql/custom/` per-module + `modules/` | `sql/custom/` you maintain yourself |
| **MySQL version** | 8.0 (MariaDB 10.5/10.6 ok) | 5.7 or 8.0 |

This course **defaults to AzerothCore** for examples but flags TrinityCore differences as they come up. Either
way the *toolkit* you install here is the same; see [Engine Setup](#01-engine) to pick and stand up your core.

> 💡 **Why the DB-name difference matters at *install* time.** When you save your HeidiSQL/Keira3 session you
> will eventually point it at one of these schema names. Save the session now with the right prefix for your
> chosen core so you are not renaming connections later. SQL you write against `acore_world` will reference
> AC-specific table layouts; the same edit on TC targets `world` and occasionally different column names — this
> course calls those out per-lesson (see [Items](#03-item) and [Custom Creature](#04-creature)).

> ⚠️ Pick **one** core for a given project and stay on it. The world DB schema differs in places, and SQL
> written against AC's `acore_world` will not always apply cleanly to a TC `world` database.

---

## The file formats your tools speak

The toolkit makes sense once you can name every format and the tool that owns it. This is the single most
useful table in the lesson — keep it open while you work. Every one of these is a WotLK-era version; a tool
that only understands a newer expansion's variant will not help you here.

| Format | What it is | 3.3.5a version | Tool that edits it | Where it lives |
|---|---|---|---|---|
| `.MPQ` | Blizzard's archive/container | MPQ v1 | **MPQ Editor** | `WoW\Data\` (`patch-*.MPQ`) |
| `.blp` | WoW's texture image format | **BLP2** | **BLP2PNG** + any image editor | inside MPQs, packed into your patch |
| `.png` | working texture format | n/a | any image editor | `20-source/textures/` |
| `.m2` | character/creature/item model | **version 256–257** | **M2Mod** + Blender add-ons | inside MPQs |
| `.skin` | M2 mesh/LOD companion | WotLK | exported alongside `.m2` | beside the `.m2` |
| `.wmo` | world-map object (buildings) | WotLK | **WoW Blender Studio** | inside MPQs |
| `.dbc` | client data tables (DisplayID, spell visual, item visual) | **DBC** (not DB2) | **WDBX Editor** | `Data\dbc\` (packed in a patch) |
| `.adt`/`.wdt` | terrain/map tiles | WotLK | wow.export (read), Noggit (edit) | inside MPQs |
| `.sql` | server database changes | n/a | **VS Code**, HeidiSQL, Keira3 | `20-source/sql/` |
| `.lua` | Eluna server scripts | n/a | **VS Code** | `20-source/lua/` |
| `.conf` | server/auth config | n/a | **VS Code** | `10-engine/` |
| `.toc` | UI add-on manifest | n/a | **VS Code** | `Interface\AddOns\` |
| `.skin` already listed; `.anim` | external M2 animation data (some creatures) | WotLK | M2Mod / Blender add-on | beside the `.m2` inside MPQs |
| `.bls` | compiled shader | WotLK | **leave alone** (rarely edited) | `Shaders\` inside MPQs |
| `.wdb` | client-side cache (item/creature names) | WotLK | **delete to refresh**, never edit | `WoW\Cache\WDB\` (not in a patch) |
| `.lst` / listfile | filename map for MPQ Editor | n/a | MPQ Editor loads it | `00-tools/` (`listfiles.zip`) |
| `Wow.exe` | the client itself | build **12340** | 4 GB patcher (one-time) | `WoW\` root (not in a patch) |

> 💡 **`.wdb` is the cache that lies to you.** If you rename an item or NPC in the DB and the client still shows
> the old name, delete the `Cache\WDB\` folder and relog — the client cached it. This is *not* an MPQ file and
> never goes in a patch; it is covered again in [Items](#03-item).

> 💡 **The big mental split again:** `.blp`, `.m2`, `.wmo`, `.dbc`, `.adt` are **client** files (they ship in an
> MPQ); `.sql`, `.lua`, `.conf` are **server** files (they never go in a patch). Putting a server file in your
> MPQ does nothing; trying to "patch" a DB change into the client is the #1 beginner confusion.

---

## MPQ patch letters — why `patch-MOD.MPQ` works

WoW loads patches in a fixed order, and *later letters override earlier ones*. Knowing the order tells you
which letter to name your patch so it wins. The client auto-loads `patch.MPQ`, `patch-2.MPQ`, `patch-3.MPQ`,
then alphabetical letter patches.

| Patch | Loaded | Contains | Touch it? |
|---|---|---|---|
| `patch.MPQ`, `patch-2`, `patch-3` | first | Blizzard's official content | never — leave originals alone |
| `patch-4` … `patch-9` | next | sometimes server-provided base content | usually leave alone |
| `patch-A` … `patch-Z` | last (A→Z) | **your custom content** | **yes — name yours here** |

Name your output `patch-MOD.MPQ` (or any high letter like `patch-Z`) so it loads last and your files win over
the originals. The [packaging lesson](#18-packaging) and `build.ps1` produce exactly this. To override a
Blizzard texture, you simply place a file at the **same internal path** inside a later-loading patch.

> ⚠️ A 3.3.5 client also needs the **4 GB large-address-aware patch** to load big custom-content sets without
> running out of memory. If your client crashes on login with a heavy patch, that is the usual cause — apply
> the 4 GB unlock to `Wow.exe`.

---

## Configure each tool once

A few one-time settings save hours later. Do these right after install.

- **MPQ Editor — load the listfile.** *Options → Listfiles → Add* the `listfiles.zip` the installer fetched.
  Without it, archives show meaningless hash names instead of real paths like `Interface\Icons\INV_Sword_04.blp`.
- **wow.export — point it at your client.** In *Settings*, set the WoW install directory (the folder with
  `Wow.exe` / `Data\`). Pick the **export format** (OBJ for Blender) and an export folder under `20-source/`.
- **WDBX Editor — set the DBC definitions.** It needs the WotLK (`3.3.5 / build 12340`) field definitions to
  read columns correctly; choose that build when prompted so column names line up.
- **Blender — enable the add-ons and set units.** Enable WoWbject and/or WoW Blender Studio in *Preferences →
  Add-ons*; WoW models import at a small scale, so the add-ons' import options handle scaling for you.
- **HeidiSQL — save a session.** Create a session for `127.0.0.1`, user `root` (or your DB user), so you can
  reconnect to the realm DB in one click. See [Engine Setup](#01-engine) for the DB credentials.
- **Git — set your identity.** `git config --global user.name "you"` and `git config --global user.email ...`
  so your mod's commit history is attributed. Then `git init` inside `20-source/` to version your work.

> 💡 **Version-control just `20-source/`.** That folder is your actual creative work and is small/text-friendly.
> Do **not** commit `00-tools/` (big binaries), `10-engine/` (the whole core), or `30-build/` (regenerable
> output) — add them to `.gitignore`. See [Packaging](#18-packaging) for a ready-made ignore list.

---

## Verify each tool works

Installing is not the same as *working*. Run the verify script — it prints a green **OK** or red **MISSING**
for every tool and tells you the fix for each gap.

```powershell
powershell -ExecutionPolicy Bypass -File 00-install-verify.ps1
```

The script is here: [files/00-install-verify.ps1](files/00-install-verify.ps1). Or check by hand:

| Tool | Verify command / action | Healthy result |
|---|---|---|
| **Git** | `git --version` | prints a version like `git version 2.x` |
| **VS Code** | `code --version` | prints a version + commit hash |
| **Blender** | launch it; *Edit → Preferences → Add-ons* | the WoW add-ons appear and toggle on |
| **HeidiSQL** | launch; *New session* → connect to `127.0.0.1` | connects (after your DB is up in [Engine Setup](#01-engine)) |
| **MPQ Editor** | run `MPQEditor.exe`; *File → Open* a `patch-3.MPQ` | the archive's file tree lists with real paths |
| **wow.export** | run it; point it at your WoW install | it lists models/textures to export |
| **WDBX Editor** | run it; open `Item.dbc` | rows + columns display |
| **BLP2PNG** | drag a `.blp` onto the converter | a `.png` appears beside it |
| **Node.js** | `node --version` | prints `v20.x` or similar (only if you installed it) |
| **Docker** | `docker --version` | prints a version (only if you installed it) |

> 💡 If `git --version` or `code --version` says "not recognized" right after install, **close and reopen the
> terminal** — the PATH only refreshes in new shells.

📸 *Screenshot slot: MPQ Editor open on a Blizzard `patch-3.MPQ` with the file tree expanded → save as assets/shots/00-install-2.png*

---

## Worked example — a complete "Day 1" from empty machine to proven workbench

This is the whole install carried through in order, with the **exact commands** and the **result you should see**
at each step. Do it once and every later lesson just works. A script version of this exact sequence is
[files/00-install-first-run.ps1](files/00-install-first-run.ps1).

**Goal:** end the session with (a) every tool green, (b) one texture round-tripped `.blp → .png → .blp`, and
(c) a live MySQL server you can connect to.

1. **Bulk install.** From the `WoW-ModKit` folder:
   ```powershell
   powershell -ExecutionPolicy Bypass -File install-toolkit.ps1
   ```
   *Expected:* a green/red **Summary** block; Git, VS Code, Blender, HeidiSQL show **ok**, and `00-tools/` now
   contains `MPQEditor/`, `wow.export/`, `WDBXEditor/`, `BLP2PNG/`, `listfiles.zip`.

2. **Install the prerequisites the toolkit skips** (the DB server — skip if you chose Docker):
   ```powershell
   powershell -ExecutionPolicy Bypass -File 00-install-prereqs.ps1
   ```
   During MySQL setup, set a **root password** and write it down. *Expected:* a running MySQL 8.0 service.

3. **Reopen the terminal** (so PATH refreshes) and prove the command-line tools are live:
   ```powershell
   git --version      # git version 2.x
   code --version     # 1.x + commit hash
   mysql --version    # mysql  Ver 8.0.x   <- this proves the SERVER, not just an editor
   ```

4. **Prove the database accepts you** (the `-p` with no value prompts for the password — never type it inline):
   ```powershell
   mysql -u root -p -e "SELECT VERSION(); SHOW DATABASES;"
   ```
   *Expected:* the version prints and you see `information_schema`, `mysql`, `performance_schema`, `sys`.
   (The `acore_*` / `world` databases appear later, in [Engine Setup](#01-engine).)

5. **Save a HeidiSQL session.** Open HeidiSQL → *New* → Host `127.0.0.1`, User `root`, your password, Port `3306`
   → *Open*. *Expected:* it connects and lists the same default schemas. Save the session as `dev-realm`.

6. **Configure MPQ Editor.** *Options → Listfiles → Add* → `00-tools/listfiles.zip`. *Expected:* archives now
   show real paths.

7. **Round-trip a texture** (the entire art loop in one minute):
   - MPQ Editor → *File → Open* → `<WoW>\Data\patch-3.MPQ` → browse `Interface\Icons\` → extract
     `INV_Sword_04.blp`.
   - Drag that `.blp` onto **BLP2PNG** → `INV_Sword_04.png` appears. Recolor it in any image editor.
   - Drag the edited `.png` back onto BLP2PNG → a new `.blp`. *Expected:* a valid `.blp` beside the png.

8. **Prove the client loads your patches.** MPQ Editor → *File → New MPQ* → add any dummy file → save as
   `patch-Z.MPQ` → drop it in `<WoW>\Data\` → launch the client. *Expected:* the client reaches the login
   screen with **no crash**. That confirms the client-side pipeline end to end.

9. **Final verify.** Run the script and confirm every line is green:
   ```powershell
   powershell -ExecutionPolicy Bypass -File 00-install-verify.ps1
   ```

**In-game result of this walkthrough:** nothing visibly changes in-game yet — and that is the *correct* outcome.
This lesson builds the workbench; the first thing a *player* sees comes in [Textures](#02-texture) (a reskinned
icon) once you have a realm from [Engine Setup](#01-engine) to log into.

---

## Common mistakes & gotchas

- **Installing a DB editor and expecting a database.** HeidiSQL/Keira3 are clients. No MySQL/MariaDB server =
  "Can't connect to MySQL server on 127.0.0.1". See the prerequisites section above.
- **Two MySQL servers on port 3306.** Docker's bundled MySQL *and* a hand-installed one will collide; one
  silently fails to start. Choose one path.
- **Editing inside `00-tools/` and committing it.** Version-control only `20-source/`. Big binaries in Git make
  the repo unusable; `.gitignore` the rest.
- **Newer-expansion tools on WotLK files.** A Shadowlands wow.export export, an M2 above version 257, or a DB2
  (instead of DBC) will not load in a 3.3.5a client. Always confirm **DBC / M2 256–257 / BLP2 / build 12340**.
- **Forgetting the 4 GB patch.** A stock 32-bit `Wow.exe` runs out of address space with heavy custom content
  and crashes on login. Apply the 4 GB large-address-aware unlock once.
- **PATH not refreshed.** `git`/`code`/`mysql` "not recognized" right after install almost always means you are
  still in the *old* shell. Open a new terminal.
- **Putting a server file in an MPQ (or vice versa).** `.sql`/`.lua`/`.conf` are **server** files and never go in
  a patch; `.blp`/`.m2`/`.dbc` are **client** files and never go in the DB. This is the #1 beginner confusion.
- **Mismatched core for the schema.** SQL written for `acore_world` (AzerothCore) is not guaranteed to apply to
  TrinityCore's `world`. Pick one core per project.
- **Unzipping a Blender add-on before installing.** Blender wants the **zip itself** in *Preferences → Add-ons →
  Install…*; unzipping first means the add-on never appears.
- **WDBX showing the wrong columns.** If DBC column names look garbled, you picked the wrong definitions — select
  the **3.3.5 / build 12340** definitions.

---

## FAQ

**Q: Do I have to install *all* of these tools before I can start?**
A: No. Each lesson lists its prerequisites. The texture lesson needs only MPQ Editor + BLP2PNG; the modeling
lessons add Blender + the add-ons; the data lessons need a DB editor and a running realm. Installing everything
now just means you never stop mid-lesson — but you can install lazily.

**Q: The toolkit installed HeidiSQL but I still can't connect to a database. What's wrong?**
A: HeidiSQL is only a *client*. You need a MySQL/MariaDB **server** running on `127.0.0.1:3306`. Either run the
Docker dev realm (which bundles one) or run `00-install-prereqs.ps1` to install MySQL 8.0. See the prerequisites
section above.

**Q: Docker or a source build — which should a beginner pick?**
A: Docker. It brings up the core *and* its database in one command with no compiler, no Boost, no OpenSSL. Build
from source only when you need to modify C++ scripts or want full control. Either way the asset toolkit here is
identical — the choice only affects the server side ([Engine Setup](#01-engine)).

**Q: Can I use these tools for Cataclysm/MoP/retail instead of 3.3.5a?**
A: Some, but versions differ sharply. Later expansions use **DB2** (not DBC), newer **M2** versions, and **BLP**
variants the WotLK tools may not read. This course is WotLK-only; assume a tool targets 3.3.5a only if it says
so. Always confirm DBC / M2 256–257 / BLP2 / build 12340.

**Q: Where do I actually get the 4 GB patch, and do I need it just to install the toolkit?**
A: You do **not** need it to install the toolkit — it is a one-time patch to the *client's* `Wow.exe` so a 32-bit
client can use more memory with heavy custom content. Apply it before you load a large `patch-MOD.MPQ`; many
WotLK launcher/patch packs include a "4GB" or "LAA" applier. See [Packaging](#18-packaging) for when it matters.

**Q: Is it safe to run `-ExecutionPolicy Bypass`? My antivirus flagged a portable tool.**
A: `-ExecutionPolicy Bypass` relaxes the policy for that **one run** only; it does not weaken the machine. Some
portable tools are unsigned and may trip SmartScreen — that is normal for community tools. Download only from the
canonical repos in `LINKS.md` (the installer already does), and avoid random reupload mirrors.

**Q: Which MySQL version should I install — and does MariaDB work?**
A: **MySQL 8.0** is the safe default for both cores. **MariaDB 10.5/10.6** works for AzerothCore; TrinityCore
also accepts MySQL 5.7. Avoid MySQL 9.x for now — tooling lags behind it.

**Q: Do I install the Eluna Lua tools here?**
A: There is no separate Eluna *installer* — Eluna ships with/inside the core you build in [Engine Setup](#01-engine).
The only tool you need for Lua here is **VS Code** (plus the Lua extension). You write scripts in
[Eluna Scripting](#05-lua).

---

## Things to try

Get hands-on now — these prove the round-trip works before you depend on it in a real lesson.

- **Crack open an MPQ.** In MPQ Editor, open `Data\patch-3.MPQ` from a WoW install. Browse to
  `Interface\Icons\` and extract one `.blp` icon. *Why it's useful:* this is exactly how you grab a base
  texture to reskin in [Textures](#02-texture).
- **Round-trip a texture.** Convert that extracted `.blp` to `.png` with BLP2PNG, recolor it in any image
  editor, convert it back to `.blp`. *Why:* this is the entire art edit loop in one minute.
- **Export a model.** In wow.export, find a simple creature or item model and export it to OBJ + textures. Open
  the OBJ in Blender with the WoWbject add-on. *Why:* confirms your modeling chain before the harder lessons.
- **Read a DBC.** Open `Item.dbc` (or `CreatureDisplayInfo.dbc`) in WDBX Editor and find the row for a known
  item/creature. *Why:* DisplayIDs live here; you will edit this table for [custom creatures](#04-creature).
- **Make an empty patch.** In MPQ Editor, *File → New MPQ*, add a single dummy file, save as `patch-Z.MPQ`,
  drop it in `Data\`, launch the client. *Why:* proves the client loads your patches at all — the foundation of
  every client-side mod and the [packaging](#18-packaging) step.
- **Spin up Keira3** against an AzerothCore demo DB and click through a `creature_template`. *Why:* shows you
  the friendly face of the data you will otherwise edit as SQL.

---

## Troubleshooting the install

| Symptom | Likely cause | Fix |
|---|---|---|
| `winget` not recognized | old/missing App Installer | update **App Installer** in Microsoft Store, reopen terminal |
| Script "cannot be loaded… not digitally signed" | execution policy | run with `-ExecutionPolicy Bypass` (see above) |
| A portable tool shows `FAIL` in the summary | download URL changed / rate limit | re-run later, or grab it manually from `LINKS.md` |
| `git`/`code` "not recognized" after install | PATH not refreshed | close and reopen the terminal |
| MPQ Editor shows hash names, not file paths | listfile not loaded | load `listfiles.zip` via *Options → Listfiles* |
| Blender add-on greyed out | wrong Blender version | use Blender 4.x and re-install the add-on zip |
| wow.export can't find your client | no client path set | point it at your WoW `Data\` folder in its settings |
| HeidiSQL/Keira3: "Can't connect to MySQL server on 127.0.0.1" | no DB **server** installed/running | run `00-install-prereqs.ps1` or start the Docker stack; the editors are clients, not servers |
| `mysql --version` works but `mysql -u root -p` fails with "Access denied" | wrong root password | use the password you set during MySQL setup (Docker AC default: `password`) |
| MySQL service won't start | port **3306** already taken by another MySQL | run only one server; stop the conflicting service or change its port |
| `node`/`npm` "not recognized" when starting Keira3 | Node LTS not installed | `winget install OpenJS.NodeJS.LTS`, reopen the terminal |
| Client crashes on login with a heavy custom patch | 4 GB patch not applied | apply the 4 GB / LAA unlock to `Wow.exe` (one-time) |
| Client: "This account is not valid for this version." | client build ≠ server's expected **12340** | use a true 3.3.5a (build 12340) client against a WotLK core |
| BLP2PNG produces a black/garbled image | source `.blp` is an unsupported BLP variant | confirm it is **BLP2** (WotLK); extract from a 3.3.5a MPQ, not a later expansion |

> ⚠️ Some portable tools are unsigned and may trip SmartScreen or antivirus. They are community tools from the
> repos listed in `LINKS.md`; download only from those sources, and prefer the installer (which fetches from the
> canonical URLs) over random reupload sites.

---

## Tools (quick reference)

| Tool | What it does | Where to get it |
|---|---|---|
| **Git** | clone cores/modules; version your mod | winget `Git.Git` |
| **VS Code** | edit Lua/SQL/conf/toc | winget `Microsoft.VisualStudioCode` |
| **Blender** | model + texture authoring | winget `BlenderFoundation.Blender` |
| **HeidiSQL** | Windows GUI for the MySQL DBs | winget `HeidiSQL.HeidiSQL` |
| **MPQ Editor** | extract/pack `patch-*.MPQ` | zezula.net (`00-tools/`) |
| **wow.export** | extract client models/textures/maps | github Kruithne/wow.export (`00-tools/`) |
| **WDBX Editor** | edit `.dbc` (DisplayID layer) | github WowDevTools/WDBXEditor (`00-tools/`) |
| **BLP2PNG** | `.blp` ↔ `.png` conversion | github wotlk-cloud/BLP2PNG (`00-tools/`) |
| **M2Mod** | convert/edit WotLK `.m2` models | github M2Mod/m2mod |
| **WoWbject / WoW Blender Studio** | Blender import/export add-ons | github / gitlab (manual) |
| **Keira3** | web DB editor for AC/TC | github azerothcore/Keira3 (needs Node) |
| **Docker Desktop** | run a dev realm easily | docker.com (optional) |

---

## Your install checklist
- [ ] Ran `install-toolkit.ps1`; summary shows **ok** for Git, VS Code, Blender, HeidiSQL
- [ ] `00-tools/` contains MPQEditor, wow.export, WDBXEditor, BLP2PNG, and listfiles
- [ ] `git --version` and `code --version` both print (terminal reopened if not)
- [ ] (optional) Node.js installed for Keira3; Docker installed for an easy dev realm
- [ ] A **database server** exists (Docker stack, or MySQL/MariaDB via `00-install-prereqs.ps1`) and `mysql -u root -p` connects
- [ ] (source-build only) CMake, Visual Studio C++ workload, Boost, OpenSSL installed; `BOOST_ROOT`/`OPENSSL_ROOT_DIR` set
- [ ] Blender add-ons (WoWbject and/or WoW Blender Studio) installed and enabled
- [ ] M2Mod downloaded if you plan to do model lessons
- [ ] Ran `00-install-verify.ps1` — all green, or every red has a known fix
- [ ] Tried the round-trip: extracted a `.blp` from an MPQ, converted it PNG↔BLP
- [ ] Made a dummy `patch-Z.MPQ` and confirmed the client loads it
- [ ] Picked a core (AzerothCore vs TrinityCore) for your project
- [ ] Understand the **two pipelines** and the `00–30` folder layout

---

## ✅ You learned
- The two modding pipelines — **client/asset** (extract → edit → repack into a `patch-*.MPQ`) and **server**
  (clone → DB → scripts → realm) — and which tool owns which file format.
- How to run the **one-click `install-toolkit.ps1`**, what it installs via **winget** vs downloads into
  `00-tools/`, and how to install the **manual** add-ons and Keira3.
- The full **tool list** with what each does and where to get it, the **ModKit folder layout**, and the
  **AzerothCore vs TrinityCore** differences that matter at install time.
- That the editors need a separate **database server** (MySQL 8.0 / MariaDB), which path supplies it (Docker vs
  source build), and the **source-build prerequisites** (CMake, VS C++, Boost, OpenSSL).
- A complete **Day-1 worked example** from empty machine to proven workbench, the **common mistakes & gotchas**,
  and an **FAQ** for the questions that actually come up.
- How to **verify** every tool works (script + by-hand checks), concrete **things to try** to prove the
  round-trip, and a complete **troubleshooting** table and checklist.

Next: [Engine Setup](#01-engine) — stand up a server to test your mods on. Then dive into [Textures](#02-texture),
[Items](#03-item), [Custom Creature](#04-creature), and [Eluna Scripting](#05-lua); when you are ready to ship,
see [Packaging](#18-packaging) and [Security](#33-security).
