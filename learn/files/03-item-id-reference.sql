-- =============================================================================
-- 03-item-id-reference.sql  —  WoW-ModKit Lesson 03
-- =============================================================================
-- Pure reference. This file inserts NOTHING — it is the cheat-sheet of every id
-- you plug into item_template. Keep it open while you build items.
-- Source of truth: AzerothCore wiki item_template + DBC. Valid for 3.3.5a.
-- =============================================================================

/* -----------------------------------------------------------------------------
 class  (item_template.class)  -- top-level type
 -----------------------------------------------------------------------------
 0  Consumable        4  Armor           9  Recipe         13  Quest
 1  Container         5  Reagent        10  Money(legacy)  14  Key
 2  Weapon            6  Projectile     11  Quiver         15  Misc/Junk
 3  Gem               7  Trade Goods    12  Quest(old)     16  Glyph
 ----------------------------------------------------------------------------- */

/* -----------------------------------------------------------------------------
 subclass  (item_template.subclass)  -- meaning depends on class
 -----------------------------------------------------------------------------
 WEAPON (class 2):
   0 Axe1H   1 Axe2H   2 Bow      3 Gun     4 Mace1H  5 Mace2H  6 Polearm
   7 Sword1H 8 Sword2H 10 Staff   13 Fist   14 Misc   15 Dagger 16 Thrown
   18 Crossbow 19 Wand 20 FishingPole
 ARMOR (class 4):
   0 Misc   1 Cloth   2 Leather  3 Mail   4 Plate   5 Buckler(unused)
   6 Shield 7 Libram  8 Idol     9 Totem  10 Sigil
 GEM (class 3): 0 Red 1 Blue 2 Yellow 3 Purple 4 Green 5 Orange 6 Meta 7 Simple 8 Prismatic
 CONSUMABLE (class 0): 0 Consumable 1 Potion 2 Elixir 3 Flask 4 Scroll 5 Food 6 ItemEnhancement 7 Bandage 8 Other
 CONTAINER (class 1): 0 Bag 1 SoulBag 2 HerbBag 3 EnchBag 4 EngBag 5 GemBag 6 MiningBag
 ----------------------------------------------------------------------------- */

/* -----------------------------------------------------------------------------
 InventoryType  (item_template.InventoryType)  -- which paper-doll slot
 -----------------------------------------------------------------------------
 0  Non-equip       9  Wrists          18 Bag
 1  Head           10  Hands           19 Tabard
 2  Neck           11  Finger          20 Robe(chest)
 3  Shoulder       12  Trinket         21 Main Hand (1H)
 4  Shirt          13  One-Hand        22 Off Hand (weapon)
 5  Chest          14  Shield          23 Held In Off-hand
 6  Waist          15  Ranged          24 Ammo
 7  Legs           16  Back (cloak)    25 Thrown
 8  Feet           17  Two-Hand        26 Ranged Right (wand/gun/bow)  28 Relic
 ----------------------------------------------------------------------------- */

/* -----------------------------------------------------------------------------
 Quality  (item_template.Quality)  -- tooltip color
 -----------------------------------------------------------------------------
 0 Poor(grey)  1 Common(white)  2 Uncommon(green)  3 Rare(blue)
 4 Epic(purple) 5 Legendary(orange) 6 Artifact(gold) 7 Heirloom(pale gold)
 ----------------------------------------------------------------------------- */

/* -----------------------------------------------------------------------------
 stat_type  (item_template.stat_typeN)  -- the stat each stat_valueN grants
 -----------------------------------------------------------------------------
 0  (none)                    21  Ranged Attack Power
 1  Health                    22  Feral Attack Power (legacy)
 3  Agility                   23  Spell Healing Done
 4  Strength                  24  Spell Damage Done
 5  Intellect                 25  Mana Regen
 6  Spirit                    26  Armor Penetration Rating
 7  Stamina                   27  Spell Power
 12 Defense Rating           28  Health Regen
 13 Dodge Rating             29  Spell Penetration
 14 Parry Rating             30  Block Value
 15 Block Rating             31  Hit Rating (combined)
 16 Melee Hit Rating         32  Crit Rating (combined)
 17 Ranged Hit Rating        35  Resilience Rating
 18 Spell Hit Rating         36  Haste Rating (combined)
 19 Melee Crit Rating        37  Expertise Rating
 20 Ranged Crit Rating       ... (full list on the AzerothCore wiki)
 NOTE: prefer the COMBINED ratings (31 hit, 32 crit, 36 haste, 27 spell power)
 for modern, sane gear; the split per-school ratings are legacy.
 ----------------------------------------------------------------------------- */

/* -----------------------------------------------------------------------------
 bonding  |  dmg_type1 (damage school)  |  sheath
 -----------------------------------------------------------------------------
 bonding:  0 none  1 BoP  2 BoE  3 BoU(on use)  4 Quest  5 BoA(account)
 dmg_type: 0 Physical 1 Holy 2 Fire 3 Nature 4 Frost 5 Shadow 6 Arcane
 sheath:   0 none 1 2H-back 2 1H-mace 3 1H-sword 4 shield 5 wand 6 enchanter
 ----------------------------------------------------------------------------- */

/* -----------------------------------------------------------------------------
 AllowableClass bitmask (sum to combine)  |  AllowableRace bitmask
 -----------------------------------------------------------------------------
 CLASS: Warrior 1, Paladin 2, Hunter 4, Rogue 8, Priest 16, DeathKnight 32,
        Shaman 64, Mage 128, Warlock 256, Druid 1024.  (-1 = all)
 RACE : Human 1, Orc 2, Dwarf 4, NightElf 8, Undead 16, Tauren 32, Gnome 64,
        Troll 128, BloodElf 512, Draenei 1024.  (-1 = all)
 Example: plate DPS for Warrior+DK+Pala = 1+2+32 = 35.
 ----------------------------------------------------------------------------- */
