# =============================================================================
# 18-packaging-worked-example.ps1
# A COMPLETE worked release, start to finish: ship one custom sword that has a
# new icon (client BLP), a new world-model display (client model + DBC), and a
# server-side item_template row + a vendor that sells it.
#
# This script is annotated, not a "run me blind" tool — read each block, then
# run the real commands on your own machine. It mirrors the lesson walkthrough.
# =============================================================================

# -----------------------------------------------------------------------------
# 0. Author the content under 20-source/  (you do this in an editor, once)
# -----------------------------------------------------------------------------
#  20-source/textures/Interface/Icons/INV_Sword_Cheeky.png        (icon, 64x64)
#  20-source/client/Item/ObjectComponents/Weapon/Sword_Cheeky.m2  (world model)
#  20-source/dbc/ItemDisplayInfo.dbc      (one new row -> the model + icon)
#  20-source/sql/01_item_cheeky.sql       (item_template row, entry 90010)
#  20-source/sql/02_vendor_cheeky.sql     (npc_vendor row so an NPC sells it)
#
# ItemDisplayInfo.dbc new row (id 50000): ModelName=Sword_Cheeky.m2,
#   InventoryIcon=INV_Sword_Cheeky. item_template.displayid = 50000.

# -----------------------------------------------------------------------------
# 1. Build — produces BOTH halves
# -----------------------------------------------------------------------------
Set-Location 'D:\WoW-ModKit'
.\build.ps1
# Expected console (green):
#   [Textures] INV_Sword_Cheeky.png -> .blp
#   [DBC] ItemDisplayInfo.dbc -> client-patch + server-deploy/dbc + dev data\dbc
#   [MPQ] Packed patch-MOD.MPQ (1 file changed)
#   [MPQ] -> game Data\  ;  -> launcher patches\Data\
#   [SQL] 01_item_cheeky.sql, 02_vendor_cheeky.sql -> server-deploy/sql\

# -----------------------------------------------------------------------------
# 2. Test on the DEV realm first (never live)
# -----------------------------------------------------------------------------
# Apply SQL to the dev world DB:
& 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe' -u root -p acore_world `
    -e "source D:/WoW-ModKit/30-build/server-deploy/sql/01_item_cheeky.sql"
& 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe' -u root -p acore_world `
    -e "source D:/WoW-ModKit/30-build/server-deploy/sql/02_vendor_cheeky.sql"
# DBC already copied to dev data\dbc\ by build.ps1 -> RESTART the dev worldserver
# (DBC has no .reload). After restart, in the worldserver console / in-game GM:
#   .reload item_template          # picks up entry 90010
#   .reload npc_vendor             # picks up the vendor row
# In game:  .additem 90010   -> the sword appears with its new icon + model.
# Talk to the vendor NPC -> the sword is in its list. THIS is the gate: if the
# icon is purple or the item is missing, fix it on dev before shipping.

# -----------------------------------------------------------------------------
# 3. Bump version + regenerate the manifest (client release)
# -----------------------------------------------------------------------------
Set-Location 'D:\WoW-Launcher\server-example'
node generate-manifest.js ./patches https://wowlauncher.cheekybugger.net/patches 1.6 1.0.0
# Verify the bump took:
$m = Get-Content .\patches\manifest.json -Raw | ConvertFrom-Json
$m.clientVersion                                   # -> 1.6
($m.files | Where-Object { $_.path -like '*patch-MOD.MPQ' }).sha256   # -> new hash
($m.files | Where-Object { $_.path -like '*patch-MOD.MPQ' }).size     # -> > 0

# -----------------------------------------------------------------------------
# 4. Upload — MPQ FIRST, manifest LAST
# -----------------------------------------------------------------------------
# Use whatever your host uses (scp/rsync/SFTP/rclone). Order is the only rule:
#   1) upload patches\Data\patch-MOD.MPQ
#   2) THEN upload patches\manifest.json
# A player who launches between steps must never read a manifest that points at
# an MPQ hash that isn't uploaded yet.

# -----------------------------------------------------------------------------
# 5. Apply to LIVE (server half) — after client is uploaded
# -----------------------------------------------------------------------------
# Back up the live world DB FIRST:
& 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysqldump.exe' -u root -p acore_world `
    > "D:\backups\acore_world_pre-1.6_$(Get-Date -Format yyyyMMdd-HHmm).sql"
# Then apply the same SQL to live, copy server-deploy\dbc\ -> live data\dbc\,
# and RESTART the live worldserver (DBC). Finally .reload item_template /
# .reload npc_vendor if you did NOT restart for other reasons.

# -----------------------------------------------------------------------------
# 6. Verify on LIVE
# -----------------------------------------------------------------------------
# Fresh launcher run downloads exactly ONE file (the new patch-MOD.MPQ).
# Log in, .additem 90010, confirm icon + model, buy from the vendor.
# Watch the worldserver console ~5 min for new errors. Commit the checklist.
