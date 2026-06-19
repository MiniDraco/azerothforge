-- =============================================================================
-- 03-item-pack.sql  —  WoW-ModKit Lesson 03
-- =============================================================================
-- A small "starter pack" of FOUR custom items in different classes, all reusing
-- existing art (Path A). Great for seeing how class/subclass/InventoryType/
-- Quality/stats change the result. Entries 90010-90013.
--
-- APPLY:
--   mysql -u <user> -p acore_world < 03-item-pack.sql   (TC: world / tc_world)
--   .reload item_template
--   .additem 90010 ; .additem 90011 ; .additem 90012 ; .additem 90013
-- =============================================================================

DELETE FROM item_template WHERE entry BETWEEN 90010 AND 90013;

-- 1) Epic plate chest (Strength + Stamina), Warrior/DK/Paladin only --------------
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, Flags, InventoryType,
   AllowableClass, ItemLevel, RequiredLevel, bonding, Material, sheath,
   armor, StatsCount, stat_type1, stat_value1, stat_type2, stat_value2,
   MaxDurability, SellPrice)
VALUES
  (90010, 4, 4, 'Cheeky Breastplate', 53548, 4, 0, 5,
   35, 80, 80, 1, 0, 0,
   2400, 2, 4, 70, 7, 90,
   165, 80000);   -- class 4/4 = Armor/Plate, InvType 5 = Chest, +70 Str +90 Sta

-- 2) Rare caster staff (Intellect + Spell Power) --------------------------------
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType,
   ItemLevel, RequiredLevel, bonding, Material, sheath,
   dmg_min1, dmg_max1, dmg_type1, delay,
   StatsCount, stat_type1, stat_value1, stat_type2, stat_value2,
   MaxDurability, SellPrice)
VALUES
  (90011, 2, 10, 'Staff of Mild Cheek', 40066, 3, 17,
   78, 76, 1, 1, 1,
   180, 320, 0, 3200,
   2, 5, 55, 27, 120,
   120, 60000);   -- class 2/10 = Weapon/Staff, InvType 17 = Two-Hand

-- 3) Stack of healing food (consumable, stackable) ------------------------------
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType,
   stackable, bonding, FoodType, SellPrice, description)
VALUES
  (90012, 0, 5, 'Cheeky Trail Mix', 6410, 1, 0,
   20, 0, 1, 25, 'Restores a generous amount of health over time.');
   -- class 0/5 = Consumable/Food, stack of 20

-- 4) A 16-slot bag (container) --------------------------------------------------
INSERT INTO item_template
  (entry, class, subclass, name, displayid, Quality, InventoryType,
   ContainerSlots, bonding, SellPrice)
VALUES
  (90013, 1, 0, 'Cheeky Carryall', 4857, 2, 18,
   16, 0, 5000);   -- class 1/0 = Container/Bag, InvType 18 = Bag, 16 slots
