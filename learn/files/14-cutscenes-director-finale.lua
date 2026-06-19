-- ==================================================================
--  EXAMPLE - "Director" cutscene in Eluna (Approach A)
--  Engine: Eluna (AzerothCore / TrinityCore)
--
--  A full worked finale scene: when a player accepts the finale quest
--  we letterbox + freeze them, summon a villain into the player's PHASE
--  (so nobody else sees the show), choreograph the villain with movement,
--  yells, a spell and a sound sting on a timeline of delayed events, then
--  hand control back, despawn the actor, and announce the result.
--
--  No client edits at all - this is 100% server-side and hot-reloadable.
--
--  APPLY:
--    1) drop this file in  lua_scripts/   (ModKit: 20-source/lua/ -> build.ps1).
--    2) the quest (FINALE) and villain creature_template (VILLAIN) must exist.
--    3) console / in-game GM:   .reload eluna
--    4) accept the finale quest to watch it fire.
--
--  KEY IDEA: player:RegisterEvent(fn, delayMs, repeats) builds the TIMELINE.
--    Every actor / control change is just another delayed event. The whole
--    "movie" is a list of (time -> do this). Always release control even if
--    something goes wrong, or the player is stuck rooted forever.
-- ==================================================================

local FINALE   = 800012     -- quest entry that starts the scene (lesson 06)
local VILLAIN  = 900400     -- creature_template entry of the actor (lesson 04)
local DOOM_SPELL = 12654    -- a visible spell the villain casts at the player
local STING_SOUND = 8585    -- a DBC SoundEntries id played to the watcher (lesson 10)

-- helper: safely release a player from cinematic lock (idempotent)
local function ReleasePlayer(player)
    if not player then return end
    player:SetRooted(false)
    if player.SetClientControl then player:SetClientControl(player, 1) end  -- 1 = control ON
    player:SetCinematicMode(false)        -- drop the letterbox bars
end

RegisterPlayerEvent(31, function(event, player, quest)   -- 31 = ON_QUEST_ACCEPT
    if quest ~= FINALE then return end

    -- 0) make this player their own little phase so the scene is private.
    --    Anything we summon into the same phasemask is seen ONLY by them.
    local scenePhase = 2
    local originalPhase = player:GetPhaseMask()
    player:SetPhaseMask(scenePhase, true)

    -- 1) TAKE CONTROL: letterbox + freeze + remove client authority over the unit
    player:SetCinematicMode(true)         -- black cinematic bars top & bottom
    player:SetRooted(true)                -- can't move
    if player.SetClientControl then player:SetClientControl(player, 0) end  -- 0 = control OFF

    local px, py, pz, po = player:GetX(), player:GetY(), player:GetZ(), player:GetO()

    -- 2) SUMMON THE ACTOR into the scene phase, ~15y in front, facing the player.
    --    spawnType 8 = TEMPSUMMON_TIMED_DESPAWN; despawn after 30s as a safety net.
    local villain = player:SummonCreature(VILLAIN, px + 15, py, pz, po + 3.14, 8, 30000)
    if villain then
        villain:SetPhaseMask(scenePhase, true)
        villain:SetFacing(po + 3.14)
    end

    -- 3) THE TIMELINE - each beat is a delayed, single-shot event (ms, repeats=1)
    --    Beat 1 @0.5s: villain walks toward the player.
    player:RegisterEvent(function()
        if villain then villain:MoveTo(1, px + 4, py, pz, true) end
    end, 500, 1)

    --    Beat 2 @2.5s: first line + an emote.
    player:RegisterEvent(function()
        if villain then
            villain:SendUnitYell("So... you've come at last.", 0)   -- 0 = universal language
            villain:Emote(25)                                       -- 25 = EMOTE_ONESHOT_ROAR
        end
    end, 2500, 1)

    --    Beat 3 @4.5s: dramatic sound sting played only to the watcher.
    player:RegisterEvent(function()
        player:PlayDirectSound(STING_SOUND, player)   -- only this player hears it
    end, 4500, 1)

    --    Beat 4 @6.0s: the threat + a visible spell cast at the player.
    player:RegisterEvent(function()
        if villain then
            villain:SendUnitYell("This ends now!", 0)
            villain:CastSpell(player, DOOM_SPELL, true)  -- true = triggered (no cast time)
        end
    end, 6000, 1)

    --    Beat 5 @9.0s: RELEASE control, restore the real phase, announce.
    player:RegisterEvent(function()
        ReleasePlayer(player)
        player:SetPhaseMask(originalPhase, true)        -- back to the shared world
        if villain then villain:DespawnOrUnsummon(0) end
        player:SendBroadcastMessage("|cffffd700The battle for the village begins!|r")
    end, 9000, 1)

    -- 4) SAFETY NET: if the player logs out or the scene desyncs, a longer
    --    backstop event guarantees they are never left rooted.
    player:RegisterEvent(function()
        ReleasePlayer(player)
        player:SetPhaseMask(originalPhase, true)
    end, 15000, 1)
end)
