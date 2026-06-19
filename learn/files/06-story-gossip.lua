-- =============================================================================
-- 06-story-gossip.lua  —  WoW-ModKit Lesson 06 (Quests & Story)
-- =============================================================================
-- Story-aware gossip + scripted beats for Scout Brakka (NPC 900200).
-- The NPC's dialogue and behavior CHANGE based on where the player is in the
-- "The Cheeky Pack" questline (quests 800010 / 800011 / 800012).
--
-- HOW TO APPLY:
--   * AzerothCore (with Eluna / mod-eluna): drop this file into your Eluna
--     scripts folder (e.g. lua_scripts/) and either restart worldserver or run:
--         .reload eluna
--   * TrinityCore (Eluna build): same — place under lua_scripts/ and .reload eluna.
--
-- GetQuestStatus return values (Eluna, 3.3.5):
--   0 = NONE        (player has not taken it / not eligible)
--   1 = COMPLETE    (objectives done, not yet turned in)   -- some cores: 1=COMPLETE
--   2 = UNAVAILABLE
--   3 = INCOMPLETE  (taken, objectives in progress)
--   4 = AVAILABLE
--   5 = REWARDED    (already turned in)
--   (Constant values can vary slightly by core/version — verify on YOUR core,
--    or use player:HasQuest()/player:GetQuestStatus() and print to confirm.)
-- =============================================================================

local NPC      = 900200
local Q_CULL   = 800010   -- Culling the Pack
local Q_TRAIL  = 800011   -- The Alpha's Trail
local Q_DEN    = 800012   -- Den of the Dire

-- Eluna quest-status constants (kept as locals so the logic reads clearly).
local INCOMPLETE = 3
local COMPLETE   = 1
local REWARDED   = 5

-- ---------------------------------------------------------------------------
-- Gossip narration that reacts to quest progress.
-- ---------------------------------------------------------------------------
local function OnGossipHello(event, player, creature)
    -- Finale in progress: give an atmospheric line and a hint.
    if player:GetQuestStatus(Q_DEN) == INCOMPLETE then
        creature:SendUnitSay("The den lies to the north, $N. The alpha is no ordinary beast.", 0)

    -- They've broken the pack: celebrate.
    elseif player:GetQuestStatus(Q_DEN) == REWARDED then
        creature:SendUnitYell("You did it! The pack is broken and the camp can breathe again!", 0)

    -- Mid-chain flavor.
    elseif player:GetQuestStatus(Q_TRAIL) == INCOMPLETE then
        creature:SendUnitSay("Those fangs will read the alpha's trail. Keep at it.", 0)

    elseif player:GetQuestStatus(Q_CULL) == INCOMPLETE then
        creature:SendUnitSay("Eight wolves, $N. Send the pack a message.", 0)
    end

    -- Always offer the standard quest/gossip menu after the flavor line.
    player:GossipComplete()
end

-- ---------------------------------------------------------------------------
-- Scripted beat: when the player ACCEPTS the finale, spawn an ambush so the
-- den feels dangerous. (QUEST_EVENT_ON_QUEST_ACCEPT.)
-- ---------------------------------------------------------------------------
local function OnQuestAccept(event, player, creature, quest)
    if quest == Q_DEN then
        creature:SendUnitYell("Then go — but you will not walk in unopposed!", 0)
        local x, y, z, o = player:GetLocation()
        -- Spawn two wolf adds near the player as a sendoff ambush.
        player:SpawnCreature(900100, x + 3, y + 3, z, o, 8, 60000) -- TEMPSUMMON_TIMED_DESPAWN, 60s
        player:SpawnCreature(900100, x - 3, y - 3, z, o, 8, 60000)
    end
end

-- ---------------------------------------------------------------------------
-- Scripted beat: when the finale is TURNED IN, a short victory cinematic.
-- (QUEST_EVENT_ON_QUEST_REWARD.)
-- ---------------------------------------------------------------------------
local function OnQuestReward(event, player, creature, quest)
    if quest == Q_DEN then
        creature:SendUnitYell("The Dire Alpha is dead! $N, the camp owes you a debt.", 0)
        -- Optional flair: a brief emote / aura could go here.
    end
end

RegisterCreatureGossipEvent(NPC, 1, OnGossipHello)      -- 1 = GOSSIP_EVENT_ON_HELLO
RegisterCreatureEvent(NPC, 32, OnQuestAccept)           -- 32 = CREATURE_EVENT_ON_QUEST_ACCEPT
RegisterCreatureEvent(NPC, 34, OnQuestReward)           -- 34 = CREATURE_EVENT_ON_QUEST_REWARD
-- =============================================================================
-- NOTE: Eluna event-ID numbers differ between Eluna builds. If a hook does not
-- fire, print the event id you actually receive, or use the named constants
-- shipped with your Eluna (e.g. CREATURE_EVENT_ON_QUEST_ACCEPT). The gossip
-- hook (GOSSIP_EVENT_ON_HELLO = 1) is stable across builds.
-- =============================================================================
