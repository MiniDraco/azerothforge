'use strict';
// soap.js — talk to the worldserver's SOAP interface to run GM commands (.reload, .npc add, .additem, ...).
// Both AzerothCore and TrinityCore expose the same urn:AC / executeCommand envelope on the SOAP port
// (default 7878). Enable SOAP in worldserver.conf (SOAP.Enabled = 1) and use a GM account with console access.
const http = require('http');

function buildEnvelope(command) {
  const safe = String(command).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  return `<?xml version="1.0" encoding="utf-8"?>
<SOAP-ENV:Envelope xmlns:SOAP-ENV="http://schemas.xmlsoap.org/soap/envelope/" xmlns:ns1="urn:AC">
  <SOAP-ENV:Body>
    <ns1:executeCommand>
      <command>${safe}</command>
    </ns1:executeCommand>
  </SOAP-ENV:Body>
</SOAP-ENV:Envelope>`;
}

// Pull text out of the SOAP response body (the <result> element or a SOAP <faultstring>).
function parseResult(xml) {
  const fault = xml.match(/<faultstring>([\s\S]*?)<\/faultstring>/i);
  if (fault) return { ok: false, error: decode(fault[1].trim()) };
  const res = xml.match(/<result>([\s\S]*?)<\/result>/i);
  return { ok: true, result: decode((res ? res[1] : xml).trim()) };
}
function decode(s) { return s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&'); }

// soapCfg: { host, port, user, password }
function exec(soapCfg, command) {
  return new Promise((resolve) => {
    if (!soapCfg || !soapCfg.user) return resolve({ ok: false, error: 'SOAP not configured. Set host/port/user/password (a console-access GM account) in the Tools panel, and SOAP.Enabled=1 in worldserver.conf.' });
    const body = buildEnvelope(command);
    const auth = 'Basic ' + Buffer.from(`${soapCfg.user}:${soapCfg.password || ''}`).toString('base64');
    const req = http.request({
      host: soapCfg.host || '127.0.0.1', port: soapCfg.port || 7878, method: 'POST', path: '/',
      headers: { 'Content-Type': 'application/xml', 'Authorization': auth, 'Content-Length': Buffer.byteLength(body) },
      timeout: 8000,
    }, (res) => {
      let data = '';
      res.on('data', d => data += d);
      res.on('end', () => {
        if (res.statusCode === 401) return resolve({ ok: false, error: 'SOAP 401 — bad GM account or no console access.' });
        resolve(parseResult(data));
      });
    });
    req.on('timeout', () => { req.destroy(); resolve({ ok: false, error: 'SOAP timeout — is the worldserver up with SOAP.Enabled=1?' }); });
    req.on('error', e => resolve({ ok: false, error: e.message }));
    req.write(body); req.end();
  });
}

module.exports = { exec, buildEnvelope, parseResult };
