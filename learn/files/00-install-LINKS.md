# ModKit Tool Links & Notes

Every tool referenced by the course, with where to get it and a one-line note.
The one-click installer (`install-toolkit.ps1`) fetches most of these; the rest are manual.

## System apps (installed by winget)
| Tool | Link | Note |
|---|---|---|
| Git | https://git-scm.com/ | clone the server core + modules; version your mod |
| VS Code | https://code.visualstudio.com/ | edit Lua / SQL / .conf; great extensions |
| Blender | https://www.blender.org/ | model + texture authoring (4.x recommended) |
| HeidiSQL | https://www.heidisql.com/ | fast Windows GUI for the MySQL world/auth/char DBs |
| Node.js (LTS) | https://nodejs.org/ | runtime needed to build/run Keira3 |
| Docker Desktop | https://www.docker.com/products/docker-desktop/ | run a dev realm in containers (easiest path) |

## Portable tools (downloaded into 00-tools\)
| Tool | Link | Note |
|---|---|---|
| Ladik's MPQ Editor | http://www.zezula.net/en/mpq/download.html | open/extract/repack client patch-*.MPQ archives |
| listfiles (MPQ) | http://www.zezula.net/download/listfiles.zip | filename list so MPQ Editor shows real paths |
| wow.export | https://github.com/Kruithne/wow.export | extract WoW models/textures/maps -> OBJ/PNG/BLP |
| WDBX Editor | https://github.com/WowDevTools/WDBXEditor | open/edit client .dbc files (DisplayID layer) |
| BLP2PNG / BLPConverter | https://github.com/wotlk-cloud/BLP2PNG | convert BLP <-> PNG in the build pipeline |

## Manual installs (account / GUI / add-on)
| Tool | Link | Note |
|---|---|---|
| WoWbject Importer | https://github.com/ThatAsherGuy/WoWbjectImporter | Blender add-on: import wow.export OBJ/M2 cleanly |
| WoW Blender Studio | https://gitlab.com/skarnproject/blender-wow-studio | Blender add-on: full M2/WMO import+export workflow |
| M2Mod | https://github.com/M2Mod/m2mod | convert/edit WotLK .m2 models (re-rig, port models) |
| Keira3 | https://github.com/azerothcore/Keira3 | web DB editor for AzerothCore + TrinityCore world DB |

## Cores & references
| Resource | Link | Note |
|---|---|---|
| AzerothCore | https://www.azerothcore.org/ | beginner-friendly 3.3.5 core + module ecosystem |
| TrinityCore (3.3.5 branch) | https://github.com/TrinityCore/TrinityCore/tree/3.3.5 | the upstream core AC forked from |
| WoTLK Modding Wiki | https://wotlkdev.github.io/wiki/ | community reference for file formats + techniques |
| AzerothCore Wiki | https://www.azerothcore.org/wiki/ | install, modules, DB structure docs |
