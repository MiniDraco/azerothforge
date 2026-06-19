-- ==================================================================
--  EXAMPLE - Gossip "utility NPC": teleporter + buffer
--  Engine: Eluna (mod-eluna on AzerothCore, built-in on TrinityCore)
--
--  APPLY:
--    1) put this file in your server's  lua_scripts/  folder
--       (ModKit authors edit it in  20-source/lua/  and build.ps1
--        copies it to  server-deploy/lua/  -> lua_scripts/).
--    2) make sure a creature_template with entry 900200 exists and
--       has  npcflag = 1  (gossip) so the talk bubble appears.
--    3) in the worldserver console / in-game as GM:
--         .reload eluna
--         .npc add 900200          (spawns it where you stand)
--    4) right-click the NPC to open the menu.
-- ==================================================================

local NPC = 900200   -- your creature_template entry (needs npcflag = 1)

-- menu intids (any unique numbers you choose)
local OPT_DALARAN = 1
local OPT_BUFF    = 2
local OPT_CLOSE   = 99

local function OnGossipHello(event, player, creature)
    player:GossipMenuAddItem(0, "Teleport me to Dalaran", 0, OPT_DALARAN)
    player:GossipMenuAddItem(0, "Buff me up",             0, OPT_BUFF)
    player:GossipMenuAddItem(0, "Nevermind",              0, OPT_CLOSE)
    player:GossipSendMenu(1, creature)   -- 1 = a default gossip text id
end

local function OnGossipSelect(event, player, creature, sender, intid)
    if intid == OPT_DALARAN then
        -- SERVER-SIDE GATE: don't teleport someone who is in combat
        if player:IsInCombat() then
            player:SendBroadcastMessage("|cffff0000You can't do that in combat.|r")
        else
            player:Teleport(571, 5807.0, 588.0, 660.0, 1.6)   -- mapId, x, y, z, o (Dalaran)
        end
    elseif intid == OPT_BUFF then
        player:CastSpell(player, 48162, true)   -- Power Word: Fortitude (Rank 8) - example
        player:CastSpell(player, 48073, true)   -- Divine Spirit (Rank 5)        - example
        player:SendBroadcastMessage("|cff00ff00You feel emboldened!|r")
    end
    player:GossipComplete()   -- closes the window
end

-- Gossip events register on a CREATURE ENTRY (not a global player event):
RegisterCreatureGossipEvent(NPC, 1, OnGossipHello)    -- 1 = GOSSIP_EVENT_ON_HELLO
RegisterCreatureGossipEvent(NPC, 2, OnGossipSelect)   -- 2 = GOSSIP_EVENT_ON_SELECT
