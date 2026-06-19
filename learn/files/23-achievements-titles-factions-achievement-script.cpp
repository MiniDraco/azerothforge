// ============================================================================
// 23 - Achievements, Titles & Factions - C++ AchievementScript reward
// ----------------------------------------------------------------------------
// The COMPILED module path for granting a title / item / reputation when an
// achievement completes. Use this when you ship a module and want the logic
// versioned in source (instead of an achievement_reward SQL row or Eluna).
//
// Pick ONE grant path per achievement: this C++ script, OR achievement_reward
// SQL, OR Eluna ON_ACHIEVEMENT. Doing more than one grants the reward twice.
//
// Drop into your module's src/, rebuild the module, restart worldserver.
// See lesson 16 (Modules & Packaging) for the module scaffold + build steps.
//
// !!! AzerothCore and TrinityCore differ in the hook class, signature, include
// paths and registration macro. BOTH are shown - keep the block for YOUR core.
// ============================================================================

// ----------------------------------------------------------------------------
//                              AZEROTHCORE
// ----------------------------------------------------------------------------
#if defined(AZEROTHCORE)   // pseudo-guard; in practice just keep one file

#include "ScriptMgr.h"
#include "Player.h"
#include "AchievementMgr.h"
#include "DBCStores.h"

static constexpr uint32 ACHIEVEMENT_ID = 9000;   // Achievement.dbc id
static constexpr uint32 TITLE_MASK     = 200;    // CharTitles.dbc Mask_ID
static constexpr uint32 REWARD_ITEM    = 90060;  // item_template entry
static constexpr uint32 FACTION_ID     = 2100;   // Faction.dbc id

class cheeky_achievement_reward : public AchievementScript
{
public:
    cheeky_achievement_reward() : AchievementScript("cheeky_achievement_reward") { }

    // Fires server-side the moment the core records a completion.
    void OnAchiComplete(Player* player, AchievementEntry const* achievement) override
    {
        if (!player || !achievement || achievement->ID != ACHIEVEMENT_ID)
            return;

        // 1) Grant the title (makes it KNOWN; player still selects it to display)
        if (CharTitlesEntry const* title = sCharTitlesStore.LookupEntry(TITLE_MASK))
            player->SetTitle(title);

        // 2) Mail / give the item
        player->AddItem(REWARD_ITEM, 1);

        // 3) Optionally bump reputation
        if (FactionEntry const* faction = sFactionStore.LookupEntry(FACTION_ID))
            player->GetReputationMgr().ModifyReputation(faction, 500);

        ChatHandler(player->GetSession()).PSendSysMessage("The Cheeky Vanguard salutes you!");
    }
};

// Force-grant an achievement from anywhere (e.g. a custom command/quest hook):
//   player->CompletedAchievement(sAchievementStore.LookupEntry(ACHIEVEMENT_ID));

void Addmod_cheeky_achievementScripts()   // call this from your module loader
{
    new cheeky_achievement_reward();
}

#endif  // AZEROTHCORE

// ----------------------------------------------------------------------------
//                              TRINITYCORE
// ----------------------------------------------------------------------------
#if defined(TRINITYCORE)

#include "ScriptMgr.h"
#include "Player.h"
#include "DBCStores.h"

// TrinityCore exposes the completion hook on PlayerScript (3.3.5 branch):
//   void OnAchievementComplete(Player* player, AchievementEntry const* achievement)
class cheeky_achievement_reward_tc : public PlayerScript
{
public:
    cheeky_achievement_reward_tc() : PlayerScript("cheeky_achievement_reward_tc") { }

    void OnAchievementComplete(Player* player, AchievementEntry const* achievement) override
    {
        if (!player || !achievement || achievement->ID != 9000)
            return;

        if (CharTitlesEntry const* title = sCharTitlesStore.LookupEntry(200))
            player->SetTitle(title);

        player->AddItem(90060, 1);

        if (FactionEntry const* faction = sFactionStore.LookupEntry(2100))
            player->GetReputationMgr().ModifyReputation(faction, 500);
    }
};

// Force-grant on TrinityCore:
//   player->CompletedAchievement(sAchievementMgr->GetAchievement(9000));

void AddSC_cheeky_achievement_reward()    // standard TC AddSC_ entry point
{
    new cheeky_achievement_reward_tc();
}

#endif  // TRINITYCORE

// ============================================================================
// NOTES
//  - SetTitle() makes the title KNOWN. To force it ACTIVE (shown over the head)
//    you also set the chosen-title field; usually you let the player pick it.
//  - Method names move between core revisions. If the build errors on
//    OnAchiComplete / OnAchievementComplete, grep your core's ScriptMgr.h for
//    the current AchievementScript / PlayerScript virtual signatures.
//  - After editing: rebuild the MODULE target + restart worldserver. C++ is
//    never hot-reloadable (.reload does NOT apply) - see lesson 01 / 16.
// ============================================================================
