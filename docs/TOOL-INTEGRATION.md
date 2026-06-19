# AzerothForge — Tool Integration & Reverse-Engineering Design

**Target:** World of Warcraft **3.3.5a (WotLK, build 12340)** modding for **AzerothCore** and **TrinityCore** private servers.
**Vision:** one desktop app ("GtkRadiant for WoW server modding") that wraps, replaces, or orchestrates the fragmented 3.3.5a toolchain so a modder never has to alt-tab between ten half-abandoned utilities.
**Stack (as built):** Electron + Node, `mysql2` for DB, a `tools.js` on-disk detector for external binaries, and `forge.config.json` carrying DB/SOAP/tool-path config.

This document specifies, for every external tool in the ecosystem:

1. **What it does**
2. **Repo / source URL**
3. **Invocation surface** — GUI-only / CLI / console-script / library
4. **Automation / scripting surface**
5. **Integration decision** — one of:
   - **(A) SHELL OUT** — wrap its CLI/console; we drive it as a child process.
   - **(B) REIMPLEMENT** — re-do its function natively in-app (no dependency on the binary).
   - **(C) LAUNCH AS HELPER** — open the GUI tool, let the user work, hand files back and forth.

A decision is justified in each section. The integration matrix at the end summarizes everything, followed by the unified pipeline and a build-priority ranking.

---

## Decision rubric

| Choose | When |
|---|---|
| **(A) Shell out** | Tool has a clean CLI/console, is stable, and reimplementing is real work (format parsing, DXT codecs, MPQ crypto). Lowest effort, inherits upstream correctness. Cost: ship/locate the binary, parse stdout. |
| **(B) Reimplement** | The function is small, the format is well-documented, OR a good library exists in our runtime (Node/native). Buys us a seamless single-window UX with no external dependency and no GUI-only blockers. |
| **(C) Launch as helper** | Tool is GUI-only with deep interactive UX we cannot and should not rebuild (3D viewport editing, terrain sculpting). We own the *handoff* (export the right files, watch for the result), not the editing. |

---

## 1. Ladik's MPQ Editor (Zezula) — patch archive packing

- **What:** The de-facto GUI tool for creating/editing **MPQ** archives — the container format WoW 3.3.5a loads `patch-*.MPQ` from `Data/`. Add/extract/rename/delete files, compact, set listfiles.
- **Source:** http://www.zezula.net/en/mpq/download.html · community mirror https://github.com/OMGhixD-OG/Ladiks-MPQ-Editor · also on [Hive Workshop](https://www.hiveworkshop.com/threads/ladiks-mpq-editor.249562/).
- **Invocation:** GUI by default; **`MPQEditor.exe /console`** opens a scriptable **"MoPaQ 2000" console** — this is the key automation surface.
- **Automation / scripting surface — the `/console` command set:**

  | Cmd | Alias | Syntax | Purpose |
  |---|---|---|---|
  | `new` | `n` | `n MpqFile [MaxFileCount]` | Create a new MPQ (default cap `0x1000`). Converts file in place if it exists. |
  | `open` | `o` | `o MpqFile` | Open an existing archive. |
  | `openpatch` | `op` | `op MpqFile` | Open a patch archive. |
  | `add` | `a` | `a MpqFile SourceFile [TargetName] [/wav] [/c] [/auto] [/r]` | Add file(s); `/r` = recurse, `/auto` = auto compression. |
  | `extract` | `e` | `e MpqFile [Mask] [TargetPath]` | Extract files. |
  | `rename` | `r` | `r MpqFile OldName NewName` | Rename internal file. |
  | `move` | `m` | — | Move internal file. |
  | `delete` | `d` | `d MpqFile FileName` | Remove internal file. |
  | `flush` | `f` | `f MpqFile` | **Commit pending writes** (must call before close). |
  | `compact` | — | `compact MpqFile` | Reclaim free space. |
  | `htsize` | `t` | — | Resize hash table. |
  | `list` | `l` | `l MpqFile [Mask]` | List contents. |
  | `mksvf` | — | — | Make strong-signature/verify file. |
  | `close` | `c` | `c MpqFile` | Close archive. |
  | `script` | `s` | `s ScriptFile` | **Run a batch of these commands from a file** — our primary entry point. |
  | `chdir` | `cd` | — | Change working dir. |
  | `exit` / `quit` | `x` / `q` | — | Leave console. |
  | `help` | `h` | — | Print command list. |

  The console also accepts plain Windows shell commands (e.g. `md`). A `.txt` of these commands fed via `script` makes the whole pack reproducible.

- **Decision: (A) SHELL OUT** for one-click "Build patch MPQ", with **(B) StormLib-backed reimplementation** as the strategic target (see §1b).
- **Justification:** The `/console` script mode is exactly the automation hook we need — AzerothForge generates a script file (`new patch-W.MPQ` → `add … /r` → `flush` → `exit`), then runs `MPQEditor.exe /console /script build.txt`. No parsing of stdout required; the artifact is the MPQ on disk. `tools.js` already detects `mpqeditor.exe`. This is the fastest path to value. Long-term we want zero GUI-tool dependency, which §1b delivers.

### 1b. StormLib — native MPQ read/write library

- **What:** Ladislav Zezula's C++ library that *is* the engine under MPQ Editor (and WoW itself's lineage of MPQ tooling). Read/write MPQ, all compressions, listfile/attributes, encryption.
- **Source:** https://github.com/ladislav-zezula/StormLib
- **Invocation:** **C/C++ library.** Build via CMake (`cmake -G "Visual Studio 17 2022" -B build -D BUILD_SHARED_LIBS=ON`). Core API: `SFileCreateArchive` / `SFileOpenArchive` / `SFileAddFileEx` / `SFileExtractFile` / `SFileFlushArchive` / `SFileCloseArchive`.
- **Automation surface:** Full programmatic API. Wrappers exist: **stormlibsharp** (C#, https://github.com/robpaveza/stormlibsharp), **JStormLib** (Java). For our Electron/Node app the clean route is a **Node N-API native addon** wrapping `StormLib.dll`, or shipping a tiny CLI shim we build over StormLib and shell out to deterministically.
- **Decision: (B) REIMPLEMENT (via StormLib binding)** as the production "MPQ Pack" engine; keep §1 shell-out as the zero-dependency fallback.
- **Justification:** MPQ packing is the single most-used operation in the whole pipeline (every test cycle re-packs the patch). Owning it natively removes the GUI-tool dependency, lets us pack in-process with progress bars, and avoids spawning `MPQEditor.exe`. StormLib is battle-tested and MIT-ish licensed; reimplementing MPQ crypto/compression from scratch would be reckless, so we *bind*, not rewrite. This is the one place where "reimplement" really means "embed the canonical library."

---

## 2. wow.export (Kruithne) — asset extraction & conversion

- **What:** The premier extraction toolkit — pulls **M2 / WMO / BLP / DBC / textures** out of MPQs (and retail CASC), with a full 3D preview and export to **OBJ / glTF / PNG**. Produces the JSON+OBJ that the WoWbject Blender importer consumes.
- **Source:** https://github.com/Kruithne/wow.export · site https://www.kruithne.net/wow.export
- **Invocation:** **GUI (NW.js/Node app).** Built with `bun install && bun ./build.js`. Supports drag-drop of local M2/BLP. **No first-class documented public CLI** for batch export; it is an interactive app.
- **Automation surface:** Limited/none officially. It *is* a Node app, so its internal modules (BLP decoder, M2/WMO readers, listfile handling) are JS we could vendor, but there is no supported headless mode.
- **Decision: (C) LAUNCH AS HELPER** for full asset rips; **(B) REIMPLEMENT** the narrow, high-traffic parts (BLP decode, DBC read) using libraries we already need elsewhere.
- **Justification:** Rebuilding the entire CASC/MPQ-aware extractor with 3D preview is out of scope and pointless when wow.export exists and is maintained. For the common case — "I need this one texture/model out of the client" — we launch wow.export, let the user export into the project's working dir, and pick the result up via a watched folder. Meanwhile the *specific* conversions our pipeline repeats (BLP↔PNG, DBC read/write) we own natively (§4, §3) so the inner loop never needs wow.export.

---

## 3. WDBX Editor (WowDevTools) — DBC editing

- **What:** Community editor for all of Blizzard's client DB files: **DBC / DB2 / WDB / ADB / DBCache**, all header-flag variants. CRUD on rows, definition-driven column interpretation. For 3.3.5a we care almost exclusively about **`.dbc`** in `DBFilesClient/`.
- **Source:** https://github.com/WowDevTools/WDBXEditor (.NET Framework 4.6.1).
- **Invocation:** **GUI**, *plus* documented **command-line arguments** intended for batch scripting ("can be utilized with batch scripts… integration into other systems"). It can **export to CSV / JSON / SQL** and import back. (Exact flag spellings vary by build; treat the CLI as: load a DBC, export/import CSV-or-SQL, save — verify against the installed build's `--help`.)
- **Automation surface:** Export/import **CSV / JSON / SQL**; CLI args for headless batch conversion; definition files (`*.xml`) drive the schema.
- **Decision: (B) REIMPLEMENT** native DBC read/write for the WotLK DBCs we touch; keep WDBX as **(C) helper** for exotic/edge DBCs.
- **Justification:** 3.3.5a DBCs are a *trivial, fully-documented* binary format — fixed-width records, a string block, a header (`WDBC` magic, record count, field count, record size, string-block size). The schemas are static and well-known (wowdev.wiki). The app already has `app/lib/dbc.js`. Owning DBC read/write natively gives us an in-window grid editor with no .NET dependency, live validation, and direct cross-linking to SQL/Blender panels — far better UX than shelling to a GUI. We reserve WDBX (launch-as-helper, or its CSV/SQL CLI as a fallback A-path) for rare DBCs whose schema we haven't bundled yet.

---

## 4. BLP converters — texture format bridge

- **What:** Convert Blizzard's **BLP** texture format ↔ **PNG/TGA**. BLP1 (JPEG/uncompressed) and BLP2 (palettized, DXT1/3/5, uncompressed). This is the most-repeated asset op in skinning/retexture work.
- **Sources / surfaces:**

  | Tool | Repo | Surface | Notes |
  |---|---|---|---|
  | **BLPConverter (Kanma/Kanli)** | https://github.com/Kanma/BLPConverter | **CLI** | `BLPConverter [opts] <file.blp>`; `-i/--infos`, `-o/--dest <dir>`, `-f/--format png\|tga`, `-m/--miplevel N`. BLP→PNG/TGA only. MIT. |
  | **BLP2PNG (wotlk-cloud)** | https://github.com/wotlk-cloud/BLP2PNG | **Drag-drop + CLI** | **Bidirectional** BLP↔PNG with full alpha; also TGA→PNG. Best fit for AddOn-style round-trips. |
  | **blpconvert (mitjafelicijan)** | https://github.com/mitjafelicijan/blpconvert | CLI | DXT1/3/5 → PNG. |
  | **@pinta365/blp** | https://github.com/Pinta365/blp | **TypeScript library** | Read/parse/convert BLP2, palettized, DXT, uncompressed. |
  | **python-blp / BLPNG / TGA2BLP** | various GitHub | library / batch CLI | Python + batch fallbacks. |

- **Decision: (B) REIMPLEMENT in-process** using a JS/TS BLP codec (**@pinta365/blp** as the base, or our own port), with **(A) shell out to BLP2PNG** as a fallback for the PNG→BLP write path if our native encoder lags.
- **Justification:** This is the single highest-frequency, lowest-effort conversion in the whole kit, and it sits dead-center in the texture inner loop (export BLP → edit PNG → import BLP → repack MPQ). A TypeScript BLP library runs *inside* our Electron renderer with zero external binary, instant preview, batch folder conversion, and no temp-file shuffling. DXT decode/encode is well-understood. We keep BLP2PNG's CLI on standby (A) because writing correct DXT *encoders* with good quality is the hardest half; if native encode quality is insufficient we shell out for the write direction only. `tools.js` already detects `blpconverter.exe` / `blp2png` for the fallback.

---

## 5. Blender + WoW addons — the model bridge (CRITICAL)

### Tools

| Component | Repo | Role |
|---|---|---|
| **Blender** | blender.org | Host DCC app; the only sane place to edit M2/WMO geometry. |
| **WoW Blender Studio** (Skarn) | https://gitlab.com/skarnproject/blender-wow-studio | Full WoW dev env addon — import/export **WMO / M2 / ADT**. Successor to WoWDevTools' Blender scripts. |
| **WoWbject Importer** (ThatAsherGuy) | https://github.com/ThatAsherGuy/WoWbjectImporter | **Importer** built around wow.export output — reads its JSON + OBJ, and raw M2/WMO. GPL. (Import-leaning.) |
| **Blender WMO scripts** (WowDevTools) | https://github.com/WowDevTools/Blender-WMO-import-export-scripts | Classic WMO import/export. |
| **blender-m2i-scripts** (LunNova fork) | https://github.com/LunNova/blender-m2i-scripts | Blender 3.x-compatible M2I import/export (pairs with M2Mod, §6). |

### Blender headless automation surface (the foundation of the bridge)

Blender is fully scriptable headless:

```
blender --background --python bridge.py -- <our args>
```

- `--background` (`-b`): no GUI, no window.
- `--python <file>`: run a Python script in Blender's interpreter (has full `bpy`).
- `--python-expr "<code>"`: inline.
- Everything after a bare `--` is *ignored by Blender* and handed to our script. In the script:
  ```python
  import sys
  argv = sys.argv[sys.argv.index("--") + 1:]   # ["import", "C:/proj/.../model.m2i", ...]
  ```
- Args execute in order; load a `.blend`, run ops, save, exit — all from the CLI.

`tools.js` already detects `blender.exe` and scans `C:/Program Files/Blender Foundation`.

### Decision: (C) LAUNCH AS HELPER, orchestrated by an AzerothForge "Blender bridge"

We never reimplement Blender. We **own the round-trip**: a bundled bridge Python script + the user's chosen WoW addon, driven so that **"Edit model in Blender"** is one click.

### The Blender bridge — design

**Detect:**
1. Use `tools.js` Blender path (config-explicit wins, else scan).
2. Run `blender --background --version` to capture version (addon API compat).
3. Probe for an installed WoW addon by running a tiny headless script that checks `addon_utils.modules()` for `blender-wow-studio` / WoWbject / m2i; if absent, offer to install our bundled copy into the user's Blender `scripts/addons` (or enable it per-invocation via `addon_utils.enable(...)`).

**Round-trip — "Edit model in Blender":**

```
                          AzerothForge (Electron)
                                   │
  user clicks "Edit model in Blender" on  Creature\Foo\Foo.m2
                                   │
   1. Ensure an editable interchange exists:
        • Preferred WotLK path: M2Mod  Foo.m2 -> Foo.m2i      (§6, shell out)
        • Or wow.export-style:  Foo.m2 -> Foo.obj + Foo.json  (§2, helper)
                                   │
   2. Spawn:
        blender --background --python  forge_bridge.py  --  \
              --op import  --in  "<work>/Foo.m2i"  --addon m2i  \
              --blend "<work>/Foo.blend"
        (forge_bridge.py: enable addon, call its import operator, save .blend, exit)
                                   │
   3. Spawn GUI for the human:
        blender  "<work>/Foo.blend"  --python forge_bridge.py -- --op watch
        (bridge registers a save-handler / "Export to Forge" panel button)
                                   │
   4. User edits, clicks "Export to Forge" (or just saves):
        bridge runs the addon's EXPORT operator -> "<work>/Foo.edited.m2i"
        and writes "<work>/Foo.done.json"  (status sentinel)
                                   │
   5. AzerothForge watches <work> (chokidar). On Foo.done.json:
        • M2Mod  Foo.edited.m2i + base Foo.m2  ->  new Foo.m2 (+ .skin)  (§6)
        • drop result into the patch staging tree
        • notify panel: "Foo.m2 updated — ready to pack"
```

**Why this shape:**
- **Headless import step (2)** guarantees a clean `.blend` even if the addon's GUI import has quirks; it's reproducible and testable.
- **GUI step (3)** is where the human actually sculpts — non-negotiably interactive, so we hand it off rather than rebuild a viewport.
- **Sentinel file (`*.done.json`) + folder watch** is a robust IPC that survives Blender exit codes and works regardless of which addon is used.
- **Addon-agnostic:** `--addon m2i|wbs|wowbject` selects which operators `forge_bridge.py` calls, so the same UX works for WoW Blender Studio (M2 native) or the M2Mod/M2I path.

**Args passing:** always after `--`; the bridge parses `sys.argv` as above. We pass absolute paths only (matches the project's absolute-path rule).

### Justification (Decision = C)
A native M2/WMO modeling viewport is *years* of work and would compete with Blender on its home turf. The leverage is entirely in **removing the manual file-shuffling and addon-juggling** that makes this pipeline painful today. By owning detection + headless import + GUI handoff + watched export + M2 reassembly, AzerothForge turns a 12-step manual chore into one button — without reimplementing a single polygon tool.

---

## 6. M2Mod / M2I — M2 ↔ interchange converter

- **What:** Reinterprets Blizzard **`.M2` + `.skin`** into editable **`.m2i`** files (Blender-importable via the m2i scripts), and rebuilds a new `.m2` from an edited `.m2i` **using the original as a base** (preserving animations/attachments the editor doesn't touch). The canonical WotLK model-editing bridge.
- **Source:** https://github.com/M2Mod/m2mod (+ forks: coolzoom, masterking32). Blender side: https://github.com/LunNova/blender-m2i-scripts (Blender 3.x). Needs a `listfile.csv` in `M2Mod/mappings`.
- **Invocation:** **CLI / console tool** (Windows). Two operations: `M2 → M2I` (export) and `M2I + base M2 → M2` (import/rebuild).
- **Automation surface:** Command-line driven — perfect for chaining inside the Blender bridge (steps 1 and 5 above).
- **Decision: (A) SHELL OUT.**
- **Justification:** M2Mod encodes deep, fiddly knowledge of the M2 chunk layout, skin profiles, and bone/animation preservation that we have zero reason to re-derive. Its CLI is exactly the headless converter the bridge needs. We shell out, pointing it at the project listfile, and treat its output files as the contract. (Add it to `tools.js` patterns alongside the others.)

---

## 7. Noggit (Red / 3.3.5 builds) — terrain & world editor

- **What:** The premier **ADT/world terrain editor** for 3.3.5a — sculpt heightmaps, paint textures, place doodads/WMOs, edit water/holes. Noggit Red adds undo/redo + gizmos over "Noggit Green."
- **Source:** https://github.com/wowdev/noggit3 · forks tswow/noggit3, AyaseCore/Noggit3. Built with CMake + Qt 5.9. Has **Lua (5.1) scripting** internally.
- **Invocation:** **GUI only** (Qt desktop app). It edits the client's map data directly; no batch/headless mode for terrain editing.
- **Automation surface:** Internal Lua scripting *inside* Noggit (for brushes/tools), not an external automation API we can drive.
- **Decision: (C) LAUNCH AS HELPER.**
- **Justification:** Terrain editing is an inherently interactive 3D task; reimplementing a Noggit-class editor is the single largest possible undertaking in WoW tooling and squarely out of scope. AzerothForge's role is **project glue**: point Noggit at the right working maps, ensure the edited ADTs land in the patch staging tree, and (optionally) help generate the matching server-side `map`/`vmap`/`mmap` extracts after. We launch it with the project's map dir and watch the output folder; we do not try to script its viewport.

---

## 8. Keira3 — AzerothCore web DB editor

- **What:** AzerothCore's **official DB editor** — a no-SQL-required UI over the `world` DB (creatures, quests, loot, gossip, etc.) that *generates the SQL for you*.
- **Source:** https://github.com/azerothcore/Keira3 — **TypeScript + Electron + Angular + Bootstrap** (also runs as a web app).
- **Invocation:** Standalone **Electron/web app**; connects directly to the MySQL `world` DB.
- **Automation surface:** None as an integration target — it's an end-user app, not a library. Its *value to us* is its column-aware editing model, which we can mirror.
- **Decision: (B) REIMPLEMENT a native DB panel** with `mysql2`; **(C) launch Keira3** as an optional external editor for users who already love it.
- **Justification:** AzerothForge already ships `mysql2` and DB config (`forge.config.json` → `db.{auth,characters,world}`). A native DB panel lets us do what Keira3 *can't*: cross-link a DBC row to its `creature_template`, to the M2 it uses, to the Eluna script that spawns it — the whole point of a unified kit. Embedding another Electron app inside ours is awkward and redundant. We reimplement the high-value editors (creature/item/quest templates) natively, generating the same SQL-diff output, and leave a "Open in Keira3" escape hatch. We do **not** try to clone all of Keira3 day one — see priorities (§ Build priority).

---

## 9. Eluna (mod-eluna / ALE) — server Lua scripting

- **What:** Lua engine embedded in the core; scripts gameplay (events, custom NPCs, gossip, commands) without recompiling C++. Supports MaNGOS/CMaNGOS/TrinityCore/AzerothCore.
- **Source:** https://github.com/ElunaLuaEngine · AzerothCore module: **mod-eluna** (community forks) and the newer **ALE** https://github.com/azerothcore/mod-ale (AzerothCore-specific; **not** script-compatible with classic Eluna — important: we must know which the user runs and surface the right API docs at https://www.azerothcore.org/eluna/).
- **Invocation:** Not a tool we invoke — it's a **server-side runtime**. Scripts live in the core's `lua_scripts/` dir and are loaded by `worldserver`; `reload eluna` (console/SOAP) hot-reloads them.
- **Automation surface:** The integration is **authoring + deploy + reload**, not wrapping a binary.
- **Decision: (B) provide editor + deploy natively** (no wrapper around any binary).
- **Justification:** There is no external tool to wrap. AzerothForge gives a Lua editor (syntax highlight, Eluna-vs-ALE API completion based on detected engine), writes the file into the server's `lua_scripts/`, and triggers a hot-reload via the SOAP `reload eluna` command (§10). This is pure native feature work, tightly coupled to the DB and SOAP panels.

---

## 10. AzerothCore & TrinityCore — the server cores

- **What:** The two mainstream 3.3.5a emulator cores. Each exposes **three MySQL databases** (`auth`, `characters`, `world`), a **worldserver console**, and an optional **SOAP** remote-command interface.
- **Sources:** AzerothCore https://github.com/azerothcore/azerothcore-wotlk · TrinityCore https://github.com/TrinityCore/TrinityCore (3.3.5 branch).
- **Invocation surfaces:**
  - **MySQL** (port 3306): direct SQL against the 3 DBs. *Our world-content read/write path.*
  - **Worldserver console:** GM commands typed at the server window (`reload …`, `server info`, `account create`, etc.).
  - **SOAP** (default `http://127.0.0.1:7878`): a single operation **`executeCommand`** that runs **any GM command** remotely. Auth via HTTP Basic (base64 user:pass), body is a SOAP envelope:
    ```xml
    <SOAP-ENV:Envelope xmlns:ns1="urn:AC">
      <SOAP-ENV:Body>
        <ns1:executeCommand>
          <command>reload eluna</command>
        </ns1:executeCommand>
      </SOAP-ENV:Body>
    </SOAP-ENV:Envelope>
    ```
    Refs: [TrinityCore SOAP](https://trinitycore.info/how-to/SOAP), [AzerothCore remote-access](https://www.azerothcore.org/wiki/remote-access), [gm-commands](https://www.azerothcore.org/wiki/gm-commands). SDK precedent: `acore-soap-remote`.
- **Automation surface:** SQL (rich), SOAP `executeCommand` (any GM command, incl. `reload`, `gobject add`, `npc add`, `account set gmlevel`), worldserver stdin.
- **Decision: (B) talk to them natively** — `mysql2` for the DBs, an HTTP client for SOAP. Optionally spawn/attach to `worldserver` for console capture **(A, light)**.
- **Justification:** These are the destination of the whole pipeline; there's nothing to "wrap," only protocols to speak. The app already carries `db` and `soap` config blocks. Native SOAP gives us one-click "apply & reload" (push SQL, then `executeCommand: reload <table>`), and the DB connection powers both the DB panel (§8) and the Eluna deploy (§9). Optionally we tail the worldserver console for error feedback; that's a low-effort (A) child-process attach, not a dependency.

---

## Integration matrix (summary)

| Tool | What it does | Surface | Decision | Owning panel |
|---|---|---|---|---|
| **MPQ Editor** (Zezula) | Pack `patch-*.MPQ` | GUI + `/console` script | **A** shell out (now) | Build/Pack |
| **StormLib** | MPQ read/write engine | C++ lib | **B** embed (target) | Build/Pack |
| **wow.export** | Rip M2/WMO/BLP/DBC from client | GUI | **C** helper | Assets/Extract |
| **WDBX Editor** | Edit DBC/DB2 | GUI + CLI (CSV/SQL) | **B** native DBC + C fallback | DBC |
| **BLP converters** | BLP↔PNG/TGA | CLI / TS lib | **B** native + A fallback | Textures |
| **Blender + WoW addons** | Edit M2/WMO/ADT geometry | GUI + `-b --python` | **C** helper (bridge) | Models / Blender bridge |
| **M2Mod / M2I** | M2↔M2I for Blender | CLI | **A** shell out | Models (bridge step) |
| **Noggit** | ADT terrain/world editor | GUI only | **C** helper | World/Terrain |
| **Keira3** | AzerothCore DB editor | Electron/web app | **B** native panel + C launch | Database |
| **Eluna / ALE** | Server Lua scripting | server runtime | **B** editor+deploy | Scripts |
| **AzerothCore / TrinityCore** | The cores (3 DBs + SOAP) | MySQL + SOAP + console | **B** native protocols | Database / Deploy |

---

## The unified pipeline

How a modder goes from *idea* to *running on client + server*, and which AzerothForge panel owns each hop:

```
            ┌─────────────────────────────────────────────────────────────────────┐
            │  IDEA  ("a new flaming-sword NPC vendor")                            │
            └─────────────────────────────────────────────────────────────────────┘
                                          │
            ┌─────────────────────────────▼───────────────────────────────────────┐
   ASSETS   │  EXTRACT base art from client                                        │
            │   wow.export (C, helper)  →  Foo.m2 / Foo.blp  into <project>/work    │ ── Assets/Extract
            └─────────────────────────────┬───────────────────────────────────────┘
                                          │
            ┌──────────────────┬──────────┴───────────┬──────────────────────────┐
  TEXTURES  │  BLP → PNG       │  MODELS  M2 → M2I      │                          │
            │  native codec(B) │  M2Mod (A)             │                          │
            │  edit PNG        │  Blender bridge (C):   │                          │ ── Textures / Models
            │  PNG → BLP (B/A) │   -b --python import   │                          │
            │                  │   GUI edit → export    │                          │
            │                  │   M2I + base → M2 (A)  │                          │
            └──────────────────┴──────────┬───────────┘                          │
                                          │                                       │
            ┌─────────────────────────────▼───────────────────────────────────────┐
   DBC      │  Add/point DBC rows (DisplayInfo, Item, SpellVisual …)               │ ── DBC (native, B)
            │  native WDBC read/write; IDs from config.customIdBase (700000+)      │
            └─────────────────────────────┬───────────────────────────────────────┘
                                          │
            ┌─────────────────────────────▼───────────────────────────────────────┐
   SQL      │  world DB rows: creature_template, npc_vendor, loot, gossip …        │ ── Database (mysql2, B)
            │  native column-aware editors (Keira3-class) → SQL diff               │
            └─────────────────────────────┬───────────────────────────────────────┘
                                          │
            ┌─────────────────────────────▼───────────────────────────────────────┐
   LUA      │  Eluna/ALE script (vendor behavior, events)                          │ ── Scripts (B)
            │  write into core lua_scripts/                                        │
            └─────────────────────────────┬───────────────────────────────────────┘
                                          │
            ┌───────────────┬─────────────┴──────────────┬───────────────────────┐
            ▼ CLIENT SIDE                                 ▼ SERVER SIDE
   ┌───────────────────────────────┐         ┌─────────────────────────────────────┐
   │ BUILD patch-W.MPQ             │         │ DEPLOY to core                       │
   │  stage M2/BLP/DBC →           │         │  • apply SQL via mysql2              │
   │  StormLib pack (B) /          │         │  • SOAP executeCommand:              │
   │  MPQEditor /console (A)       │         │      "reload creature_template"     │
   │  → copy to client Data/       │         │      "reload eluna"                  │
   └───────────────┬───────────────┘         └──────────────────┬──────────────────┘
                   │                                             │
                   └──────────────────────┬──────────────────────┘
                                          ▼
                          ┌───────────────────────────────┐
                          │  LIVE: log in, /reload, test   │  ── Deploy/Test panel
                          │  GM commands via SOAP          │
                          └───────────────────────────────┘
```

Panels (matching the existing Electron shell): **Assets/Extract · Textures · Models (Blender bridge) · DBC · Database · Scripts · World/Terrain · Build/Pack · Deploy/Test**, with a **Tools** panel driving `tools.js` detection and `forge.config.json` paths.

---

## Build & integration priority

Ranked for **maximum value / least effort first**. Effort is relative; "★" = build order.

### Tier 1 — High value, low effort (build first)
| ★ | Item | Why it's cheap & critical |
|---|---|---|
| 1 | **MPQ pack — shell out to MPQEditor `/console` (A)** | Every test cycle re-packs. `/console script` is a few lines; `tools.js` already finds the exe. Unblocks the whole loop instantly. |
| 2 | **BLP↔PNG native codec (B)** | TS library exists; highest-frequency asset op; no binary needed; instant in-window preview. |
| 3 | **MySQL DB panel — creature/item/quest editors (B)** | `mysql2` already a dependency; config already present. The day-to-day workhorse; Keira3-class but unified. |
| 4 | **Native DBC read/write grid (B)** | WDBC is a trivial documented format; `app/lib/dbc.js` started. Closes the asset→content gap. |
| 5 | **Scaffolds / templates (custom NPC, item, vendor) + Eluna deploy (B)** | Pure codegen + file write + SOAP reload. Turns multi-table chores into wizards. |
| 6 | **SOAP `executeCommand` client + reload buttons (B)** | One small HTTP+XML client; config already present. Enables "apply & reload" everywhere. |

### Tier 2 — High value, medium effort
| ★ | Item | Notes |
|---|---|---|
| 7 | **StormLib native binding for MPQ (B)** | Removes the GUI-tool dependency for the #1 operation; N-API addon or bundled CLI shim. |
| 8 | **Blender bridge — headless import + GUI handoff + watched export (C)** | High value (it's the modeling story) but real plumbing: detection, addon install, `forge_bridge.py`, file-watch IPC, M2Mod chaining. |
| 9 | **M2Mod shell-out (A)** | Small on its own; gated by #8 since it's the bridge's converter step. |
| 10 | **wow.export launch-as-helper + watched import (C)** | Folder-watch handoff; modest. |
| 11 | **PNG→BLP encode fallback to BLP2PNG (A)** | Only if native DXT encode quality is insufficient. |

### Tier 3 — High effort (later / never)
| ★ | Item | Notes |
|---|---|---|
| 12 | **Noggit launch-as-helper + map staging (C)** | Launch + output watch is cheap; the *terrain editing* stays in Noggit. Reasonable late add. |
| 13 | **Native M2/WMO viewport** | Years of work; do not build — defer to Blender/wow.export. |
| 14 | **Native Noggit-class terrain editor** | Largest possible scope; out of scope indefinitely. |
| 15 | **Full Keira3 feature parity** | Cover the common templates (Tier 1 #3); chase long-tail editors only on demand, or keep "Open in Keira3." |

**One-line strategy:** ship the **inner loop** first — *BLP convert → DBC/SQL edit → scaffold → MPQ pack → SOAP reload* (all native or trivial shell-outs, Tier 1) — then layer the **Blender model bridge** (Tier 2), and treat **3D viewports / terrain** as permanent launch-as-helper handoffs (Tier 3).

---

### Sources
- MPQ Editor / `/console`: http://www.zezula.net/en/mpq/download.html · https://www.hiveworkshop.com/threads/ladiks-mpq-editor.249562/
- StormLib: https://github.com/ladislav-zezula/StormLib · https://github.com/robpaveza/stormlibsharp
- wow.export: https://github.com/Kruithne/wow.export
- WDBX Editor: https://github.com/WowDevTools/WDBXEditor
- BLP: https://github.com/Kanma/BLPConverter · https://github.com/wotlk-cloud/BLP2PNG · https://github.com/Pinta365/blp · https://github.com/mitjafelicijan/blpconvert
- Blender CLI: https://docs.blender.org/manual/en/latest/advanced/command_line/arguments.html
- WoW Blender Studio: https://gitlab.com/skarnproject/blender-wow-studio · WoWbject: https://github.com/ThatAsherGuy/WoWbjectImporter · WMO scripts: https://github.com/WowDevTools/Blender-WMO-import-export-scripts
- M2Mod / M2I: https://github.com/M2Mod/m2mod · https://github.com/LunNova/blender-m2i-scripts
- Noggit: https://github.com/wowdev/noggit3
- Keira3: https://github.com/azerothcore/Keira3
- Eluna / ALE: https://github.com/ElunaLuaEngine · https://github.com/azerothcore/mod-ale · https://www.azerothcore.org/eluna/
- Cores / SOAP: https://github.com/azerothcore/azerothcore-wotlk · https://trinitycore.info/how-to/SOAP · https://www.azerothcore.org/wiki/remote-access · https://www.azerothcore.org/wiki/gm-commands
