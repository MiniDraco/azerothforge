--[[
  41-growth-onboarding.lua
  ---------------------------------------------------------------------------
  Eluna script (AzerothCore mod-eluna / TrinityCore Eluna) that turns the
  "first hour" from a make-or-break gamble into a guided, welcoming experience.
  The first hour is the single biggest lever on retention - see Lesson 41.

  What this does:
    1. On a BRAND-NEW character's first login: whisper a warm welcome, point them
       at /commands, the Discord, and the voting page, and mail a small starter kit.
    2. Periodically broadcast a friendly tip + a nudge to vote (the growth loop).
    3. On level-up milestones (10/20/40/60/70/80): celebrate so progress feels seen.
    4. A .vote-style note so players know voting helps the realm.

  Load: drop this in your Eluna lua_scripts/ folder and reload with `reload eluna`.
  Tune every CONFIG value to your realm. Keep rewards modest - a starter kit is a
  handshake, not a power-leveling shortcut.
  ---------------------------------------------------------------------------
]]

-- ===== CONFIG ==============================================================
local CONFIG = {
  DISCORD_INVITE   = "https://discord.gg/your-invite",
  WEBSITE_URL      = "https://yourrealm.example",
  VOTE_URL         = "https://yourrealm.example/vote",

  -- Starter kit mailed on first login (itemId = count). Keep it small & useful:
  -- e.g. a hearthstone-friendly bag + a few potions. Edit to taste.
  STARTER_KIT = {
    [4500] = 1,   -- Traveler's Backpack (16-slot bag) - quality-of-life, not power
    [858]  = 5,   -- Lesser Healing Potion
  },
  STARTER_COPPER   = 50000,   -- 5 gold to ease the early grind (0 to disable)

  -- Broadcast a rotating tip + vote nudge every N minutes.
  BROADCAST_MINUTES = 30,

  -- Set false on a hardcore/Blizzlike realm where you want zero handouts.
  GIVE_STARTER_KIT  = true,
}

-- Rotating broadcast tips. The last line keeps the voting loop turning.
local TIPS = {
  "Tip: Join us on Discord for events, help, and changelogs: " .. CONFIG.DISCORD_INVITE,
  "Tip: New here? Type .commands or ask in chat - the community is friendly.",
  "Tip: Stuck? A GM is usually reachable on Discord: " .. CONFIG.DISCORD_INVITE,
  "Love the realm? Vote daily to help new players find us: " .. CONFIG.VOTE_URL,
}
local tipIndex = 1

-- ===== 1. FIRST-LOGIN WELCOME ==============================================
-- A character is "new" if it has effectively no /played time yet. GetTotalPlayedTime
-- is tiny (< 60s) on a freshly created character's first login.
local function isFirstLogin(player)
  return player:GetTotalPlayedTime() < 60
end

local function onLogin(event, player)
  if not isFirstLogin(player) then
    -- Returning player: a brief, non-spammy welcome back.
    player:SendBroadcastMessage("|cff33ff99Welcome back, " .. player:GetName() .. "!|r")
    return
  end

  local name = player:GetName()
  player:SendBroadcastMessage("|cffffd000=====================================|r")
  player:SendBroadcastMessage("|cff33ff99Welcome to the realm, " .. name .. "!|r")
  player:SendBroadcastMessage("|cffffffffDiscord:|r " .. CONFIG.DISCORD_INVITE)
  player:SendBroadcastMessage("|cffffffffWebsite:|r " .. CONFIG.WEBSITE_URL)
  player:SendBroadcastMessage("|cffffffffVote daily to help us grow:|r " .. CONFIG.VOTE_URL)
  player:SendBroadcastMessage("|cffffd000Type .commands for help. Have fun!|r")
  player:SendBroadcastMessage("|cffffd000=====================================|r")

  if CONFIG.GIVE_STARTER_KIT then
    -- Mail (don't force into bags) so it works even if inventory is full.
    -- SendMail signature differs slightly across Eluna builds; this uses the
    -- common form: SendMail(senderType, senderGuidLow, subject, text, money, cod, delay, items{})
    for itemId, count in pairs(CONFIG.STARTER_KIT) do
      player:SendMail(0, 0, "Welcome to the realm!",
        "A small starter kit from the team. See you out there!",
        0, 0, 0, {[itemId] = count})
    end
    if CONFIG.STARTER_COPPER > 0 then
      player:SendMail(0, 0, "Welcome gold",
        "A little coin to get you started.", CONFIG.STARTER_COPPER, 0, 0, {})
    end
  end
end

-- ===== 2. LEVEL MILESTONE CELEBRATIONS =====================================
-- Make progression visible. A small, public "grats" is cheap and sticky.
local MILESTONES = { [10]=true, [20]=true, [40]=true, [60]=true, [70]=true, [80]=true }

local function onLevelChange(event, player, oldLevel)
  local lvl = player:GetLevel()
  if MILESTONES[lvl] then
    -- Personal cheer:
    player:SendBroadcastMessage(
      "|cff33ff99Milestone! You reached level " .. lvl .. ". Keep going!|r")
    -- Optional realm-wide shout for the big ones (cap the level to avoid spam):
    if lvl >= 60 then
      SendWorldMessage("|cffffd000" .. player:GetName()
        .. " just hit level " .. lvl .. "! Grats from the realm.|r")
    end
  end
end

-- ===== 3. ROTATING BROADCAST (tips + vote nudge) ===========================
local function broadcastTip()
  SendWorldMessage("|cff00ccff[Realm]|r " .. TIPS[tipIndex])
  tipIndex = tipIndex + 1
  if tipIndex > #TIPS then tipIndex = 1 end
end

-- ===== REGISTER EVENTS =====================================================
RegisterPlayerEvent(3,  onLogin)        -- 3  = PLAYER_EVENT_ON_LOGIN
RegisterPlayerEvent(13, onLevelChange)  -- 13 = PLAYER_EVENT_ON_LEVEL_CHANGE

-- CreateLuaEvent(func, delay_ms, repeats[0=forever]) - the broadcast heartbeat.
CreateLuaEvent(broadcastTip, CONFIG.BROADCAST_MINUTES * 60 * 1000, 0)

print("[41-growth] onboarding & retention script loaded.")
