'use strict';
// blp.js — PNG<->BLP conversion by shelling out to a detected converter.
// Supports an .exe converter (BLPConverter / blp2png style) or a .py script run via python.
const { spawn } = require('child_process');
const path = require('path');

function run(cmd, args) {
  return new Promise((resolve) => {
    let out = '', err = '';
    let p;
    try { p = spawn(cmd, args, { windowsHide: true }); }
    catch (e) { return resolve({ ok: false, error: e.message }); }
    p.stdout.on('data', d => out += d);
    p.stderr.on('data', d => err += d);
    p.on('error', e => resolve({ ok: false, error: e.message }));
    p.on('close', code => resolve({ ok: code === 0, code, out, err }));
  });
}

// converterPath: path to the detected converter; input/output absolute paths.
async function convert(converterPath, input, output) {
  if (!converterPath) return { ok: false, error: 'No BLP converter configured. Set one in the Tools panel (run the ModKit install-toolkit.ps1 to fetch BLP2PNG/BLPConverter).' };
  const ext = path.extname(converterPath).toLowerCase();
  if (ext === '.py') return run('python', [converterPath, input, output]);
  return run(converterPath, [input, output]);
}

module.exports = { convert };
