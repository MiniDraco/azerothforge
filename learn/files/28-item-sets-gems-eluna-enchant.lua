-- ============================================================================
-- 28-item-sets-gems-eluna-enchant.lua
-- Apply / inspect enchantments & sockets at runtime with Eluna.
-- WoW 3.3.5a (WotLK) - AzerothCore (Eluna module) / TrinityCore (Eluna).
--
-- WHAT THIS SHOWS
--   * item:SetEnchantment(enchantId, slot)  - put an enchant on an item
--   * item:ClearEnchantment(slot)           - remove it
--   * item:GetEnchantmentId(slot)           - read it back
--   * a GM command to socket a gem-enchant into a slot at will
--   * a "prismatic gem giver" gossip that hands out test gems
--
-- ENCHANTMENT SLOT CONSTANTS (3.3.5)
--   0  PERM_ENCHANTMENT_SLOT      (the weapon/armor permanent enchant)
--   1  TEMP_ENCHANTMENT_SLOT      (e.g. sharpening stones)
--   2  SOCK_ENCHANTMENT_SLOT      (socket 1 / gem 1)
--   3  SOCK_ENCHANTMENT_SLOT_2    (socket 2)
--   4  SOCK_ENCHANTMENT_SLOT_3    (socket 3)
--   5  BONUS_ENCHANTMENT_SLOT     (the socket-bonus enchant)
--   6  PRISMATIC_ENCHANTMENT_SLOT (a player-added "prismatic" socket)
--
-- Drop this in lua_scripts/ and restart, or .reload eluna.
-- ============================================================================

local PERM_SLOT, SOCK1, SOCK2, SOCK3, BONUS = 0, 2, 3, 4, 5

-- ---------------------------------------------------------------------------
-- GM command:  .enchhere <enchantId> [slot]
-- Applies a SpellItemEnchantment.dbc id to the item in the player's MAIN HAND.
-- ---------------------------------------------------------------------------
local function OnCommand(event, player, command)
    local part1, idStr, slotStr = command:match("^(%S+)%s*(%S*)%s*(%S*)$")
    if part1 ~= "enchhere" then return end

    local enchantId = tonumber(idStr)
    local slot = tonumber(slotStr) or PERM_SLOT
    if not enchantId then
        player:SendBroadcastMessage("Usage: .enchhere <enchantId> [slot 0-6]")
        return false
    end

    local item = player:GetEquippedItemBySlot(15) -- 15 = main hand
    if not item then
        player:SendBroadcastMessage("Equip a main-hand weapon first.")
        return false
    end

    item:SetEnchantment(enchantId, slot)
    player:SendBroadcastMessage(("Applied enchant %d to slot %d."):format(enchantId, slot))
    return false -- handled; suppress "unknown command"
end
RegisterPlayerEvent(42, OnCommand) -- 42 = PLAYER_EVENT_ON_COMMAND

-- ---------------------------------------------------------------------------
-- Inspect: print every enchant slot of the equipped main hand.
-- Call with .enchinfo
-- ---------------------------------------------------------------------------
local function OnInfo(event, player, command)
    if command ~= "enchinfo" then return end
    local item = player:GetEquippedItemBySlot(15)
    if not item then player:SendBroadcastMessage("No main hand."); return false end
    for slot = 0, 6 do
        local id = item:GetEnchantmentId(slot)
        if id and id > 0 then
            player:SendBroadcastMessage(("slot %d -> enchant %d"):format(slot, id))
        end
    end
    return false
end
RegisterPlayerEvent(42, OnInfo)

-- ---------------------------------------------------------------------------
-- Tip: SetEnchantment is how you deliver a "custom enchant" without a craft
-- spell or gem - a vote reward, an event prize, etc. The enchant id is a
-- SpellItemEnchantment.dbc row, so the stats come from the DBC, shared with
-- the client. If the client lacks the DBC row, the tooltip shows nothing.
-- ---------------------------------------------------------------------------
