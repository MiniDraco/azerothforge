'use strict';
// dbc.js — read (and write) WoW 3.3.5a WDBC client-database files.
// WDBC layout: magic 'WDBC' | u32 records | u32 fields | u32 recordSize | u32 stringBlockSize
//   then [records * recordSize] bytes, then the string block (NUL-terminated, offset 0 = "").
// Every field is 4 bytes. Type per field comes from a schema; without one we present raw u32/i32/float guesses.
const fs = require('fs');

// Known schemas — field order/types VERIFIED for 3.3.5a (build 12340) against docs/FORMATS.md
// (WoWDBDefs ranges incl. 3.3.5.12340). type: 'u'=uint32, 'i'=int32, 'f'=float,
// 's'=string (u32 offset into string block), 'l'=localized string (17 fields: 16 locales + 1 flags; we surface enUS).
const SCHEMAS = {
  // CreatureDisplayInfo.dbc — the "DisplayID" -> model + textures + scale
  CreatureDisplayInfo: [
    ['ID','u'],['ModelID','u'],['SoundID','u'],['ExtendedDisplayInfoID','u'],['CreatureModelScale','f'],
    ['CreatureModelAlpha','u'],['TextureVariation1','s'],['TextureVariation2','s'],['TextureVariation3','s'],['PortraitTextureName','s'],
    ['SizeClass','u'],['BloodID','u'],['NPCSoundID','u'],['ParticleColorID','u'],['CreatureGeosetData','u'],['ObjectEffectPackageID','u'],
  ],
  // CreatureModelData.dbc — model id -> actual .m2/.mdx path + physical params
  CreatureModelData: [
    ['ID','u'],['Flags','u'],['ModelName','s'],['SizeClass','u'],['ModelScale','f'],
    ['BloodID','u'],['FootprintTextureID','u'],['FootprintTextureLength','f'],['FootprintTextureWidth','f'],['FootprintParticleScale','f'],
    ['FoleyMaterialID','u'],['FootstepShakeSize','u'],['DeathThudShakeSize','u'],['SoundID','u'],['CollisionWidth','f'],['CollisionHeight','f'],['MountHeight','f'],
  ],
  // ItemDisplayInfo.dbc — item appearance (models, textures, icons, geoset mods)
  ItemDisplayInfo: [
    ['ID','u'],['ModelName1','s'],['ModelName2','s'],['ModelTexture1','s'],['ModelTexture2','s'],
    ['InventoryIcon1','s'],['InventoryIcon2','s'],['GeosetGroup1','u'],['GeosetGroup2','u'],['GeosetGroup3','u'],
    ['Flags','u'],['SpellVisualID','u'],['GroupSoundIndex','u'],['HelmetGeosetVisMale','u'],['HelmetGeosetVisFemale','u'],
    ['Texture1','s'],['Texture2','s'],['Texture3','s'],['Texture4','s'],['Texture5','s'],['Texture6','s'],['Texture7','s'],['Texture8','s'],
    ['ItemVisual','u'],['ParticleColorID','u'],
  ],
  // Item.dbc — minimal client item table (gameplay stats live in item_template)
  Item: [
    ['ID','u'],['ClassID','u'],['SubclassID','u'],['SoundOverrideSubclassID','i'],['Material','u'],
    ['DisplayInfoID','u'],['InventoryType','u'],['SheatheType','u'],
  ],
  // SpellIcon.dbc — icon id -> texture path
  SpellIcon: [['ID','u'],['TextureFilename','s']],
  // SkillLineAbility.dbc — links a spell to a skill line (spellbook/profession)
  SkillLineAbility: [
    ['ID','u'],['SkillLine','u'],['Spell','u'],['RaceMask','u'],['ClassMask','u'],['ExcludeRace','u'],['ExcludeClass','u'],
    ['MinSkillLineRank','u'],['SupercededBySpell','u'],['AcquireMethod','u'],['TrivialSkillLineRankHigh','u'],['TrivialSkillLineRankLow','u'],
    ['CharacterPoints1','u'],['CharacterPoints2','u'],
  ],
};

// 4-byte field width per schema type (loc = 16 locale strings + 1 flags).
const TYPE_WIDTH = { u: 1, i: 1, f: 1, s: 1, l: 17 };

function readDBC(filePath, schemaName) {
  const buf = fs.readFileSync(filePath);
  const magic = buf.toString('ascii', 0, 4);
  if (magic !== 'WDBC') throw new Error(`Not a WDBC file (magic="${magic}")`);
  const recordCount = buf.readUInt32LE(4);
  const fieldCount  = buf.readUInt32LE(8);
  const recordSize  = buf.readUInt32LE(12);
  const stringSize  = buf.readUInt32LE(16);
  const headerEnd = 20;
  const dataEnd = headerEnd + recordCount * recordSize;
  const stringStart = dataEnd;

  const getString = (off) => {
    if (off <= 0 || stringStart + off >= buf.length) return '';
    let end = stringStart + off;
    while (end < buf.length && buf[end] !== 0) end++;
    return buf.toString('utf8', stringStart + off, end);
  };

  const schema = schemaName && SCHEMAS[schemaName];
  const columns = schema ? schema.map(c => c[0]) : Array.from({ length: fieldCount }, (_, i) => `f${i}`);
  const rows = [];

  for (let r = 0; r < recordCount; r++) {
    const base = headerEnd + r * recordSize;
    const row = {};
    if (schema) {
      let fi = 0;
      for (const [name, type] of schema) {
        const off = base + fi * 4;
        if (off + 4 > dataEnd) { row[name] = null; fi += (TYPE_WIDTH[type] || 1); continue; }
        if (type === 'f') row[name] = +buf.readFloatLE(off).toFixed(4);
        else if (type === 'i') row[name] = buf.readInt32LE(off);
        else if (type === 's') row[name] = getString(buf.readUInt32LE(off));
        else if (type === 'l') row[name] = getString(buf.readUInt32LE(off)); // localized: surface enUS (first locale)
        else row[name] = buf.readUInt32LE(off);
        fi += (TYPE_WIDTH[type] || 1);
      }
    } else {
      for (let f = 0; f < fieldCount; f++) {
        const off = base + f * 4;
        if (off + 4 > dataEnd) { row[`f${f}`] = null; continue; }
        // raw: show as uint, but flag values that look like printable string offsets
        row[`f${f}`] = buf.readUInt32LE(off);
      }
    }
    rows.push(row);
  }

  return {
    file: filePath, schema: schemaName || null,
    recordCount, fieldCount, recordSize, stringBlockSize: stringSize,
    columns, rows,
  };
}

// Write a WDBC back to disk from edited rows. REQUIRES a known schema (so field types are known).
// Non-schema tail fields are preserved byte-for-byte from the original (safe for our schemas, whose
// uncovered tails are numeric). Strings are re-interned into a freshly built string block.
// Edits are cell-level: pass the full rows array (same column names the reader produced).
function writeDBC(filePath, schemaName, rows) {
  const schema = SCHEMAS[schemaName];
  if (!schema) throw new Error('write-back requires a known schema (raw/generic DBCs are read-only)');
  const orig = fs.readFileSync(filePath);
  if (orig.toString('ascii', 0, 4) !== 'WDBC') throw new Error('not a WDBC file');
  const origCount = orig.readUInt32LE(4);
  const fieldCount = orig.readUInt32LE(8);
  const recordSize = orig.readUInt32LE(12);
  const headerEnd = 20;
  const origRecords = orig.subarray(headerEnd, headerEnd + origCount * recordSize);

  // fresh string block (offset 0 = "")
  const strChunks = [Buffer.from([0])];
  let strLen = 1;
  const internMap = new Map([['', 0]]);
  const intern = (s) => {
    s = s == null ? '' : String(s);
    if (internMap.has(s)) return internMap.get(s);
    const off = strLen;
    const b = Buffer.from(s + '\0', 'utf8');
    strChunks.push(b); strLen += b.length; internMap.set(s, off);
    return off;
  };

  const records = Buffer.alloc(rows.length * recordSize);
  for (let r = 0; r < rows.length; r++) {
    const base = r * recordSize;
    // preserve original bytes (covers non-schema tail fields) where the row existed
    if (r < origCount) origRecords.copy(records, base, r * recordSize, r * recordSize + recordSize);
    let fi = 0;
    for (const [name, type] of schema) {
      const off = base + fi * 4;
      const v = rows[r][name];
      if (off + 4 <= records.length) {
        if (type === 'f') records.writeFloatLE(Number(v) || 0, off);
        else if (type === 'i') records.writeInt32LE(Math.trunc(Number(v) || 0), off);
        else if (type === 's' || type === 'l') records.writeUInt32LE(intern(v), off);
        else records.writeUInt32LE(Math.trunc(Number(v) || 0) >>> 0, off);
      }
      fi += (TYPE_WIDTH[type] || 1);
    }
  }

  const strBlock = Buffer.concat(strChunks, strLen);
  const header = Buffer.alloc(20);
  header.write('WDBC', 0, 'ascii');
  header.writeUInt32LE(rows.length, 4);
  header.writeUInt32LE(fieldCount, 8);
  header.writeUInt32LE(recordSize, 12);
  header.writeUInt32LE(strBlock.length, 16);
  return Buffer.concat([header, records, strBlock]);
}

// Save with a one-time .bak of the original.
function saveDBC(filePath, schemaName, rows) {
  const buf = writeDBC(filePath, schemaName, rows);
  const bak = filePath + '.bak';
  if (!fs.existsSync(bak)) fs.copyFileSync(filePath, bak);
  fs.writeFileSync(filePath, buf);
  return { bytes: buf.length, backup: fs.existsSync(bak) ? bak : null };
}

module.exports = { readDBC, writeDBC, saveDBC, SCHEMAS, knownSchemas: () => Object.keys(SCHEMAS) };
