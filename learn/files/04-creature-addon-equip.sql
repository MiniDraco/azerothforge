-- ==================================================================
--  creature_template_addon + creature_equip_template reference
--  The two "extra look/behavior" tables most tutorials skip.
--  Target the WORLD database (AC: acore_world).
-- ==================================================================

-- ------------------------------------------------------------------
-- 1) creature_template_addon  (applies to EVERY spawn of the entry)
--    creature_addon (no "_template") = same columns but keyed by GUID,
--    overriding a single placed spawn. Use _template for the species,
--    creature_addon for one special individual.
-- ------------------------------------------------------------------
-- Columns (AC & TC share these in 3.3.5):
--   entry       creature_template.entry (or GUID for creature_addon)
--   path_id     waypoint path id (links to waypoint_data) for patrols
--   mount       DisplayID the creature is mounted on (0 = none)
--   bytes1      packed: stand state, anim tier, etc. (0 = standing)
--   bytes2      packed: sheath state, pvp flags (1 = weapons sheathed)
--   emote       a looping emote id (e.g. 333 = read book, 0 = none)
--   visibilityDistanceType  0 = normal (see lesson 13 for big bosses)
--   auras       SPACE-separated spell ids cast on spawn (visual buffs)

DELETE FROM creature_template_addon WHERE entry = 900100;
INSERT INTO creature_template_addon
  (entry, path_id, mount, bytes1, bytes2, emote, auras)
VALUES
  (900100,
   0,          -- no scripted path (MovementType handles roaming)
   0,          -- not mounted
   0,          -- standing
   1,          -- weapons sheathed
   0,          -- no looping emote
   '12544 873');  -- two auras: Frost Armor + a second glow

-- Common standing-state bytes1 values (low byte = UNIT_STAND_STATE):
--   0 stand   1 sit   3 sleep   4 sit-chair (low/med/high = 5/6/7)
--   8 dead    9 kneel 10 submerged

-- ------------------------------------------------------------------
-- 2) creature_equip_template  (weapons/shield shown on a humanoid)
--    Only models with weapon attachment points show these.
--    A wolf has none -- this is for a guard, boss, vendor, etc.
-- ------------------------------------------------------------------
-- Columns:
--   CreatureID  the creature_template.entry
--   ID          equipment set index (1..N) -- creature.equipment_id picks it
--   ItemID1     main hand item_template.entry (its DisplayInfo = the model)
--   ItemID2     off hand
--   ItemID3     ranged / relic
--   VerifiedBuild  -1 (just a provenance marker, ignore)

DELETE FROM creature_equip_template WHERE CreatureID = 900101;
INSERT INTO creature_equip_template
  (CreatureID, ID, ItemID1, ItemID2, ItemID3, VerifiedBuild)
VALUES
  (900101, 1,
   49623,   -- Shadowmourne (main hand) - by item entry, not displayid
   0,       -- no off hand
   0,       -- no ranged
   -1);

-- Tell a spawn which equip set to wear (default is set 1 if it exists):
-- UPDATE creature SET equipment_id = 1 WHERE id1 = 900101;
-- Or live:  .npc set entry  / .npc set model handles display, but for
-- weapons use:  .npc info  then edit creature_equip_template + .reload.

-- APPLY:
--   .reload creature_template_addon
--   .reload creature_equip_template
--   .respawn   (or relog) to see weapons/auras
-- ==================================================================
