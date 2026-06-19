# AzerothForge — Roadmap

Goal: grow from "unified front-end that orchestrates the existing tools" into "native, self-contained WoW
3.3.5a IDE" — without ever blocking the user on a missing external tool.

## ✅ v0.1 — Foundation (done)
The single-window shell + the high-value / low-effort integrations:
- Electron app (secure: contextIsolation, no nodeIntegration), 10-panel GtkRadiant-style layout.
- **Tool auto-detection** (scans ModKit `00-tools`, the game `_HD-Tools`, Program Files).
- **Textures:** PNG⇄BLP by shelling out to the detected converter.
- **Database:** live MySQL via `mysql2` — search/edit creatures & items, run raw SQL (native Keira3).
- **Scaffold:** core-aware creature/item SQL generator → `20-source/sql/`.
- **Scripts:** Lua/SQL editor + snippets, open/save project files.
- **Build:** runs `build.ps1`, streams the log.
- **DBC reader:** native WDBC parser (schema-aware for the common tables).
- **Blender bridge:** detect + launch Blender, `--python` bridge script with addon probing.
- Reverse-engineering docs: `FORMATS.md`, `TOOL-INTEGRATION.md`.

## v0.2 — Editing & safety
- **DBC write-back** (edit cells → save a valid WDBC, rebuilding the string block) + CSV import/export.
- **DB row editor** (inline edit + UPDATE/INSERT with a confirm + generated SQL preview; never touch live without a dry-run).
- **SOAP console** (`executeCommand`) — run `.reload`, `.npc add`, `.additem` from the app after applying SQL.
- **Engine awareness:** detect AzerothCore vs TrinityCore vs the AC **ALE** (`mod-ale`) Lua module and surface the correct scripting API (Eluna vs ALE are *not* script-compatible — see TOOL-INTEGRATION.md).
- BLP: native decode (BLP→PNG) for in-app thumbnails without an external tool.

## v0.3 — Native MPQ + asset preview
- **Native MPQ** read/write (StormLib binding or a JS implementation) → browse/extract/pack without MPQ Editor.
- **Texture preview** (BLP thumbnails inline in the Assets browser).
- **DBC relationship view** — follow DisplayID chains (creature_template → CreatureDisplayInfo → CreatureModelData → .m2) as clickable links across panels.

## v0.4 — 3D viewport
- **M2 loader + renderer** in the viewport (three.js): static mesh + textures from the parsed M2/.skin/BLP.
- **WMO** geometry preview.
- "Edit model in Blender" round-trip fully wired through the bridge (bind the real import/export operators of the chosen addon).

## v0.5 — World & polish
- **ADT/terrain preview** (read-only minimap-style), launch Noggit for edits.
- **Project templates / wizards** (new quest chain, new dungeon boss) building on the scaffold engine.
- One-click **package + push to the Cheeky Launcher** manifest.
- Cross-platform packaging (electron-builder portable .exe), auto-update.

## Guiding principles
1. **Never a dead end:** if a native feature isn't built yet, launch the proven external tool as a helper.
2. **Dry-run before live:** anything that writes to a DB/DBC/MPQ shows the exact change first.
3. **Core-agnostic:** every feature accounts for AzerothCore *and* TrinityCore differences.
4. **The course is the spec:** behavior matches what `WoW-ModKit/course` teaches.
