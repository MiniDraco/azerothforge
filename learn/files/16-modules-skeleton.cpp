// =============================================================================
// 16-modules-skeleton.cpp  —  WoW-ModKit Lesson 16
// The minimum C++ for your OWN AzerothCore module.
// =============================================================================
// A module is just a folder under modules/ that follows the layout AzerothCore
// expects. The build system auto-discovers any modules/mod-*/ folder, compiles
// the .cpp under its src/, runs its include script, and applies its SQL.
//
// FOLDER LAYOUT (create these by hand, or clone the official skeleton-module):
//
//   modules/mod-myfeature/
//   ├── CMakeLists.txt                  <- usually empty / boilerplate; tells
//   │                                      CMake this dir is a module
//   ├── README.md
//   ├── conf/
//   │   └── myfeature.conf.dist         <- your config keys (copied to .conf)
//   ├── data/sql/
//   │   ├── db-world/base/              <- auto-imported world DB SQL
//   │   └── db-characters/base/         <- auto-imported character DB SQL
//   └── src/
//       ├── myfeature_loader.cpp        <- declares Add<Module>Scripts()
//       └── myfeature.cpp               <- THIS FILE: your script(s)
//
// HOW TO APPLY:
//   1) drop the folder under modules/  (name MUST start with "mod-")
//   2) rebuild the core (see 16-modules-install.sh) — modules are compiled in.
//   3) restart worldserver; your SQL auto-imports, your conf.dist is copied.
//
// TrinityCore note: TrinityCore has NO module folder system. The equivalent is
// a C++ script registered in src/server/scripts/ and compiled with the core
// (see Lesson 20). The ScriptMgr hook style below is nearly identical, though.
// =============================================================================

#include "ScriptMgr.h"
#include "Player.h"
#include "Chat.h"
#include "Configuration/Config.h"

// ---- read a config key from myfeature.conf (default if missing) ----
class MyFeature_World : public WorldScript
{
public:
    MyFeature_World() : WorldScript("MyFeature_World") {}

    void OnAfterConfigLoad(bool /*reload*/) override
    {
        _enabled  = sConfigMgr->GetOption<bool>("MyFeature.Enable", true);
        _greeting = sConfigMgr->GetOption<std::string>("MyFeature.Greeting",
                        "Welcome to a server running mod-myfeature!");
    }

    static bool        _enabled;
    static std::string _greeting;
};
bool        MyFeature_World::_enabled  = true;
std::string MyFeature_World::_greeting = "";

// ---- greet players on login when the feature is enabled ----
class MyFeature_Player : public PlayerScript
{
public:
    MyFeature_Player() : PlayerScript("MyFeature_Player") {}

    void OnLogin(Player* player) override
    {
        if (!MyFeature_World::_enabled)
            return;
        ChatHandler(player->GetSession()).SendSysMessage(MyFeature_World::_greeting.c_str());
    }
};

// ---- the loader: the ONE symbol the core calls to register your scripts ----
// In myfeature_loader.cpp you declare:   void Addmod_myfeatureScripts();
// and the core's module bootstrap calls it. Define it here (or in the loader):
void Addmod_myfeatureScripts()
{
    new MyFeature_World();
    new MyFeature_Player();
}
