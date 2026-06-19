# ⚒ AzerothForge

**The all-in-one mod dev kit for WoW 3.3.5a (WotLK) private servers.** One desktop window for the entire
modding pipeline — textures, DBC, the live database, Lua/SQL scripting, packaging, and Blender — instead of
juggling a dozen separate tools. Think **GtkRadiant for WoW server modding**. Core-agnostic: works with
**AzerothCore** and **TrinityCore**.

> Built on the knowledge in the [WoW ModKit course](../WoW-ModKit/course): AzerothForge is the *tool* that
> course teaches you to use by hand. It wraps or natively replaces the fragmented 3.3.5a toolchain.

---

## Why it exists

3.3.5a modding today means bouncing between Ladik's MPQ Editor, wow.export, WDBX Editor, a BLP converter,
Blender + addons, Keira3, a SQL client, and the worldserver console — each with its own quirks. AzerothForge
puts every stage behind one consistent UI and a single config, and automates the glue (DisplayID chains,
client+server DBC shipping, pack-and-deploy).

## The pipeline → which panel owns each stage

```
 idea ─► ASSETS ─► TEXTURES ─► DBC ─► DATABASE ─► SCRIPTS ─► BUILD ─► deploy
         (browse)  (PNG⇄BLP)  (.dbc) (creature/  (Eluna/   (pack    (client + server)
                                     item edit)   SQL)      MPQ)
```

## Panels (v0.1)

| Panel | What it does | Status |
|---|---|---|
| **Dashboard** | Project + detected toolchain at a glance, quick actions | ✅ wired |
| **Assets** | Browse the project tree; click a file to open it in the right panel | ✅ wired |
| **Textures** | PNG ⇄ BLP conversion via the detected converter | ✅ wired |
| **DBC** | Read any `.dbc` (schema-aware for known tables, raw otherwise) | ✅ read; ✏️ write = roadmap |
| **Database** | Live MySQL: search/edit `creature_template` & `item_template`, run raw SQL | ✅ wired (needs `npm install`) |
| **Scripts** | Eluna Lua & SQL editor with snippets; open/save project files | ✅ wired |
| **Scaffold** | Form → ready-to-apply creature/item SQL (core-aware), written to `20-source/sql/` | ✅ wired |
| **Build** | Runs the ModKit `build.ps1` (pack `patch-MOD.MPQ` + stage server files), live log | ✅ wired |
| **3D Viewport** | Model preview + "Open in Blender / wow.export" | 🧩 stub + bridge; native render = roadmap |
| **Tools** | Detected tools (launch), paths, DB credentials | ✅ wired |

## Install & run

```bash
cd AzerothForge/app
npm install        # Electron + mysql2
npm start
```

First launch: open **Tools**, set your **project root**, **game dir**, and **DB credentials**, then
**Save**. Hit **Re-detect tools** on the Dashboard. (Defaults already point at the WoW-ModKit project and
the local game folder.)

To get the external tools AzerothForge wraps, run the ModKit installer once:
`powershell -File ..\WoW-ModKit\install-toolkit.ps1` (fetches MPQ Editor, wow.export, WDBX, a BLP converter).

## Folder layout

```
AzerothForge/
├── README.md
├── ROADMAP.md
├── config/forge.config.json     ← paths, core, DB creds (edit or use the Tools panel)
├── docs/
│   ├── FORMATS.md               ← reverse-engineered file formats (MPQ/BLP/DBC/M2/WMO/ADT)
│   ├── TOOL-INTEGRATION.md      ← how each external tool is wrapped/replaced + the Blender bridge
│   └── ARCHITECTURE.md          ← Electron process model, IPC map, lib modules
└── app/
    ├── main.js                  ← Electron main: window + IPC hub
    ├── preload.js               ← safe contextBridge API (window.forge)
    ├── bridge/forge_bridge.py   ← Blender <-> Forge bridge script (--python)
    ├── lib/                     ← tools, dbc, blp, db, scaffold, build, blender
    └── src/                     ← index.html, style.css, renderer.js (the UI)
```

## Reverse-engineering

`docs/FORMATS.md` documents the on-disk binary layouts (so the app can read/write them natively over time)
and `docs/TOOL-INTEGRATION.md` records each tool's automation surface and whether AzerothForge should shell
out to it, reimplement it, or launch it as a helper. The DBC reader in `app/lib/dbc.js` is the first native
implementation built from that research.

## Relationship to the other Cheeky projects
- **WoW ModKit / course** — the knowledge base; AzerothForge automates what it teaches.
- **build.ps1** (in WoW-ModKit) — the Build panel drives it.
- **Cheeky Launcher** — `build.ps1` already stages the patch into the launcher's `patches/Data`, so content
  forged here ships to players.

MIT licensed.
