#!/usr/bin/env bash
# =============================================================================
# 32-backups-export-content.sh  —  export ONLY your custom world content from
# the live world DB into per-table .sql files you can git.
#
# Why: the world DB is "reproducible" only if your content lives as SQL in a
# repo. If you've been editing creatures/items live with a GM or HeidiSQL, this
# pulls those rows back out so they become version-controlled source.
#
# Strategy: dump just the rows in your custom ID ranges (this kit reserves the
# high ID block, e.g. entries >= 600000). Adjust the WHERE clauses to your range.
# =============================================================================
set -euo pipefail

DB_WORLD="acore_world"
USER="backup"
OUT="sql/world"                 # repo folder to write into
MINID=600000                    # start of YOUR reserved custom ID block
mkdir -p "${OUT}"

# Helper: dump rows of one table matching a WHERE clause, no DROP/CREATE so it
# applies cleanly onto an existing schema. --no-create-info = data only.
dump_where () {
  local table="$1" where="$2" file="$3"
  echo ">> ${table}  WHERE ${where}  -> ${file}"
  mysqldump -u "${USER}" --no-create-info --skip-extended-insert \
    --complete-insert --hex-blob --default-character-set=utf8mb4 \
    --where="${where}" "${DB_WORLD}" "${table}" \
    | sed '/^-- Dump completed/d' > "${OUT}/${file}"
}

# --- your custom creatures, items, quests, gameobjects, loot ----------------
dump_where creature_template      "entry >= ${MINID}"        "creature_template.sql"
dump_where creature              "id1 >= ${MINID} OR id2 >= ${MINID} OR id3 >= ${MINID}" "creature_spawns.sql"
dump_where item_template          "entry >= ${MINID}"        "item_template.sql"
dump_where quest_template         "ID >= ${MINID}"           "quest_template.sql"
dump_where gameobject_template    "entry >= ${MINID}"        "gameobject_template.sql"
dump_where smart_scripts          "entryorguid >= ${MINID}"  "smart_scripts.sql"
dump_where creature_loot_template "Entry >= ${MINID}"        "creature_loot_template.sql"
dump_where npc_text               "ID >= ${MINID}"           "npc_text.sql"

echo "=== exported. now commit it: ==="
echo "   git add ${OUT} && git commit -m 'snapshot custom content from live world DB'"
