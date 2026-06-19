-- =============================================================================
-- 03-item-full-reference.sql  —  WoW-ModKit Lesson 03
-- =============================================================================
-- A heavily-commented item_template INSERT that touches EVERY column you are
-- likely to set by hand, so you can use it as a fill-in-the-blanks template.
-- It builds the same epic 1H sword as 03-item-easy.sql, but spells out what
-- each field does inline. Delete the lines you do not need.
--
-- Works on AzerothCore (acore_world) and TrinityCore (world / tc_world) — the
-- column names are identical on both cores in 3.3.5a.
--
-- APPLY:
--   mysql -u <user> -p acore_world < 03-item-full-reference.sql
--   .reload item_template
--   .additem 90001
-- =============================================================================

DELETE FROM item_template WHERE entry = 90001;

INSERT INTO item_template
  ( entry, class, subclass, SoundOverrideSubclass, name, displayid, Quality, Flags,
    BuyCount, BuyPrice, SellPrice, InventoryType, AllowableClass, AllowableRace,
    ItemLevel, RequiredLevel, RequiredSkill, RequiredSkillRank,
    requiredspell, requiredhonorrank, RequiredCityRank, RequiredReputationFaction,
    RequiredReputationRank, maxcount, stackable, ContainerSlots,
    StatsCount, stat_type1, stat_value1, stat_type2, stat_value2,
    stat_type3, stat_value3, dmg_min1, dmg_max1, dmg_type1, delay,
    ammo_type, RangedModRange, bonding, description, PageText, LanguageID,
    PageMaterial, startquest, lockid, Material, sheath, RandomProperty, RandomSuffix,
    block, itemset, MaxDurability, area, Map, BagFamily, TotemCategory,
    ScriptName, DisenchantID, RequiredDisenchantSkill, FoodType, minMoneyLoot,
    maxMoneyLoot, Duration, ItemLimitCategory, HolidayId )
VALUES
  ( 90001,          -- entry: unique item id. >= 60000 is the safe custom range.
    2,              -- class: 2 = Weapon (see 03-item-id-reference.sql for all).
    7,              -- subclass: 7 = 1H Sword (depends on class).
    -1,             -- SoundOverrideSubclass: -1 = use the subclass default swing sound.
    'Blade of the Cheeky Bugger',   -- name: shown in tooltip/bag.
    31779,          -- displayid: the look (ItemDisplayInfo.ID). Borrowed here.
    4,              -- Quality: 0 grey,1 white,2 green,3 blue,4 epic,5 legendary,6 artifact,7 heirloom.
    0,              -- Flags: bitmask (e.g. 8=Heroic tag, 134217728=Account-bound). 0 = none.
    1,              -- BuyCount: how many you get per purchase from a vendor.
    0,              -- BuyPrice: copper a vendor charges (0 if not sold).
    50000,          -- SellPrice: copper you get selling to a vendor.
    21,             -- InventoryType: equip slot. 21=One-Hand, 17=Two-Hand, 13=One-Hand(weapon mainhand) etc.
    -1,             -- AllowableClass: class bitmask, -1 = all classes.
    -1,             -- AllowableRace: race bitmask, -1 = all races.
    80,             -- ItemLevel: drives armor/stat scaling and tooltip iLvl.
    1,              -- RequiredLevel: min character level to equip/use.
    0,              -- RequiredSkill: skill line id required (0 = none).
    0,              -- RequiredSkillRank: rank in that skill.
    0,              -- requiredspell: spell the player must know.
    0,              -- requiredhonorrank: old PvP rank gate (0 = none).
    0,              -- RequiredCityRank: unused in WotLK, leave 0.
    0,              -- RequiredReputationFaction: faction id for a rep gate.
    0,              -- RequiredReputationRank: 0 hated .. 7 exalted.
    0,              -- maxcount: max you can OWN total (0 = unlimited).
    1,              -- stackable: max stack size (1 for gear, 20/200 for consumables).
    0,              -- ContainerSlots: only for bags (number of slots).
    2,              -- StatsCount: how many stat_typeN slots below are used.
    3, 40,          -- stat_type1/value1: 3 = Agility, +40.
    7, 60,          -- stat_type2/value2: 7 = Stamina, +60.
    0, 0,           -- stat_type3/value3: unused.
    120, 220, 0, 1800,  -- dmg_min1, dmg_max1, dmg_type1 (0=Physical), delay (ms; 1800 = 1.80 speed).
    0,              -- ammo_type: 2=Arrow,3=Bullet for ranged; 0 otherwise.
    0,              -- RangedModRange: ranged weapon range modifier (%). 0 for melee.
    1,              -- bonding: 0 none,1 BoP,2 BoE,3 BoU(on use),4 quest item,5 BoA.
    'Forged in cheek.', -- description: yellow flavor text in tooltip.
    0,              -- PageText: id of a readable page (books/letters).
    0,              -- LanguageID: language the PageText is written in.
    0,              -- PageMaterial: parchment style for PageText.
    0,              -- startquest: quest id this item starts when right-clicked.
    0,              -- lockid: Lock.dbc id (locked boxes / keys).
    1,              -- Material: hit/impact sound material (1=Metal). Cosmetic.
    3,              -- sheath: how it sheaths (3 = 1H weapon on hip).
    0,              -- RandomProperty: "of the Bear" style random suffix group (>0).
    0,              -- RandomSuffix: explicit random suffix id.
    0,              -- block: shield block value (shields only).
    0,              -- itemset: ItemSet.dbc id this piece belongs to (set bonuses).
    105,            -- MaxDurability: durability points (0 = indestructible).
    0,              -- area: AreaTable id if usable only in one zone.
    0,              -- Map: map id if usable only on one map.
    0,              -- BagFamily: bag type restriction bitmask.
    0,              -- TotemCategory: TotemCategory.dbc id (tools/totems).
    '',             -- ScriptName: C++ item script name (see #20-cpp).
    0,              -- DisenchantID: DisenchantLoot.dbc id (what DE yields).
    0,              -- RequiredDisenchantSkill: enchanting skill to DE.
    0,              -- FoodType: pet food category for hunter pets.
    0,              -- minMoneyLoot: min copper if this is a money-loot container.
    0,              -- maxMoneyLoot: max copper for a money-loot container.
    0,              -- Duration: seconds until the item self-destroys (0 = never).
    0,              -- ItemLimitCategory: shared cap group (e.g. unique gems).
    0 );            -- HolidayId: only usable during a Game Event/holiday.
