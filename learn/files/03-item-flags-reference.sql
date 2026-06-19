-- =============================================================================
-- 03-item-flags-reference.sql  —  WoW-ModKit Lesson 03
-- =============================================================================
-- Pure reference. Inserts NOTHING. The bitmask columns of item_template that
-- are easy to get wrong: Flags, FlagsExtra, and the on-use spell fields.
-- These are BITMASKS unless noted: pick the bits you want and ADD them.
-- Valid for 3.3.5a, identical on AzerothCore and TrinityCore.
-- =============================================================================

/* -----------------------------------------------------------------------------
 item_template.Flags  (bitmask — sum the bits you want)
 -----------------------------------------------------------------------------
 1            No Pickup (legacy)
 2            Conjured (vanishes on logout, e.g. mage food/water)
 4            Openable (right-click to open, like a lockbox/container)
 8            Heroic tag (green "Heroic" line in tooltip — purely cosmetic)
 16           Deprecated/Broken
 32           Totem (no per-stack count shown)
 64           No equip cooldown
 256          Wrapper (can be gift-wrapped)
 512          Ignore for auras / party loot
 2048         Party loot (group looting rules)
 4096         Refundable
 8192         Charter (guild/arena charter behavior)
 65536        Readable (book/letter — pairs with PageText)
 524288       Prospectable (jewelcrafting source)
 1048576      Unique-Equipped (only one equipped at a time)
 8388608      Throwable / arena usable
 134217728    Account-bound (BoA) — pair with bonding = 5
 536870912    Millable (inscription source)
 NOTE: combine by ADDING. Heroic + Account-bound = 8 + 134217728 = 134217736.
 ----------------------------------------------------------------------------- */

/* -----------------------------------------------------------------------------
 item_template.FlagsExtra  (bitmask — Alliance/Horde gating etc.)
 -----------------------------------------------------------------------------
 1   Horde only
 2   Alliance only
 4   "Extra" cost / blood-on-purchase flavor
 8   "Need" before "Greed" disabled (legacy loot rule)
 The common one is faction-locking gear: 1 = Horde only, 2 = Alliance only.
 ----------------------------------------------------------------------------- */

/* -----------------------------------------------------------------------------
 spelltrigger_N  (item_template.spelltrigger_1 .. spelltrigger_5) — VALUE not mask
 -----------------------------------------------------------------------------
 0  On Use            (click the item; respects spellcooldown_N / spellcategory_N)
 1  On Equip          (passive while equipped — the usual "of the Whale" effect)
 2  Chance on Hit     (proc; rate set by spellppmRate_N, procs-per-minute)
 4  Soulstone (legacy)
 5  On Use, no delay  (use without the 0.5s GCD-style delay)
 6  Learn Spell       (right-click teaches the spell — recipes, mounts, pets)
 7  On Use (consumed)
 The spell fields pair up by index:
   spellid_N  spelltrigger_N  spellcharges_N  spellppmRate_N
   spellcooldown_N  spellcategory_N  spellcategorycooldown_N
 ----------------------------------------------------------------------------- */

/* -----------------------------------------------------------------------------
 FoodType  (item_template.FoodType) — hunter-pet diet category
 -----------------------------------------------------------------------------
 1 Meat   2 Fish   3 Cheese   4 Bread   5 Fungus   6 Fruit
 7 Raw Meat   8 Raw Fish      (only relevant on class 0 / subclass 5 food)
 ----------------------------------------------------------------------------- */

/* -----------------------------------------------------------------------------
 BagFamily  (item_template.BagFamily) — bitmask for special bags/quivers
 -----------------------------------------------------------------------------
 1 Arrows   2 Bullets   4 SoulShards   8 Leatherworking   32 Herbs
 64 Enchanting   128 Engineering   256 Keys   512 Gems   1024 Mining
 4096 Inscription.  0 = a normal bag that holds anything.
 ----------------------------------------------------------------------------- */
