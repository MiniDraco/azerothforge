-- ============================================================================
-- 28-item-sets-gems-walkthrough.sql
-- COMPLETE START-TO-FINISH WORKED EXAMPLE
-- "Regalia of the Cheeky Bugger" - a 2-piece set, a socketed helm with a socket
-- bonus, a custom +20 Agility red gem, and the enchant rows that power them.
-- WoW 3.3.5a (WotLK) - AzerothCore / TrinityCore.
--
-- This is the SQL HALF. The DBC HALF (ItemSet.dbc / GemProperties.dbc /
-- SpellItemEnchantment.dbc) is done by hand in WDBX Editor - the exact rows are
-- listed in the lesson's "Complete worked example" section and reproduced at the
-- bottom of this file as comments so you can transcribe them.
--
-- ID PLAN (all in the custom range to avoid clashes with real data):
--   item_template entries : 700010 helm, 700011 shoulders, 700012 red gem
--   ItemSet.dbc id        : 1500
--   GemProperties.dbc id  : 4000   (custom; real WotLK gems run ~0..3000)
--   SpellItemEnchantment  : 5000 gem stats, 5001 socket bonus
--   Spell.dbc set bonus   : reuse an existing tier "+crit" aura, or clone one
--
-- ORDER OF OPERATIONS (do NOT skip the order):
--   1. Run this SQL on the WORLD db.
--   2. Edit the 3 DBCs (see comment block at bottom).
--   3. Copy each edited DBC into BOTH the server dbc dir AND a client patch MPQ.
--   4. FULL worldserver restart (DBCs never hot-reload).
--   5. Test in-game (commands at the very bottom).
-- ============================================================================

SET @SET_ID    := 1500;
SET @HELM      := 700010;
SET @SHOULDER  := 700011;
SET @GEM       := 700012;
SET @GEMPROPS  := 4000;     -- GemProperties.dbc id (edit that DBC to match)
SET @SOCKBONUS := 5001;     -- SpellItemEnchantment.dbc id for the socket bonus

DELETE FROM `item_template` WHERE `entry` IN (@HELM, @SHOULDER, @GEM);

-- 1) HELM  -- two sockets (red + yellow) and a socket bonus -------------------
INSERT INTO `item_template`
  (`entry`,`class`,`subclass`,`name`,`displayid`,`Quality`,`InventoryType`,
   `AllowableClass`,`AllowableRace`,`ItemLevel`,`RequiredLevel`,`bonding`,
   `itemset`,
   `stat_type1`,`stat_value1`,`stat_type2`,`stat_value2`,
   `socketColor_1`,`socketContent_1`,
   `socketColor_2`,`socketContent_2`,
   `socketBonus`,
   `armor`,`material`,`sheath`)
VALUES
  (@HELM, 4, 4, 'Helm of the Cheeky Bugger', 48230, 4, 1,
   -1, -1, 80, 70, 1,
   @SET_ID,
   3, 50,    -- +50 Agility
   7, 60,    -- +60 Stamina
   2, 1,     -- socket 1 = RED   (value 2)
   4, 1,     -- socket 2 = YELLOW (value 4)
   @SOCKBONUS,
   2400, 5, 0);

-- 2) SHOULDERS  -- second set piece, no sockets ------------------------------
INSERT INTO `item_template`
  (`entry`,`class`,`subclass`,`name`,`displayid`,`Quality`,`InventoryType`,
   `AllowableClass`,`AllowableRace`,`ItemLevel`,`RequiredLevel`,`bonding`,
   `itemset`,
   `stat_type1`,`stat_value1`,`stat_type2`,`stat_value2`,
   `armor`,`material`,`sheath`)
VALUES
  (@SHOULDER, 4, 4, 'Spaulders of the Cheeky Bugger', 48231, 4, 3,
   -1, -1, 80, 70, 1,
   @SET_ID,
   3, 40,
   7, 50,
   1800, 5, 0);

-- 3) RED GEM  -- class=3, points at GemProperties.dbc id 4000 -----------------
INSERT INTO `item_template`
  (`entry`,`class`,`subclass`,`name`,`displayid`,`Quality`,`InventoryType`,
   `GemProperties`,           -- <<< links the item to GemProperties.dbc
   `stackable`,`BuyPrice`,`SellPrice`,`material`)
VALUES
  (@GEM, 3, 0, 'Bold Cheeky Ruby', 32856, 3, 0,
   @GEMPROPS,
   10, 20000, 5000, 1);

-- Verify ---------------------------------------------------------------------
-- SELECT entry,name,itemset,socketColor_1,socketColor_2,socketBonus,GemProperties
--   FROM item_template WHERE entry IN (700010,700011,700012);

-- ============================================================================
-- DBC HALF -- transcribe these into WDBX Editor, then ship client + server.
--
-- ItemSet.dbc  row 1500
--   Name_Lang[0]   = "Regalia of the Cheeky Bugger"
--   ItemID[0]      = 700010   (helm)
--   ItemID[1]      = 700011   (shoulders)
--   SetSpellID[0]  = <a real "+crit" aura spell id, e.g. cloned tier bonus>
--   SetThreshold[0]= 2        (2-piece bonus)
--   (leave the rest 0; RequiredSkill = 0)
--
-- SpellItemEnchantment.dbc  row 5000  (the GEM's stats: +20 Agility)
--   Effect[0]          = 5    (STAT)
--   EffectPointsMin[0] = 20
--   EffectPointsMax[0] = 20
--   EffectArg[0]       = 3    (Agility, from the stat-id table)
--   Name_Lang[0]       = "+20 Agility"
--   Charges            = 0    (permanent)
--
-- SpellItemEnchantment.dbc  row 5001  (the SOCKET BONUS: +8 crit rating)
--   Effect[0]          = 5
--   EffectPointsMin[0] = 8
--   EffectPointsMax[0] = 8
--   EffectArg[0]       = 19   (Crit rating)
--   Name_Lang[0]       = "+8 Critical Strike Rating"
--   Charges            = 0
--
-- GemProperties.dbc  row 4000  (the gem definition: red, grants enchant 5000)
--   Enchant_Id = 5000
--   Type       = 2        (RED)
--   Maxcount_Inv = 0 ; Maxcount_Item = 0
--
-- ============================================================================
-- IN-GAME TEST (after SQL + DBCs + restart):
--   .additem 700010        -- helm
--   .additem 700011        -- shoulders
--   .additem 700012 1      -- one red gem
--   Equip helm + shoulders -> tooltip shows "(2) Set:" + the bonus aura fires.
--   Socket the red gem into the helm's red socket -> +20 Agility applied.
--   Socket a YELLOW gem into the yellow socket -> "Socket Bonus: +8 Crit"
--     activates (both sockets now hold matching colors).
--   Leave the yellow socket empty or wrong-colored -> socket bonus stays grey.
-- ============================================================================
