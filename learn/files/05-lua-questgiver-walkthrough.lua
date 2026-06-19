-- =====================================================================
-- 05-lua-questgiver-walkthrough.lua
-- COMPLETE END-TO-END EXAMPLE: a custom "Wolf Bounty" gossip quest-giver.
--
-- Scenario: a custom NPC (entry 900300) offers a repeatable daily bounty.
-- Player talks to it -> accepts a "kill 5 wolves" task -> the NPC tracks
-- the kills in a Lua table -> once 5 are killed, talking to the NPC again
-- mails a gold + Emblem reward, with a once-per-day claim guard backed by a
-- characters-DB table.
--
-- PREREQUISITES (run the SQL in the lesson FIRST):
--   * creature_template entry 900300 exists, npcflag = 1 (gossip)
--   * the wolf you count kills on is entry 900100 (the Cheeky Dire Wolf)
--   * table char_wolf_bounty exists in the CHARACTERS db (see lesson SQL)
--
-- Drop in lua_scripts/, then `.reload eluna`.
-- =====================================================================

local NPC          = 900300        -- the bounty-giver NPC (npcflag = 1)
local WOLF         = 900100        -- creature we count kills of
local NEEDED       = 5             -- kills required
local REWARD_ITEM  = 49426         -- Emblem of Frost (example)
local REWARD_GOLD  = 50000         -- 5g in copper
local STATIONERY   = 61            -- normal mail skin

-- in-memory kill counter, keyed by player low GUID
local kills = {}

-- ---------- count wolf kills (ON_KILL_CREATURE = player event 7) ----------
local function OnKill(event, player, creature)
    if creature:GetEntry() ~= WOLF then return end
    local g = player:GetGUIDLow()
    kills[g] = (kills[g] or 0) + 1
    if kills[g] <= NEEDED then
        player:SendBroadcastMessage(string.format(
            "|cffffff00Wolf Bounty: %d / %d|r", math.min(kills[g], NEEDED), NEEDED))
    end
end
RegisterPlayerEvent(7, OnKill)

-- ---------- has this character already claimed today? --------------------
local function ClaimedToday(guidLow)
    local q = CharDBQuery(string.format(
        "SELECT 1 FROM char_wolf_bounty WHERE guid = %d AND claim_date = CURDATE()", guidLow))
    return q ~= nil
end

local function StampClaim(guidLow)
    CharDBExecute(string.format(
        "REPLACE INTO char_wolf_bounty (guid, claim_date) VALUES (%d, CURDATE())", guidLow))
end

-- ---------- gossip menu (GOSSIP_ON_HELLO = 1) ----------------------------
local function OnHello(event, player, creature)
    local g = player:GetGUIDLow()
    local done = (kills[g] or 0) >= NEEDED

    if ClaimedToday(g) then
        player:GossipMenuAddItem(0, "You have already claimed today's bounty.", 0, 99)
    elseif done then
        player:GossipMenuAddItem(4, "Claim my reward!", 0, 1)   -- icon 4 = gold/interact
    else
        player:GossipMenuAddItem(0, string.format(
            "Hunt wolves for me (%d/%d).", (kills[g] or 0), NEEDED), 0, 2)
    end
    player:GossipMenuAddItem(0, "Nevermind", 0, 99)
    player:GossipSendMenu(1, creature)
end

-- ---------- gossip select (GOSSIP_ON_SELECT = 2) -------------------------
local function OnSelect(event, player, creature, sender, intid)
    local g = player:GetGUIDLow()
    if intid == 1 then                       -- claim
        if ClaimedToday(g) then
            player:SendBroadcastMessage("|cffff0000Already claimed today.|r")
        elseif (kills[g] or 0) >= NEEDED then
            StampClaim(g)
            kills[g] = 0
            player:SendMail("Wolf Bounty", "The pack thins. Here is your pay.",
                g, STATIONERY, 0, REWARD_GOLD, 0, REWARD_ITEM, 1)
            player:SendBroadcastMessage("|cff00ff00Reward mailed! Come back tomorrow.|r")
        else
            player:SendBroadcastMessage("|cffff0000You haven't killed enough wolves.|r")
        end
    elseif intid == 2 then                   -- accept the hunt
        kills[g] = kills[g] or 0
        player:SendBroadcastMessage(string.format(
            "|cffffff00Kill %d wolves, then return to me.|r", NEEDED))
    end
    player:GossipComplete()
end

RegisterCreatureGossipEvent(NPC, 1, OnHello)
RegisterCreatureGossipEvent(NPC, 2, OnSelect)

print(string.format("[WolfBounty] loaded: NPC %d counts kills of %d", NPC, WOLF))
