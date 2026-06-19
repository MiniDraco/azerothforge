'use strict';
// blender.js — "roll Blender in": detect Blender and launch it, optionally headless with a bridge script.
// The bridge script (bridge/forge_bridge.py) is handed to Blender via --python so AzerothForge can
// drive import/export of WoW models through the installed WoW Blender addons.
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');

const BRIDGE = path.join(__dirname, '..', 'bridge', 'forge_bridge.py');

// Open Blender interactively (optionally opening a .blend, optionally running the bridge on launch).
function launch(blenderPath, { blendFile = null, runBridge = false, args = [] } = {}) {
  return new Promise((resolve) => {
    if (!blenderPath || !fs.existsSync(blenderPath)) return resolve({ ok: false, error: 'Blender not found. Set its path in the Tools panel.' });
    const a = [];
    if (blendFile) a.push(blendFile);
    if (runBridge && fs.existsSync(BRIDGE)) a.push('--python', BRIDGE, '--', ...args);
    try {
      const p = spawn(blenderPath, a, { detached: true, stdio: 'ignore', windowsHide: false });
      p.unref();
      resolve({ ok: true, pid: p.pid });
    } catch (e) { resolve({ ok: false, error: e.message }); }
  });
}

// Headless conversion/round-trip: blender --background --python bridge -- <op> <in> <out>
function headless(blenderPath, op, input, output) {
  return new Promise((resolve) => {
    if (!blenderPath || !fs.existsSync(blenderPath)) return resolve({ ok: false, error: 'Blender not found.' });
    if (!fs.existsSync(BRIDGE)) return resolve({ ok: false, error: 'Bridge script missing.' });
    let out = '', err = '';
    const p = spawn(blenderPath, ['--background', '--python', BRIDGE, '--', op, input, output], { windowsHide: true });
    p.stdout.on('data', d => out += d);
    p.stderr.on('data', d => err += d);
    p.on('error', e => resolve({ ok: false, error: e.message }));
    p.on('close', code => resolve({ ok: code === 0, code, out, err }));
  });
}

module.exports = { launch, headless, BRIDGE };
