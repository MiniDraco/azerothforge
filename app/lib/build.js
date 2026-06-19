'use strict';
// build.js — run the WoW-ModKit build.ps1 (png->blp, assemble, pack patch-MOD.MPQ, stage server files).
// Streams output back via the onData callback so the UI console updates live.
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');

function runBuild(projectRoot, onData) {
  return new Promise((resolve) => {
    const script = path.join(projectRoot, 'build.ps1');
    if (!fs.existsSync(script)) {
      onData && onData(`build.ps1 not found at ${script}\n`);
      return resolve({ ok: false, error: 'build.ps1 not found in projectRoot' });
    }
    const p = spawn('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script], {
      cwd: projectRoot, windowsHide: true,
    });
    p.stdout.on('data', d => onData && onData(d.toString()));
    p.stderr.on('data', d => onData && onData(d.toString()));
    p.on('error', e => resolve({ ok: false, error: e.message }));
    p.on('close', code => resolve({ ok: code === 0, code }));
  });
}

module.exports = { runBuild };
