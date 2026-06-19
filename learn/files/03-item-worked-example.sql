-- =============================================================================
-- 03-item-worked-example.sql  —  WoW-ModKit Lesson 03
-- =============================================================================
-- ONE complete, realistic scenario carried start to finish:
--
--   "Lifesteal Blade of the Cheeky Bugger" — an epic 1H sword that
--   (a) has real custom stats, AND
--   (b) procs a life-leech spell chance-on-hit, AND
--   (c) is account-bound so you can pass it between your own characters.
--
-- This stitches together item_template + an on-hit spell + binding, which is
-- the most common "make me a real custom item" request. It uses a BORROWED
-- displayid (Pass A art), so it needs NO client edits and NO restart.
--
-- We use a stock WotLK proc spell (Crusader-style is overkill; we use 18796 =
-- a leech-style effect placeholder) so the file runs as-is. To use your OWN
-- spell, build it in spell_dbc (see lesson 09) and swap the id in spellid_1.
--
-- APPLY (world DB):
--   AzerothCore : mysql -u acore -p acore_world < 03-item-worked-example.sql
--   TrinityCore : mysql -u trinity -p world     < 03-item-worked-example.sql
-- THEN:
--   .reload item_template
--   .additem 90020
--   equip it, hit a target dummy, watch the proc + lifesteal text
-- =============================================================================

DELETE FROM item_template WHERE entry = 90020;

INSERT INTO item_template
  ( entry, class, subclass, name, displayid, Quality, Flags, InventoryType,
    ItemLevel, RequiredLevel, bonding, stackable, Material, sheath,
    dmg_min1, dmg_max1, dmg_type1, delay,
    StatsCount, stat_type1, stat_value1, stat_type2, stat_value2, stat_type3, stat_value3,
    spellid_1, spelltrigger_1, spellppmRate_1,
    SellPrice, MaxDurability, description )
VALUES
  ( 90020,            -- entry (custom, >= 60000)
    2, 7,             -- class 2 = Weapon, subclass 7 = 1H Sword
    'Lifesteal Blade of the Cheeky Bugger',
    31779,            -- borrowed displayid (clean 1H sword), no client edit
    4,                -- Quality 4 = epic
    134217728,        -- Flags: 134217728 = Account-bound (BoA flag bit)
    21,               -- InventoryType 21 = Main-Hand (1H)
    80, 1,            -- ItemLevel 80, RequiredLevel 1
    5,                -- bonding 5 = Bind-to-Account (matches the BoA flag)
    1,                -- stackable 1 (gear never stacks)
    1, 3,             -- Material 1 = Metal sound, sheath 3 = 1H on hip
    120, 220, 0, 1800,-- dmg 120-220 physical, 1.80 speed
    3,                -- StatsCount = 3 stat slots below are filled
    3, 40,            -- +40 Agility
    7, 60,            -- +60 Stamina
    32, 25,           -- +25 Crit Rating (combined)
    18796, 2, 4.0,    -- spellid_1=proc spell, spelltrigger_1=2 (chance-on-hit),
                      --   spellppmRate_1=4.0 (procs per minute). Swap 18796 for
                      --   your own spell from lesson 09.
    50000,            -- SellPrice 5g
    105,              -- MaxDurability
    'It gives, but mostly it takes. Cheekily.' );

-- -----------------------------------------------------------------------------
-- Expected in-game result after  .reload item_template  +  .additem 90020 :
--   * Purple "Lifesteal Blade of the Cheeky Bugger" appears in your bag.
--   * Tooltip shows: 120-220 dmg, Speed 1.80, +40 Agi, +60 Sta, +25 Crit,
--     "Chance on hit:" line, "Binds to account", yellow flavor text.
--   * Equip it, attack a dummy: the proc fires ~4x/min and heals you.
--   * Mail it to your own alt -> it can be received (BoA), not to others.
-- -----------------------------------------------------------------------------
