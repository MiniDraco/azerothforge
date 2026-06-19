# AzerothForge — Architecture

A small, secure Electron app. The renderer (UI) never touches Node directly; everything goes through a
locked-down `window.forge` bridge to the main process, which owns all file/DB/process work via small,
single-purpose lib modules.

## Process model

```
┌─────────────────────────── Renderer (Chromium, sandboxed) ───────────────────────────┐
│ src/index.html  +  src/style.css  +  src/renderer.js                                  │
│   - 10 panels, switched client-side; no Node, no nodeIntegration                      │
│   - calls window.forge.* (Promises)                                                   │
└───────────────▲───────────────────────────────────────────────────────────────────┬─┘
                │  contextBridge (preload.js)  — the ONLY surface exposed             │
                │  window.forge.{config,tools,dialog,blp,dbc,db,scaffold,build,...}    │
┌───────────────┴─────────────────────────── Main (Node) ─────────────────────────────▼─┐
│ main.js  — BrowserWindow + ipcMain.handle() hub + app menu                            │
│ lib/tools.js     detect external toolchain on disk                                    │
│ lib/dbc.js       native WDBC reader (schema-aware)                                     │
│ lib/blp.js       PNG<->BLP via detected converter (child_process)                      │
│ lib/db.js        MySQL via mysql2/promise (auth/characters/world)                      │
│ lib/scaffold.js  core-aware creature/item SQL generator                                │
│ lib/build.js     runs WoW-ModKit/build.ps1, streams stdout                             │
│ lib/blender.js   detect/launch Blender; headless --python bridge                       │
│ bridge/forge_bridge.py   runs INSIDE Blender (addon probing, import/export)            │
└────────────────────────────────────────────────────────────────────────────────────┘
                │
        config/forge.config.json  (single source of truth: core, paths, tool paths, DB creds, SOAP)
```

## Security
- `contextIsolation: true`, `nodeIntegration: false`. The renderer has no `require`, no `fs`.
- `preload.js` exposes a **fixed, minimal** API via `contextBridge`. Each method maps to one `ipcRenderer.invoke`.
- All privileged work (fs, child_process, mysql) happens in main, behind `ipcMain.handle`.

## IPC map (channel → handler → lib)

| Channel | Does | Lib |
|---|---|---|
| `config:get` / `config:save` | read/write `forge.config.json` | — |
| `tools:detect` | scan disk for the toolchain | tools.js |
| `tool:launch` | open an external tool | shell |
| `dialog:open` / `dialog:save` | native file pickers | electron dialog |
| `blp:convert` | PNG⇄BLP | blp.js |
| `dbc:read` / `dbc:schemas` | parse a `.dbc` | dbc.js |
| `db:test` / `db:query` / `db:creatures` / `db:items` | MySQL | db.js |
| `scaffold:generate` | creature/item SQL | scaffold.js |
| `build:run` (+ `build:data` events) | run build.ps1, stream log | build.js |
| `blender:info` / `blender:launch` | Blender bridge | blender.js |
| `project:tree` / `file:read` / `file:write` | project files | fs |

## Config
`config/forge.config.json` — `core` (AC/TC), `projectRoot`, `gameDir`, `tools.*` (explicit paths win over
detection), `toolSearchDirs`, `db` (host/port/user/password/databases), `soap`, `customIdBase`. The Tools
panel edits and saves this; everything else reads it fresh per call so changes apply immediately.

## Extending
- **New native format reader/writer:** add a module under `lib/`, an `ipcMain.handle`, and a `forge.*`
  method in preload. Build it from the spec in `FORMATS.md`.
- **New panel:** add a `<section data-panel="x">` + a rail button in `index.html`, and its wiring in
  `renderer.js`. Panels are pure client-side show/hide.
- **DBC schemas:** extend `SCHEMAS` in `lib/dbc.js` (authoritative column orders come from `FORMATS.md`).

## Why Electron (not WPF/Qt)
The job is orchestration + a rich UI + shelling to native tools + MySQL + (eventually) a WebGL 3D viewport.
Electron does all of that with one codebase and matches the existing Cheeky Launcher stack, so tooling and
packaging (electron-builder) are already known. Native MPQ/BLP/M2 work happens in Node `lib/` modules (or a
future native addon), not in the browser layer.
