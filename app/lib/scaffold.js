'use strict';
// scaffold.js — generate ready-to-apply creature/item SQL (native port of the ModKit scaffold scripts).
// Core-aware: AzerothCore uses creature_template_model; TrinityCore uses modelid1.
const fs = require('fs');
const path = require('path');

const esc = s => String(s == null ? '' : s).replace(/'/g, "''");
const safe = s => String(s).replace(/[^A-Za-z0-9]+/g, '-').replace(/(^-|-$)/g, '').toLowerCase();

function creatureSQL(o, core) {
  const L = [];
  L.push(`-- Custom creature: ${o.name} (entry ${o.entry}) - AzerothForge scaffold`);
  L.push(`-- Core: ${core}. Apply to your WORLD database. Reload: .reload creature_template`);
  L.push('');
  L.push(`DELETE FROM \`creature_template\` WHERE \`entry\`=${o.entry};`);
  if (core === 'AC') {
    L.push('INSERT INTO `creature_template` (`entry`,`name`,`subname`,`minlevel`,`maxlevel`,`faction`,`npcflag`,`rank`,`scale`,`unit_class`,`AIName`) VALUES');
    L.push(`  (${o.entry},'${esc(o.name)}','${esc(o.subname)}',${o.minLevel},${o.maxLevel},${o.faction},${o.npcflag},${o.rank},${o.scale},1,'');`);
    L.push('');
    L.push(`DELETE FROM \`creature_template_model\` WHERE \`CreatureID\`=${o.entry};`);
    L.push('INSERT INTO `creature_template_model` (`CreatureID`,`Idx`,`CreatureDisplayID`,`DisplayScale`,`Probability`) VALUES');
    L.push(`  (${o.entry},0,${o.model},1,1);`);
  } else {
    L.push('INSERT INTO `creature_template` (`entry`,`name`,`subname`,`minlevel`,`maxlevel`,`faction`,`npcflag`,`rank`,`scale`,`unit_class`,`modelid1`,`AIName`) VALUES');
    L.push(`  (${o.entry},'${esc(o.name)}','${esc(o.subname)}',${o.minLevel},${o.maxLevel},${o.faction},${o.npcflag},${o.rank},${o.scale},1,${o.model},'');`);
  }
  if (o.spawnMap != null && o.spawnMap >= 0) {
    L.push('');
    L.push(`-- Spawn (map ${o.spawnMap}). Or in-game: .npc add ${o.entry}`);
    L.push('SET @G := (SELECT IFNULL(MAX(`guid`),0)+1 FROM `creature`);');
    L.push('INSERT INTO `creature` (`guid`,`id1`,`map`,`position_x`,`position_y`,`position_z`,`orientation`,`spawntimesecs`) VALUES');
    L.push(`  (@G,${o.entry},${o.spawnMap},${o.x||0},${o.y||0},${o.z||0},${o.o||0},300) ON DUPLICATE KEY UPDATE \`id1\`=${o.entry};`);
    L.push('-- older TrinityCore: column `id` instead of `id1`.');
  }
  return L.join('\r\n') + '\r\n';
}

function itemSQL(o, core) {
  const L = [];
  L.push(`-- Custom item: ${o.name} (entry ${o.entry}) - AzerothForge scaffold`);
  L.push(`-- Reuses ItemDisplayInfo ${o.display} (no client patch needed). In-game: .additem ${o.entry}`);
  L.push('');
  L.push(`DELETE FROM \`item_template\` WHERE \`entry\`=${o.entry};`);
  L.push('INSERT INTO `item_template`');
  L.push('  (`entry`,`class`,`subclass`,`name`,`displayid`,`Quality`,`InventoryType`,`ItemLevel`,`RequiredLevel`,');
  L.push('   `stat_type1`,`stat_value1`,`stat_type2`,`stat_value2`,`dmg_min1`,`dmg_max1`,`dmg_type1`,`delay`,`BuyPrice`,`SellPrice`,`stackable`,`maxcount`,`bonding`,`description`)');
  L.push('VALUES');
  L.push(`  (${o.entry},${o.class},${o.subclass},'${esc(o.name)}',${o.display},${o.quality},${o.slot},${o.itemLevel},${o.reqLevel},`);
  L.push(`   ${o.stat1Type||0},${o.stat1Val||0},${o.stat2Type||0},${o.stat2Val||0},${o.minDmg||0},${o.maxDmg||0},0,${o.speed||0},${o.buy||0},${o.sell||0},${o.stackable||1},0,0,'${esc(o.desc)}');`);
  return L.join('\r\n') + '\r\n';
}

function questSQL(o, core) {
  const L = [];
  L.push(`-- Custom quest: ${o.title} (ID ${o.id}) - AzerothForge scaffold`);
  L.push('-- quest_template column names are identical on AzerothCore & TrinityCore 3.3.5.');
  L.push('-- Apply to WORLD db, then: .reload quest_template; .reload creature_queststarter; .reload creature_questender');
  L.push('');
  L.push(`DELETE FROM \`quest_template\` WHERE \`ID\`=${o.id};`);
  const cols = ['ID','QuestType','QuestLevel','MinLevel','QuestSortID','LogTitle','LogDescription','QuestDescription','QuestCompletionLog'];
  const vals = [o.id, o.questType||2, o.questLevel||1, o.minLevel||0, o.questSort||0,
    `'${esc(o.title)}'`, `'${esc(o.objText||o.title)}'`, `'${esc(o.description||'')}'`, `'${esc(o.completionLog||'Return to the questgiver.')}'`];
  if (o.kill > 0)    { cols.push('RequiredNpcOrGo1','RequiredNpcOrGoCount1','ObjectiveText1'); vals.push(o.kill, o.killCount||1, `'${esc(o.objText||'Targets slain')}'`); }
  if (o.collect > 0) { cols.push('RequiredItemId1','RequiredItemCount1'); vals.push(o.collect, o.collectCount||1); }
  cols.push('RewardMoney','RewardXPDifficulty'); vals.push(o.money||0, o.xp||0);
  if (o.rewItem > 0) { cols.push('RewardItem1','RewardAmount1'); vals.push(o.rewItem, o.rewQty||1); }
  if (o.prev > 0) { cols.push('PrevQuestID'); vals.push(o.prev); }
  if (o.next > 0) { cols.push('NextQuestID'); vals.push(o.next); }
  cols.push('Flags'); vals.push(o.flags||0);
  L.push(`INSERT INTO \`quest_template\` (${cols.map(c=>'`'+c+'`').join(',')})`);
  L.push(`VALUES (${vals.join(',')});`);
  if (o.giver > 0) {
    L.push('');
    L.push(`-- attach to questgiver NPC ${o.giver} (and make sure it has the questgiver flag)`);
    L.push(`DELETE FROM \`creature_queststarter\` WHERE \`id\`=${o.giver} AND \`quest\`=${o.id};`);
    L.push(`INSERT INTO \`creature_queststarter\` (\`id\`,\`quest\`) VALUES (${o.giver},${o.id});`);
    L.push(`DELETE FROM \`creature_questender\` WHERE \`id\`=${o.giver} AND \`quest\`=${o.id};`);
    L.push(`INSERT INTO \`creature_questender\` (\`id\`,\`quest\`) VALUES (${o.giver},${o.id});`);
    L.push(`UPDATE \`creature_template\` SET \`npcflag\`=\`npcflag\`|2 WHERE \`entry\`=${o.giver};`);
  }
  return L.join('\r\n') + '\r\n';
}

const SPELL_COLS = 'ID, Effect1, Effect2, Effect3, EffectBasePoints1, EffectBasePoints2, EffectBasePoints3, ' +
  'EffectApplyAuraName1, EffectApplyAuraName2, EffectApplyAuraName3, EffectImplicitTargetA1, ' +
  'School, PowerType, ManaCost, RecoveryTime, CategoryRecoveryTime, RangeIndex, CastingTimeIndex, ' +
  'DurationIndex, SpellVisual1, SpellIconID, Attributes, AttributesEx, SpellName_Lang_enUS, Description_Lang_enUS';

function spellSQL(o, core) {
  const L = [];
  L.push(`-- Custom spell: ${o.name} (ID ${o.id}), cloned from spell ${o.base} - AzerothForge scaffold`);
  if (core === 'TC') L.push('-- NOTE: TrinityCore 3.3.5 has NO spell_dbc table — you must edit client+server Spell.dbc directly (see lesson 09-spells). Below is the AzerothCore method:');
  L.push('-- Apply to WORLD db (AzerothCore), then: .reload spell_dbc   (no restart)');
  L.push('');
  L.push(`DELETE FROM \`spell_dbc\` WHERE \`ID\`=${o.id};`);
  L.push(`INSERT INTO \`spell_dbc\` (${SPELL_COLS})`);
  L.push(`SELECT ${SPELL_COLS.replace(/^ID/, String(o.id))}`);
  L.push(`FROM \`spell_dbc\` WHERE \`ID\`=${o.base};`);
  L.push('');
  const sets = [`\`SpellName_Lang_enUS\`='${esc(o.name)}'`];
  if (o.desc)        sets.push(`\`Description_Lang_enUS\`='${esc(o.desc)}'`);
  if (o.effect > 0)  sets.push(`\`Effect1\`=${o.effect}`);
  if (o.amount > 0)  sets.push(`\`EffectBasePoints1\`=${o.amount - 1}`); // stored as amount-1
  if (o.school > 0)  sets.push(`\`School\`=${o.school}`);
  if (o.mana > 0)    sets.push(`\`ManaCost\`=${o.mana}`);
  if (o.cooldown > 0)sets.push(`\`RecoveryTime\`=${o.cooldown}`);
  L.push(`UPDATE \`spell_dbc\` SET ${sets.join(', ')} WHERE \`ID\`=${o.id};`);
  return L.join('\r\n') + '\r\n';
}

// Generate + optionally write to <projectRoot>/20-source/sql/
function generate(kind, opts, core, projectRoot) {
  const gen = { creature: creatureSQL, item: itemSQL, quest: questSQL, spell: spellSQL }[kind];
  if (!gen) return { sql: '', written: null };
  const sql = gen(opts, core);
  const id = opts.entry != null ? opts.entry : (opts.id != null ? opts.id : 'x');
  const label = safe(opts.name || opts.title || String(id));
  let written = null;
  if (projectRoot) {
    try {
      const dir = path.join(projectRoot, '20-source', 'sql');
      fs.mkdirSync(dir, { recursive: true });
      const file = path.join(dir, `${kind}-${id}-${label}.sql`);
      fs.writeFileSync(file, sql);
      written = file;
    } catch (e) { /* return sql anyway */ }
  }
  return { sql, written };
}

module.exports = { generate };
