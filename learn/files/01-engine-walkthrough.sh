# =============================================================================
# 01-engine — COMPLETE WORKED EXAMPLE: zero to a spawned custom-named NPC
# AzerothCore + Docker on Windows (WSL2 backend) or Linux/macOS.
# Run the shell blocks in a terminal; run the SQL/console blocks where noted.
# Expected end state: log in as a GM, see "DevRealm", and a creature named
# "ModKit Test Dummy" stands in front of you in Orgrimmar.
# =============================================================================

# ---------------------------------------------------------------------------
# STEP 0 — prereqs (install once)
#   Docker Desktop running, Git installed, a COPY of a 3.3.5a (build 12340)
#   client somewhere disposable, e.g.  D:\WoWDev\Wow.exe
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# STEP 1 — clone the core and add Eluna BEFORE the first build
# ---------------------------------------------------------------------------
git clone https://github.com/azerothcore/azerothcore-wotlk.git --branch master --single-branch
cd azerothcore-wotlk
git clone https://github.com/azerothcore/mod-eluna.git modules/mod-eluna

# ---------------------------------------------------------------------------
# STEP 2 — first build + boot (downloads ~3-5 GB of client data; be patient)
# ---------------------------------------------------------------------------
docker compose up -d --build
# Watch it until you see "World initialized" then the AC> prompt:
docker compose logs -f ac-worldserver
#   ... (Ctrl+C here only stops the LOG FOLLOW, not the server) ...

# ---------------------------------------------------------------------------
# STEP 3 — attach to the worldserver console (the AC> prompt) and make a GM
#   Detach later with Ctrl+P then Ctrl+Q  (Ctrl+C would KILL the server)
# ---------------------------------------------------------------------------
docker attach azerothcore-wotlk-ac-worldserver-1
# At the AC> prompt, type these two lines:
#   account create modadmin SuperStrongPass1
#   account set gmlevel modadmin 3 -1
# You should see "Account created" and "You change security level of account ...".
# Detach:  Ctrl+P  Ctrl+Q

# ---------------------------------------------------------------------------
# STEP 4 — point the realm at localhost (Docker seeds 127.0.0.1 already, but
#   confirm). Open a MySQL shell inside the DB container:
# ---------------------------------------------------------------------------
docker compose exec ac-database mysql -uroot -ppassword acore_auth -e \
  "UPDATE realmlist SET address='127.0.0.1', localAddress='127.0.0.1', port=8085 WHERE id=1; \
   SELECT id,name,address,port,gamebuild FROM realmlist;"
# Expect one row: id=1, address=127.0.0.1, port=8085, gamebuild=12340.

# ---------------------------------------------------------------------------
# STEP 5 — point the CLIENT at the server (do this on the client machine)
#   Edit  <client>\Data\enUS\realmlist.wtf  to a single line:
#       set realmlist 127.0.0.1
#   If it's ignored, also set in Config.wtf:  SET realmList "127.0.0.1"
#   and delete the client's Cache\ folder.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# STEP 6 — make ONE piece of custom content: a renamed test dummy.
#   Entry 190010 is in the safe custom range (see lesson). We clone the
#   stock Target Dummy (entry 2673) into a new row so we don't touch Blizzard
#   data. Run this against the WORLD DB:
# ---------------------------------------------------------------------------
docker compose exec ac-database mysql -uroot -ppassword acore_world -e \
  "DELETE FROM creature_template WHERE entry=190010; \
   INSERT INTO creature_template \
     SELECT 190010 AS entry, difficulty_entry_1, difficulty_entry_2, difficulty_entry_3, \
            KillCredit1, KillCredit2, modelid1, modelid2, modelid3, modelid4, \
            'ModKit Test Dummy' AS name, subname, IconName, gossip_menu_id, \
            minlevel, maxlevel, exp, faction, npcflag, speed_walk, speed_run, \
            scale, rank, dmgschool, DamageModifier, BaseAttackTime, RangeAttackTime, \
            BaseVariance, RangeVariance, unit_class, unit_flags, unit_flags2, \
            dynamicflags, family, trainer_type, trainer_spell, trainer_class, \
            trainer_race, type, type_flags, lootid, pickpocketloot, skinloot, \
            PetSpellDataId, VehicleId, mingold, maxgold, AIName, MovementType, \
            HoverHeight, HealthModifier, ManaModifier, ArmorModifier, \
            ExperienceModifier, RacialLeader, movementId, RegenHealth, \
            mechanic_immune_mask, spell_school_immune_mask, flags_extra, \
            ScriptName, VerifiedBuild \
     FROM creature_template WHERE entry=2673;"
# NOTE: column lists drift between AC revisions. If the INSERT errors on a
# column count, just edit the stock row instead:
#   UPDATE creature_template SET name='ModKit Test Dummy' WHERE entry=2673;
# and spawn 2673 below.

# ---------------------------------------------------------------------------
# STEP 7 — apply WITHOUT a restart, then spawn it in-game.
#   Re-attach the console (or use an in-game GM chat) and run:
#       .reload creature_template
#   Then in-game, standing in Orgrimmar, type:
#       .gm on
#       .npc add 190010
# ---------------------------------------------------------------------------
# EXPECTED RESULT: a creature labelled "ModKit Test Dummy" appears at your
# feet. `.npc info` on it shows Entry: 190010. You changed live content with
# zero restarts — that is the whole dev loop.

# ---------------------------------------------------------------------------
# STEP 8 — clean up the test spawn when done
#   Select the NPC in-game and:  .npc delete
#   (Removes the spawn from the `creature` table; the template row stays.)
# ---------------------------------------------------------------------------
