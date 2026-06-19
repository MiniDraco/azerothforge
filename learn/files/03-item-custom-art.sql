-- =============================================================================
-- 03-item-custom-art.sql  —  WoW-ModKit Lesson 03, Pass B ("custom art")
-- =============================================================================
-- This is ONLY the SQL side of the custom-art path. It points your item at a
-- NEW look that you created in ItemDisplayInfo.dbc.
--
-- IMPORTANT — what SQL does NOT do here:
--   The new model, texture, and icon, and the new row in ItemDisplayInfo.dbc,
--   are all built and packed through the ModKit (build.ps1) — NOT through SQL.
--   SQL only carries the POINTER: item_template.displayid -> ItemDisplayInfo.ID
--
-- Prerequisites (done in the lesson, via the ModKit):
--   - You duplicated a row in ItemDisplayInfo.dbc in WDBX Editor and gave it a
--     new unused ID, with ModelName[0], ModelTexture[0], InventoryIcon[0] set.
--   - You laid the model/texture/icon under 20-source/ and ran build.ps1, which
--     packs them + the DBC into patch-MOD.MPQ AND copies the DBC to
--     server-deploy/dbc/.  Put that DBC in the server's data/dbc/ and RESTART
--     the worldserver (DBC changes need a restart — unlike SQL).
--
-- HOW TO APPLY:
--   1. Replace <YOUR_NEW_ID> below with the ID you assigned in ItemDisplayInfo.dbc.
--   2. Run this file against your WORLD database:
--        AzerothCore : acore_world      TrinityCore : world (or tc_world)
--   3. Reload + re-add:
--        .reload item_template
--        .additem 90000
-- =============================================================================

-- Point the Lesson 03 sword (entry 90000) at your new custom look:
UPDATE item_template
SET displayid = <YOUR_NEW_ID>     -- the new ItemDisplayInfo.dbc ID you created
WHERE entry = 90000;

-- If the item does not exist yet, apply 03-item-easy.sql first to create entry
-- 90000, then run this UPDATE to swap its look to your custom displayid.
