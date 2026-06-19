/* ==================================================================
 *  EXAMPLE - PlayerScript hooks (C++ core script)
 *  Core: AzerothCore (3.3.5a) - TrinityCore API is the same shape.
 *
 *  WHAT IT DOES
 *    A global PlayerScript (no creature involved) that reacts to
 *    player lifecycle / gameplay events:
 *      - OnLogin:  welcome whisper + a one-time announce
 *      - OnPVPKill: award a custom "honor token" item, server-side
 *      - OnLevelChanged: announce dings at milestone levels
 *
 *    PlayerScript is how you add server-wide systems (a kill-streak
 *    tracker, a daily-login reward, a global buff on login) WITHOUT
 *    touching any single creature.
 *
 *  WHERE TO PUT IT (recommended: a module)
 *    modules/mod-cheeky/src/cheeky_player.cpp
 *    register AddSC_cheeky_player() from the module loader.
 *    In-core alternative: src/server/scripts/Custom/.
 *
 *  BUILD: re-run CMake -> compile -> restart worldserver (no hot reload).
 *
 *  VERIFY
 *    log a character in (whisper appears), kill an enemy player
 *    on a PvP realm/duel-flagged target, /level up - watch the logs
 *    and the player's bags for the token.
 *
 *  SECURITY NOTE (see lesson 33-security)
 *    All rewards here are decided and granted SERVER-SIDE. Never grant
 *    an item/currency because a client packet asked for it - validate
 *    the condition in C++ and hand out the reward yourself.
 * ================================================================== */

#include "ScriptMgr.h"
#include "Player.h"
#include "Chat.h"

enum CheekyPlayerConsts
{
    ITEM_HONOR_TOKEN = 900200,   // a custom item you created (lesson 03)
    TOKEN_COUNT      = 1
};

class cheeky_player : public PlayerScript
{
public:
    // the string is just a label shown in logs / .reload output
    cheeky_player() : PlayerScript("cheeky_player") { }

    void OnLogin(Player* player) override
    {
        ChatHandler(player->GetSession()).PSendSysMessage(
            "Welcome back, %s! The pack remembers you.",
            player->GetName().c_str());
    }

    // fired when this player kills another player
    void OnPVPKill(Player* killer, Player* /*killed*/) override
    {
        // server decides the reward - the client never asked for it
        killer->AddItem(ITEM_HONOR_TOKEN, TOKEN_COUNT);
        ChatHandler(killer->GetSession()).PSendSysMessage(
            "A trophy for the hunt: +%u honor token.", TOKEN_COUNT);
    }

    void OnLevelChanged(Player* player, uint8 oldLevel) override
    {
        uint8 newLevel = player->GetLevel();
        if (newLevel > oldLevel && (newLevel == 60 || newLevel == 80))
        {
            char msg[128];
            snprintf(msg, sizeof(msg),
                "|cff00ff00%s has reached level %u!|r",
                player->GetName().c_str(), newLevel);
            sWorld->SendServerMessage(SERVER_MSG_STRING, msg);
        }
    }
};

void AddSC_cheeky_player()
{
    new cheeky_player();          // ScriptMgr owns it after construction
}
