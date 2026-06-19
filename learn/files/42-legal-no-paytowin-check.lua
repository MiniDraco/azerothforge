--[[
  42-legal-no-paytowin-check.lua
  Eluna (AzerothCore / TrinityCore 3.3.5a) — a guardrail that keeps your
  "donation thank-you" rewards COSMETIC ONLY, so your realm stays on the
  safe side of the no-pay-to-win line described in the legal lesson.

  What it does:
    * Defines an allow-list of purely cosmetic item entries that a donation
      perk script is allowed to grant.
    * Provides SafeGrantPerk(player, itemEntry) which REFUSES to hand out
      anything not on the cosmetic allow-list, logs the attempt, and tells
      the player.
    * Logs every perk grant for transparency/auditing.

  This is a fairness/ethics guardrail, NOT legal advice. Donations granting
  power (gold, gear, levels, stats, currency) is the highest-risk posture
  and ruins game balance — this file makes that mistake hard to commit.

  Install: drop in your Eluna scripts folder, then call SafeGrantPerk from
  your donation-fulfilment script instead of player:AddItem directly.
--]]

-- ----------------------------------------------------------------------
-- 1. Allow-list: ONLY cosmetic items. Add the entries you actually offer.
--    Tabards, transmog-only appearances, non-combat pets, toys, mounts
--    available in-game anyway. Nothing with stats / power.
-- ----------------------------------------------------------------------
local COSMETIC_ALLOWLIST = {
    [5976]  = "Guild Tabard (cosmetic)",
    [2586]  = "Red Linen Shirt (cosmetic)",
    -- [<itemEntry>] = "<friendly name>",
    -- Add your cosmetic-only thank-you items here.
}

-- Items that must NEVER be sold/granted as a perk (defensive deny-list of
-- patterns to refuse even if someone mistakenly adds them above).
local function looksLikePower(player, itemEntry)
    -- If the item template carries combat stats, treat it as power.
    -- (Available stat slots on a 3.3.5 item_template; any non-zero = power.)
    return false -- placeholder; extend with a DB query if you want hard checks
end

-- ----------------------------------------------------------------------
-- 2. Simple file-style audit log via server console (shows in worldserver
--    log). Swap for a DB insert if you want a permanent record.
-- ----------------------------------------------------------------------
local function audit(msg)
    print(("[DONATION-PERK] %s | %s"):format(os.date("%Y-%m-%d %H:%M:%S"), msg))
end

-- ----------------------------------------------------------------------
-- 3. The guardrail. Use THIS instead of player:AddItem in perk scripts.
-- ----------------------------------------------------------------------
function SafeGrantPerk(player, itemEntry, count)
    count = count or 1
    local name = COSMETIC_ALLOWLIST[itemEntry]

    if not name or looksLikePower(player, itemEntry) then
        audit(("DENIED non-cosmetic grant: acct=%d char=%s item=%d")
            :format(player:GetAccountId(), player:GetName(), itemEntry))
        player:SendBroadcastMessage(
            "|cffff4040That reward is not available — this realm only grants cosmetic thank-yous.|r")
        return false
    end

    player:AddItem(itemEntry, count)
    audit(("GRANTED cosmetic '%s' x%d: acct=%d char=%s")
        :format(name, count, player:GetAccountId(), player:GetName()))
    player:SendBroadcastMessage(
        ("|cff40ff40Thanks for supporting hosting! Cosmetic delivered: %s|r"):format(name))
    return true
end

-- ----------------------------------------------------------------------
-- 4. Example wiring: a GM command ".perk <itemEntry>" used by your
--    donation-fulfilment workflow. Even staff get blocked from granting
--    non-cosmetics through this path.
-- ----------------------------------------------------------------------
local function onCommand(event, player, command)
    local entry = command:match("^perk%s+(%d+)$")
    if entry then
        SafeGrantPerk(player, tonumber(entry), 1)
        return false -- consume the command
    end
end

RegisterPlayerEvent(42, onCommand) -- 42 = PLAYER_EVENT_ON_COMMAND

audit("no-pay-to-win guardrail loaded; cosmetic allow-list active")
