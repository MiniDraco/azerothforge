'use strict';
// wowdata.js — the "friendly label -> WoW number" translation layer + archetype templates.
// Lets the Scaffold panel speak human (Epic, Two-Hand, Strength, Vendor) and emit correct 3.3.5a data.
window.WOW = {
  quality: [[0,'Poor (grey)'],[1,'Common (white)'],[2,'Uncommon (green)'],[3,'Rare (blue)'],[4,'Epic (purple)'],[5,'Legendary (orange)'],[7,'Heirloom']],
  inventoryType: [[0,'Not equippable'],[1,'Head'],[2,'Neck'],[3,'Shoulder'],[4,'Shirt'],[5,'Chest'],[6,'Waist'],[7,'Legs'],[8,'Feet'],[9,'Wrist'],[10,'Hands'],[11,'Finger'],[12,'Trinket'],[13,'One-Hand'],[14,'Shield (off-hand)'],[15,'Ranged'],[16,'Back (cloak)'],[17,'Two-Hand'],[19,'Tabard'],[20,'Robe (chest)'],[21,'Main Hand'],[22,'Off Hand'],[23,'Held in off-hand'],[28,'Relic']],
  itemClass: [[0,'Consumable'],[1,'Container (bag)'],[2,'Weapon'],[4,'Armor'],[7,'Trade Goods'],[9,'Recipe'],[12,'Quest'],[15,'Miscellaneous']],
  itemSubclass: {
    0:[[0,'Consumable'],[1,'Potion'],[2,'Elixir'],[3,'Flask'],[4,'Scroll'],[5,'Food & Drink'],[8,'Bandage']],
    1:[[0,'Bag']],
    2:[[0,'1H Axe'],[1,'2H Axe'],[2,'Bow'],[3,'Gun'],[4,'1H Mace'],[5,'2H Mace'],[6,'Polearm'],[7,'1H Sword'],[8,'2H Sword'],[10,'Staff'],[13,'Fist Weapon'],[15,'Dagger'],[16,'Thrown'],[18,'Crossbow'],[19,'Wand'],[20,'Fishing Pole']],
    4:[[0,'Misc / Cloak'],[1,'Cloth'],[2,'Leather'],[3,'Mail'],[4,'Plate'],[6,'Shield'],[7,'Libram'],[8,'Idol'],[9,'Totem'],[10,'Sigil']],
    7:[[0,'Trade Goods'],[1,'Parts'],[4,'Herb'],[5,'Leather'],[6,'Metal & Stone'],[7,'Meat'],[8,'Cloth'],[9,'Gem']],
    15:[[0,'Junk'],[1,'Reagent'],[2,'Companion Pet'],[3,'Holiday'],[5,'Mount']]
  },
  stat: [[0,'(none)'],[3,'Agility'],[4,'Strength'],[5,'Intellect'],[6,'Spirit'],[7,'Stamina'],[12,'Defense Rating'],[13,'Dodge Rating'],[14,'Parry Rating'],[15,'Block Rating'],[31,'Hit Rating'],[32,'Crit Rating'],[35,'Resilience'],[36,'Haste Rating'],[37,'Expertise Rating'],[38,'Attack Power'],[43,'Mana per 5s'],[44,'Armor Penetration'],[45,'Spell Power']],
  rank: [[0,'Normal'],[1,'Elite'],[2,'Rare Elite'],[3,'World Boss'],[4,'Rare']],
  faction: [[35,'Friendly (to everyone)'],[14,'Hostile (monster)'],[31,'Critter (neutral)'],[12,'Stormwind'],[85,'Orgrimmar'],[68,'Undercity'],[72,'Darnassus'],[474,'Steamwheedle (neutral)']],
  // npcflag is a bitmask — each becomes a checkbox that ORs together
  npcflag: [[1,'Gossip'],[2,'Quest Giver'],[16,'Trainer'],[128,'Vendor'],[4096,'Repair'],[8192,'Flight Master'],[16384,'Spirit Healer'],[65536,'Innkeeper'],[131072,'Banker'],[1048576,'Auctioneer'],[16777216,'Stable Master']],

  // Archetype templates: pick one and the whole form pre-fills with sensible WoW values.
  itemArchetypes: [
    { name:'— pick a template —' },
    { name:'Epic 2H Sword · Strength',   class:2, subclass:8,  quality:4, slot:17, stat1:4,  stat1v:80, mind:300, maxd:450, speed:3400 },
    { name:'Rare 1H Sword · Agility',    class:2, subclass:7,  quality:3, slot:13, stat1:3,  stat1v:35, mind:120, maxd:200, speed:2600 },
    { name:'Caster Staff · Int + Spirit',class:2, subclass:10, quality:4, slot:17, stat1:5,  stat1v:60, stat2:6, stat2v:40, mind:200, maxd:330, speed:3200 },
    { name:'Rogue Dagger · Agility',     class:2, subclass:15, quality:3, slot:13, stat1:3,  stat1v:25, mind:80,  maxd:140, speed:1800 },
    { name:'Wand · Spell Power',         class:2, subclass:19, quality:3, slot:15, stat1:45, stat1v:20, mind:60,  maxd:110, speed:1500 },
    { name:'Plate Chest · Stamina (tank)',class:4,subclass:4,  quality:3, slot:5,  stat1:7,  stat1v:60, stat2:12, stat2v:40 },
    { name:'Cloth Helm · Intellect',     class:4, subclass:1,  quality:3, slot:1,  stat1:5,  stat1v:45, stat2:6, stat2v:25 },
    { name:'Leather Gloves · Agility',   class:4, subclass:2,  quality:3, slot:10, stat1:3,  stat1v:30 },
    { name:'Mail Legs · Agi + Stam',     class:4, subclass:3,  quality:3, slot:7,  stat1:3,  stat1v:40, stat2:7, stat2v:35 },
    { name:'Shield · Stamina',           class:4, subclass:6,  quality:3, slot:14, stat1:7,  stat1v:40 },
    { name:'Cloak · Spell Power',        class:4, subclass:0,  quality:3, slot:16, stat1:45, stat1v:23 },
    { name:'Trinket · Crit Rating',      class:4, subclass:0,  quality:4, slot:12, stat1:32, stat1v:50 },
    { name:'Vendor Token (currency)',    class:0, subclass:0,  quality:1, slot:0,  stat1:0,  stat1v:0 }
  ],
  // --- spells (AzerothCore spell_dbc clone-and-tweak) ---
  spellSchool: [[0,'(keep from base)'],[1,'Physical'],[2,'Holy'],[4,'Fire'],[8,'Nature'],[16,'Frost'],[32,'Shadow'],[64,'Arcane']],
  spellEffect: [[0,'(keep from base)'],[2,'School Damage'],[10,'Heal'],[6,'Apply Aura (buff/DoT)'],[3,'Dummy (script)'],[24,'Create Item'],[28,'Summon']],
  baseSpell: [[133,'Fireball — fire nuke'],[116,'Frostbolt — frost nuke'],[585,'Smite — holy nuke'],[348,'Immolate — fire DoT'],[172,'Corruption — shadow DoT'],[2050,'Lesser Heal'],[1243,'Power Word: Fortitude — buff'],[1459,'Arcane Intellect — buff'],[1949,'Hellfire — ground AoE']],
  xpDifficulty: [[0,'None'],[1,'Trivial'],[2,'Standard'],[3,'Tough'],[4,'Hard'],[5,'Very hard']],

  spellArchetypes: [
    { name:'— pick a template —' },
    { name:'NPC direct damage (clone Fireball)', base:133,  effect:2,  school:4,  amount:5000, mana:500, cooldown:1500 },
    { name:'Fire DoT (clone Immolate)',          base:348,  effect:0,  school:4,  amount:0,    mana:300, cooldown:0 },
    { name:'Shadow DoT (clone Corruption)',      base:172,  effect:0,  school:32, amount:0,    mana:300, cooldown:0 },
    { name:'Direct heal (clone Lesser Heal)',    base:2050, effect:10, school:2,  amount:3000, mana:400, cooldown:0 },
    { name:'Stat buff (clone Fortitude)',        base:1243, effect:0,  school:2,  amount:0,    mana:0,   cooldown:0 },
    { name:'Custom clone (pick any base)',       base:133,  effect:0,  school:0,  amount:0,    mana:0,   cooldown:0 }
  ],
  questArchetypes: [
    { name:'— pick a template —' },
    { name:'Kill X creatures',  kill:true,  killCount:8, money:5000, xp:2 },
    { name:'Collect X items',   collect:true, collectCount:5, money:4000, xp:2 },
    { name:'Kill & Collect',    kill:true, killCount:6, collect:true, collectCount:4, money:8000, xp:3 },
    { name:'Talk / simple turn-in', money:2000, xp:1 }
  ],

  creatureArchetypes: [
    { name:'— pick a template —' },
    { name:'Friendly Vendor',  npcflag:129,   faction:35, rank:0, scale:1.0 },
    { name:'Quest Giver',      npcflag:3,     faction:35, rank:0, scale:1.0 },
    { name:'Vendor + Quests',  npcflag:131,   faction:35, rank:0, scale:1.0 },
    { name:'Class Trainer',    npcflag:17,    faction:35, rank:0, scale:1.0 },
    { name:'Innkeeper',        npcflag:65665, faction:35, rank:0, scale:1.0 },
    { name:'Flight Master',    npcflag:8193,  faction:35, rank:0, scale:1.0 },
    { name:'Banker',           npcflag:131073,faction:35, rank:0, scale:1.0 },
    { name:'Elite Mob',        npcflag:0,     faction:14, rank:1, scale:1.1 },
    { name:'Rare Elite',       npcflag:0,     faction:14, rank:2, scale:1.2 },
    { name:'Raid Boss',        npcflag:0,     faction:14, rank:3, scale:1.5 },
    { name:'Critter',          npcflag:0,     faction:31, rank:0, scale:0.5 }
  ]
};
