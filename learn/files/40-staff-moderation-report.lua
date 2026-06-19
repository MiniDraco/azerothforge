--[[ =====================================================================
  40-staff-moderation-report.lua
  An Eluna in-game PLAYER REPORT command for 3.3.5 (AzerothCore/TrinityCore).

  Players type:  .report <player> <reason...>
  The script:
    * validates input (server-authoritative -- never trust the client blob)
    * rate-limits each reporter (anti-spam: 1 report / 60s)
    * writes the report to a custom `player_reports` table
    * pings every online GM (gmlevel >= 1) with a live alert
    * confirms to the reporter

  Eluna setup: drop in lua_scripts/. See [Eluna Scripting](#05-lua).
  Requires the table below (run once against the CHARACTERS DB):

    CREATE TABLE IF NOT EXISTS player_reports (
      id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
      reporter_acc INT UNSIGNED, reporter_name VARCHAR(24),
      target_name VARCHAR(24), reason VARCHAR(500),
      map INT, zone INT, x FLOAT, y FLOAT, z FLOAT,
      created TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      handled TINYINT DEFAULT 0, handled_by VARCHAR(32)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

  AzerothCore vs TrinityCore: WorldDBQuery / CharDBExecute exist on both
  via Eluna; the table belongs in the CHARACTERS DB, so use CharDBExecute.
===================================================================== ]]

local COOLDOWN  = 60          -- seconds between reports per player
local MIN_GMLVL = 1           -- who gets the alert
local lastReport = {}         -- [accountId] = os.time()

-- escape single quotes so reasons can't break the SQL (server-authoritative)
local function esc(s)
    return (tostring(s):gsub("'", "''"))
end

local function OnReport(event, player, command)
    -- command arrives WITHOUT the leading dot, e.g. "report Bob spamming gold"
    local verb, rest = command:match("^(%S+)%s*(.*)$")
    if not verb or verb:lower() ~= "report" then
        return true  -- not ours -> let the core handle it
    end

    local target, reason = rest:match("^(%S+)%s+(.+)$")
    if not target or not reason or #reason < 3 then
        player:SendBroadcastMessage("|cffff4040Usage:|r .report <player> <reason> (reason 3+ chars)")
        return false
    end

    -- rate limit
    local acc = player:GetAccountId()
    local now = os.time()
    if lastReport[acc] and (now - lastReport[acc]) < COOLDOWN then
        local wait = COOLDOWN - (now - lastReport[acc])
        player:SendBroadcastMessage(("|cffff4040Slow down -- you can report again in %ds.|r"):format(wait))
        return false
    end
    lastReport[acc] = now

    -- persist (CHARACTERS db)
    local x, y, z = player:GetX(), player:GetY(), player:GetZ()
    CharDBExecute(string.format(
        "INSERT INTO player_reports (reporter_acc,reporter_name,target_name,reason,map,zone,x,y,z) "..
        "VALUES (%d,'%s','%s','%s',%d,%d,%f,%f,%f)",
        acc, esc(player:GetName()), esc(target), esc(reason),
        player:GetMapId(), player:GetZoneId(), x, y, z))

    -- alert online staff
    local msg = ("|cffffb454[REPORT]|r %s reported %s: %s"):format(
        player:GetName(), target, reason)
    for _, gm in pairs(GetPlayersInWorld()) do
        if gm:GetGMRank() and gm:GetGMRank() >= MIN_GMLVL then
            gm:SendBroadcastMessage(msg)
        end
    end

    player:SendBroadcastMessage("|cff40ff40Report sent to staff. Thank you.|r")
    return false  -- swallow the command so it isn't echoed as "unknown"
end

-- PLAYER_EVENT_ON_COMMAND = 42
RegisterPlayerEvent(42, OnReport)

-- Optional: a GM command ".reports" to list the open queue in-game.
local function OnGmReports(event, player, command)
    if command:lower() ~= "reports" then return true end
    if (player:GetGMRank() or 0) < MIN_GMLVL then return true end
    local q = CharDBQuery("SELECT id,reporter_name,target_name,reason FROM player_reports WHERE handled=0 ORDER BY id DESC LIMIT 10")
    if not q then
        player:SendBroadcastMessage("|cff40ff40No open reports.|r")
        return false
    end
    repeat
        player:SendBroadcastMessage(("#%d %s -> %s : %s"):format(
            q:GetUInt32(0), q:GetString(1), q:GetString(2), q:GetString(3)))
    until not q:NextRow()
    return false
end
RegisterPlayerEvent(42, OnGmReports)
