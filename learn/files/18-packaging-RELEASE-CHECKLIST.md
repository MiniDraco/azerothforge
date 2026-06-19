# Release Checklist — copy this into your repo per release

> Copy this file to `releases/vX.Y-checklist.md`, fill it in, and commit it.
> It is the paper trail for exactly what shipped and how to roll it back.
> Works for both AzerothCore and TrinityCore (only the world-DB name + paths differ).

## Release info
- Release tag / content version: `clientVersion = ______`  (must match the manifest)
- Date: ____________   Author: ____________
- One-line summary: ____________________________________________

## 1. Author & source-control (BEFORE building)
- [ ] All edits live under `20-source/` (textures, models, dbc, sql, lua, client)
- [ ] `20-source/` committed to git with a clear message
- [ ] `30-build/` is gitignored (disposable output — never the source of truth)
- [ ] DBC rows that exist client-side ALSO exist in `20-source/dbc/` (double-place rule)

## 2. Build
- [ ] `build.ps1` ran clean (no red lines)
- [ ] `30-build/patch-MOD.MPQ` regenerated and copied into the launcher's `patches\Data\`
- [ ] `30-build/server-deploy/{sql,lua,dbc}` populated

## 3. Test on the DEV realm (never test on live)
- [ ] SQL applied to the DEV world DB; touched tables `.reload`ed
- [ ] Lua copied to DEV `lua_scripts\`; `.reload eluna`
- [ ] DBC copied to DEV `data\dbc\`; DEV worldserver RESTARTED
- [ ] Logged into DEV with the patch in `Data\`; new content verified in-game
- [ ] No client `#132` crash, no purple/missing textures, no console errors

## 4. Publish the CLIENT half
- [ ] BUMPED `clientVersion` in the manifest command (e.g. 1.4 -> 1.5)
- [ ] Ran `node generate-manifest.js ./patches <baseUrl> <clientVersion> <launcherVersion>`
- [ ] `manifest.json`: patch entry's `sha256` changed, `size` > 0, `url` correct
- [ ] Uploaded `manifest.json` + everything under `patches\` to the public host
- [ ] (rare) If shipping a new launcher .exe, bumped `launcherVersion` + uploaded the new exe

## 5. Deploy the SERVER half to LIVE
- [ ] SQL applied to the LIVE world DB
- [ ] Touched tables `.reload`ed in the live console
- [ ] Lua copied to live `lua_scripts\`; `.reload eluna`
- [ ] DBC copied to live `data\dbc\`; live worldserver restarted (announce first!)

## 6. Verify on LIVE
- [ ] Fresh launcher run on a clean PC pulls patch-MOD.MPQ, then Play
- [ ] Logged into LIVE; the new content is present and behaves
- [ ] Watched the live console for 5 min — no new errors

## 7. Record & roll-back plan
- [ ] Committed this filled-in checklist to git
- [ ] Have a DB backup from BEFORE the SQL ran (so you can restore)
- [ ] Noted exactly which files changed so you can revert the MPQ + re-manifest if needed
