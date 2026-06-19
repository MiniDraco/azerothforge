'use strict';
// db.js — talk to the core's MySQL (auth/characters/world). Native replacement for Keira3's DB editing.
// Uses mysql2/promise. One short-lived connection per call keeps it simple and avoids stale handles.
let mysql = null;
try { mysql = require('mysql2/promise'); } catch { /* not installed yet */ }

function cfgToConn(dbcfg, which) {
  return {
    host: dbcfg.host, port: dbcfg.port, user: dbcfg.user, password: dbcfg.password,
    database: dbcfg.databases[which] || dbcfg.databases.world,
    multipleStatements: false, connectTimeout: 8000,
  };
}

async function withConn(dbcfg, which, fn) {
  if (!mysql) return { ok: false, error: 'mysql2 not installed. Run `npm install` in the app/ folder.' };
  let conn;
  try {
    conn = await mysql.createConnection(cfgToConn(dbcfg, which));
    const data = await fn(conn);
    return { ok: true, data };
  } catch (e) {
    return { ok: false, error: e.message };
  } finally {
    if (conn) try { await conn.end(); } catch {}
  }
}

async function testConnection(dbcfg) {
  const results = {};
  for (const which of Object.keys(dbcfg.databases)) {
    const r = await withConn(dbcfg, which, async (c) => { await c.query('SELECT 1'); return true; });
    results[which] = r.ok ? 'ok' : r.error;
  }
  return results;
}

async function query(dbcfg, which, sql, params) {
  return withConn(dbcfg, which, async (c) => {
    const [rows, fields] = await c.query(sql, params || []);
    return { rows, columns: Array.isArray(fields) ? fields.map(f => f.name) : [] };
  });
}

// Convenience reads for the two most-edited tables.
async function listCreatures(dbcfg, search, limit = 200) {
  const like = `%${search || ''}%`;
  return query(dbcfg, 'world',
    'SELECT entry,name,subname,minlevel,maxlevel,faction,npcflag,`rank`,scale FROM creature_template WHERE name LIKE ? OR entry=? ORDER BY entry LIMIT ?',
    [like, Number(search) || 0, limit]);
}
async function listItems(dbcfg, search, limit = 200) {
  const like = `%${search || ''}%`;
  return query(dbcfg, 'world',
    'SELECT entry,name,class,subclass,Quality,InventoryType,ItemLevel,displayid FROM item_template WHERE name LIKE ? OR entry=? ORDER BY entry LIMIT ?',
    [like, Number(search) || 0, limit]);
}

// ---- inline editing (dry-run preview + transactional apply) ----
// Only an allowlisted set of tables is editable, and column names are validated. Edits update by PK.
const TABLE_PK = { creature_template: 'entry', item_template: 'entry' };
const COL_RE = /^[A-Za-z0-9_]+$/;

function sqlVal(v) {
  if (v === null || v === undefined || v === '') return "''";
  const s = String(v);
  if (/^-?\d+(\.\d+)?$/.test(s.trim())) return s.trim();
  return "'" + s.replace(/'/g, "''") + "'";
}

// changes: {col: value}. Returns {display, paramSql, params} or null if nothing to change.
function buildUpdate(table, pk, pkVal, changes) {
  const cols = Object.keys(changes).filter(c => COL_RE.test(c) && c !== pk);
  if (!cols.length) return null;
  const display = `UPDATE \`${table}\` SET ${cols.map(c => `\`${c}\`=${sqlVal(changes[c])}`).join(', ')} WHERE \`${pk}\`=${sqlVal(pkVal)};`;
  const paramSql = `UPDATE \`${table}\` SET ${cols.map(c => `\`${c}\`=?`).join(', ')} WHERE \`${pk}\`=?`;
  return { display, paramSql, params: [...cols.map(c => changes[c]), pkVal] };
}

// updates: [{pkVal, changes}]. Dry-run: just the SQL text, nothing touched.
function previewUpdates(table, updates) {
  const pk = TABLE_PK[table];
  if (!pk) return { ok: false, error: `table "${table}" is not editable` };
  const stmts = (updates || []).map(u => buildUpdate(table, pk, u.pkVal, u.changes)).filter(Boolean);
  return { ok: true, data: { sql: stmts.map(s => s.display).join('\n'), count: stmts.length } };
}

// Apply all updates in one transaction (all-or-nothing).
async function applyUpdates(dbcfg, table, updates) {
  const pk = TABLE_PK[table];
  if (!pk) return { ok: false, error: `table "${table}" is not editable` };
  const built = (updates || []).map(u => buildUpdate(table, pk, u.pkVal, u.changes)).filter(Boolean);
  if (!built.length) return { ok: true, data: { affected: 0, statements: 0 } };
  return withConn(dbcfg, 'world', async (c) => {
    let affected = 0;
    await c.beginTransaction();
    try {
      for (const b of built) { const [r] = await c.query(b.paramSql, b.params); affected += r.affectedRows; }
      await c.commit();
    } catch (e) { await c.rollback(); throw e; }
    return { affected, statements: built.length };
  });
}

// Run a multi-statement SQL script (e.g. a generated scaffold) as one transaction.
// Splits on statement-terminating semicolons (controlled, generated SQL — not arbitrary user input with ';' in strings).
async function runScript(dbcfg, which, sql) {
  const statements = String(sql)
    .split('\n').filter(l => !l.trim().startsWith('--')).join('\n')   // drop comment lines
    .split(/;\s*(?:\r?\n|$)/).map(s => s.trim()).filter(Boolean);
  if (!statements.length) return { ok: true, data: { statements: 0 } };
  return withConn(dbcfg, which || 'world', async (c) => {
    await c.beginTransaction();
    try { for (const s of statements) await c.query(s); await c.commit(); }
    catch (e) { await c.rollback(); throw e; }
    return { statements: statements.length };
  });
}

module.exports = { testConnection, query, listCreatures, listItems, previewUpdates, applyUpdates, runScript, available: () => !!mysql };
