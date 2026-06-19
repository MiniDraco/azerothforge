'use strict';
// tools.js — detect the external modding toolchain on disk.
// Each tool: explicit config path wins; otherwise scan toolSearchDirs for known exe/script names.
const fs = require('fs');
const path = require('path');

// name patterns (lowercased) per tool. First match wins.
const PATTERNS = {
  mpqEditor:    [/^mpqeditor\.exe$/i],
  blpConverter: [/^blpconverter\.exe$/i, /blp.*conv.*\.exe$/i, /^blp2png\.exe$/i, /^blp2png\.py$/i],
  wowExport:    [/^wow\.export\.exe$/i, /^wow\.export\.lnk$/i],
  wdbxEditor:   [/^wdbx editor\.exe$/i, /^wdbxeditor\.exe$/i],
  blender:      [/^blender\.exe$/i],
  noggit:       [/^noggit.*\.exe$/i],
};

function walk(dir, depth, out) {
  if (depth < 0) return;
  let entries;
  try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch { return; }
  for (const e of entries) {
    const full = path.join(dir, e.name);
    if (e.isDirectory()) {
      // don't descend into huge/irrelevant trees
      if (/node_modules|\$recycle|windows\\winsxs/i.test(full)) continue;
      walk(full, depth - 1, out);
    } else {
      out.push(full);
    }
  }
}

function detect(config) {
  const result = {};
  const dirs = (config.toolSearchDirs || []).filter(d => { try { return fs.existsSync(d); } catch { return false; } });
  const files = [];
  for (const d of dirs) walk(d, 4, files);

  for (const [tool, pats] of Object.entries(PATTERNS)) {
    // explicit config path
    const explicit = config.tools && config.tools[tool];
    if (explicit && fs.existsSync(explicit)) { result[tool] = { path: explicit, source: 'config' }; continue; }
    // scan
    let found = null;
    for (const f of files) {
      const base = path.basename(f).toLowerCase();
      if (pats.some(p => p.test(base))) { found = f; break; }
    }
    result[tool] = found ? { path: found, source: 'detected' } : { path: null, source: 'missing' };
  }
  return result;
}

module.exports = { detect };
