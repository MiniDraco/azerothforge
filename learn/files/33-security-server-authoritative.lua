-- ============================================================================
-- 33-security-server-authoritative.lua  (Eluna, AzerothCore / TrinityCore)
-- The single most important security pattern: NEVER trust the client.
-- Two contrasting "claim a vote reward" handlers — the WRONG way and the
-- RIGHT way — plus a tiny honeypot GM-detection trap.
-- ============================================================================

local ITEM_REWARD   = 37711   -- the item we grant for voting
local REWARD_GOLD   = 50 * 10000   -- 50 gold, in copper (1g = 10000c)
local VOTE_VAR      = "vote_reward_claimed"   -- per-character flag

-- ----------------------------------------------------------------------------
-- ❌ WRONG: trusts a client-sent addon message. A forged packet claims forever.
--    Shown ONLY so you recognize the anti-pattern. DO NOT SHIP THIS.
-- ----------------------------------------------------------------------------
-- local function OnAddonMsg(event, player, msg, channel)
--     if msg == "GIVE_VOTE_REWARD" then          -- client just *said* so
--         player:AddItem(ITEM_REWARD, 1)         -- ...and we believed it.
--     end
-- end

-- ----------------------------------------------------------------------------
-- ✅ RIGHT: the SERVER owns the decision. We check a server-side record of the
--    vote, that the player is alive, eligible, and hasn't already claimed,
--    THEN grant. A forged packet changes nothing.
-- ----------------------------------------------------------------------------
local function HasUnclaimedVote(accountId)
    -- Read from a table YOUR vote callback writes to (server-side truth),
    -- not from anything the client sends. Adjust DB/table to your site.
    local q = CharDBQuery(string.format(
        "SELECT 1 FROM acore_characters.vote_pending WHERE account=%d LIMIT 1",
        accountId))
    return q ~= nil
end

local function ClaimVoteReward(player)
    -- 1) server-side eligibility, not client claims
    if not player:IsAlive() then
        player:SendBroadcastMessage("You must be alive to claim.")
        return
    end
    local acc = player:GetAccountId()
    if player:GetData(VOTE_VAR) then
        player:SendBroadcastMessage("Already claimed this reward.")
        return
    end
    if not HasUnclaimedVote(acc) then
        player:SendBroadcastMessage("No verified vote on record.")
        return
    end

    -- 2) grant, then 3) burn the record so it can't be replayed
    player:AddItem(ITEM_REWARD, 1)
    player:ModifyMoney(REWARD_GOLD)
    player:SetData(VOTE_VAR, true)
    CharDBExecute(string.format(
        "DELETE FROM acore_characters.vote_pending WHERE account=%d", acc))
    player:SendBroadcastMessage("Vote reward granted. Thank you!")
end

-- Hook it to a SERVER-controlled trigger (a gossip NPC), not a client message.
local NPC_VOTE_MASTER = 190010
local function OnGossipHello(event, player, creature)
    player:GossipMenuAddItem(0, "Claim my vote reward", 0, 1)
    player:GossipSendMenu(1, creature)
end
local function OnGossipSelect(event, player, creature, sender, intid)
    if intid == 1 then ClaimVoteReward(player) end
    player:GossipComplete()
end
RegisterCreatureGossipEvent(NPC_VOTE_MASTER, 1, OnGossipHello)
RegisterCreatureGossipEvent(NPC_VOTE_MASTER, 2, OnGossipSelect)

-- ----------------------------------------------------------------------------
-- Honeypot GM-detection: a hidden GameObject only a cheat tool (or a snooping
-- account) would ever reach/interact with. Legit players never see it.
-- Spawn the GO somewhere unreachable, then flag anyone who uses it.
-- ----------------------------------------------------------------------------
local HONEYPOT_GO = 195999
local function OnHoneypotUse(event, player, go)
    local name = player:GetName()
    -- log to console + DB; do NOT auto-ban (could be your own test) — alert.
    print(("[HONEYPOT] %s (acct %d) touched the trap GO!"):format(name, player:GetAccountId()))
    CharDBExecute(string.format(
        "INSERT INTO acore_characters.security_alerts(player,reason,ts) VALUES('%s','honeypot',NOW())",
        name))
end
RegisterGameObjectGossipEvent(HONEYPOT_GO, 1, OnHoneypotUse)
