-- ============================================================================
-- Lesson 14 — Cutscenes & Cinematics
-- COMPLETE END-TO-END WALKTHROUGH: "The Betrayal at Goldshire"
-- ----------------------------------------------------------------------------
-- Scenario carried all the way through:
--   The player turns IN the quest "Whispers in the Inn" (id 800050) to an NPC
--   (Innkeeper, entry 6741). On turn-in, a private cinematic plays:
--     1. Player is letterboxed, rooted, and stripped of client control.
--     2. A hooded villain (entry 900400) is summoned in a PRIVATE phase and
--        walks up to the player.
--     3. The villain yells a localized line from creature_text, roars (emote),
--        casts a visible spell, and a music sting plays only for the watcher.
--     4. Control is returned, phase restored, actor despawned, reward message.
--     5. A safety-net release guarantees the player is NEVER left frozen.
--
-- Expected in-game result: black bars appear, you cannot move, the villain
-- strides up, yells in red, roars, casts, a sting plays, then the bars vanish,
-- you regain control, and "|cffffd700A shadow falls over Goldshire...|r"
-- prints in chat. Total scene length ~9s, hard safety release at 15s.
--
-- SETUP REQUIRED BEFORE THIS RUNS (see the lesson "worked example" section):
--   1) creature_template row for entry 900400 (the villain) — lesson 04.
--   2) A turn-in quest, id 800050, with the Innkeeper (6741) as ender — lesson 06.
--   3) A creature_text row, group 0 for entry 900400 (the yell) — lesson 08.
--        AzerothCore: table `creature_text`
--        TrinityCore: table `creature_text` (same name; column `BroadcastTextId`
--                     optional; AC has no BroadcastTextId requirement)
--   4) Apply this file to lua_scripts/ then `.reload eluna`.
-- ============================================================================

local QUEST_TURNIN  = 800050    -- quest whose TURN-IN starts the scene (lesson 06)
local VILLAIN       = 900400    -- creature_template entry of the actor (lesson 04)
local DOOM_SPELL    = 12654     -- a visible spell the villain casts (lesson 09)
local STING_SOUND   = 8585      -- SoundEntries.dbc id, watcher-only sting (lesson 10)
local CTEXT_GROUP   = 0         -- creature_text group id for the villain's yell (lesson 08)
local SCENE_PHASE   = 2         -- private phase so only this player sees the show (lesson 13)

-- Event id constants (Eluna). These match both AzerothCore and TrinityCore Eluna:
local QUEST_EVENT_ON_REWARD = 1   -- CREATURE/PLAYER quest reward hook id varies by binder;
                                  -- we use the player-quest-complete event below instead.
local PLAYER_EVENT_ON_QUEST_COMPLETE = 32   -- PLAYER_EVENT_ON_QUEST_COMPLETE (turn-in)
-- NOTE: 31 = ON_QUEST_ACCEPT, 32 = ON_QUEST_COMPLETE. Verify against your build's
-- LuaEngine/PlayerHooks enum if a hook never fires (see Troubleshooting in the lesson).

-- A single release helper used by BOTH the normal end beat and the safety net.
-- Idempotent: calling it twice does no harm.
local function ReleasePlayer(player, originalPhase)
    if not player then return end
    player:SetRooted(false)
    if player.SetClientControl then player:SetClientControl(player, 1) end
    player:SetCinematicMode(false)
    if originalPhase then player:SetPhaseMask(originalPhase, true) end
end

RegisterPlayerEvent(PLAYER_EVENT_ON_QUEST_COMPLETE, function(event, player, quest)
    if quest ~= QUEST_TURNIN then return end

    -- "Play once" guard so a buggy re-fire can't stack two scenes (lesson 13/05).
    if player:GetData("scene_betrayal") == 1 then return end
    player:SetData("scene_betrayal", 1)

    -- ---- private phase ----
    local originalPhase = player:GetPhaseMask()
    player:SetPhaseMask(SCENE_PHASE, true)

    -- ---- take control (all three locks) ----
    player:SetCinematicMode(true)
    player:SetRooted(true)
    if player.SetClientControl then player:SetClientControl(player, 0) end

    -- ---- summon the actor into the SAME phase ----
    local px, py, pz, po = player:GetX(), player:GetY(), player:GetZ(), player:GetO()
    local villain = player:SummonCreature(VILLAIN, px + 15, py, pz, po + 3.14, 8, 30000)
    if villain then
        villain:SetPhaseMask(SCENE_PHASE, true)
        villain:SetFacing(po + 3.14)
    end

    -- ---- timeline (each beat is a one-shot delayed event; repeats = 1) ----
    -- 0.5s: villain walks toward the player
    player:RegisterEvent(function()
        if villain then villain:MoveTo(1, px + 4, py, pz, true) end
    end, 500, 1)

    -- 2.5s: localized yell from creature_text + a roar emote
    player:RegisterEvent(function()
        if villain then
            villain:SendCreatureText(CTEXT_GROUP, player)  -- localizable, the SHIP-IT way
            villain:Emote(25)                              -- 25 = ONESHOT_ROAR
        end
    end, 2500, 1)

    -- 4.5s: music sting, watcher only
    player:RegisterEvent(function()
        player:PlayDirectSound(STING_SOUND, player)
    end, 4500, 1)

    -- 6.0s: threat line + visible spell
    player:RegisterEvent(function()
        if villain then
            villain:SendUnitYell("This ends now!", 0)        -- 0 = LANG_UNIVERSAL
            villain:CastSpell(player, DOOM_SPELL, true)        -- triggered = instant, free
        end
    end, 6000, 1)

    -- 9.0s: normal end — release, restore phase, despawn, payoff
    player:RegisterEvent(function()
        ReleasePlayer(player, originalPhase)
        if villain then villain:DespawnOrUnsummon(0) end
        player:SendBroadcastMessage("|cffffd700A shadow falls over Goldshire...|r")
    end, 9000, 1)

    -- 15.0s: SAFETY NET — runs no matter what; guarantees the player is freed
    -- even if the 9s beat threw an error or the player desynced.
    player:RegisterEvent(function()
        ReleasePlayer(player, originalPhase)
        if villain then villain:DespawnOrUnsummon(0) end
    end, 15000, 1)
end)
