'use strict';
const $ = s => document.querySelector(s);
const $$ = s => [...document.querySelectorAll(s)];
const F = window.forge;
let CFG = {};

function status(msg){ $('#statusText').textContent = msg; }
function esc(s){ return String(s==null?'':s).replace(/[&<>]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;'}[c])); }

function table(container, columns, rows){
  if(!rows || !rows.length){ container.innerHTML = '<p class="hint">No rows.</p>'; return; }
  const cols = columns && columns.length ? columns : Object.keys(rows[0]);
  let h = '<div class="tablewrap"><table><thead><tr>'+cols.map(c=>`<th>${esc(c)}</th>`).join('')+'</tr></thead><tbody>';
  for(const r of rows){ h += '<tr>'+cols.map(c=>`<td>${esc(r[c])}</td>`).join('')+'</tr>'; }
  container.innerHTML = h + '</tbody></table></div>';
}

// ---------- panel switching ----------
function showPanel(name){
  $$('.railBtn').forEach(x=>x.classList.toggle('active', x.dataset.panel===name));
  $$('.panel').forEach(x=>x.classList.toggle('active', x.dataset.panel===name));
}
$$('.railBtn').forEach(b => b.onclick = () => showPanel(b.dataset.panel));
$$('.jump').forEach(b => b.onclick = () => showPanel(b.dataset.jump));

// generic sub-tabs
$$('.tabs').forEach(group => {
  const tabs = [...group.querySelectorAll('.tab')];
  const panes = [...group.parentElement.querySelectorAll('.tabpane')];
  tabs.forEach(t => t.onclick = () => {
    tabs.forEach(x=>x.classList.remove('active')); t.classList.add('active');
    panes.forEach(p=>p.classList.toggle('active', p.dataset.tab===t.dataset.tab));
  });
});

// file pickers
$$('.pick').forEach(b => b.onclick = async () => {
  const target = $('#'+b.dataset.target);
  const r = b.dataset.save ? await F.dialog.save({}) : await F.dialog.open({properties:['openFile']});
  if(r){ target.value = Array.isArray(r)? r[0] : r; }
});
$$('.toollaunch').forEach(b => b.onclick = async () => {
  const r = await F.tools.launch(b.dataset.tool); status(r.ok?`Launched ${b.dataset.tool}`:`Error: ${r.error}`);
});

// ---------- config / dashboard ----------
async function loadConfig(){
  CFG = await F.config.get();
  $('#coreSel').value = CFG.core || 'AC';
  $('#projPath').textContent = CFG.projectRoot || '—';
  $('#dashProject').innerHTML = `core <b>${CFG.core}</b><br>project ${esc(CFG.projectRoot||'—')}<br>game ${esc(CFG.gameDir||'—')}`;
  // tools panel config fields
  $('#cfgProject').value = CFG.projectRoot||''; $('#cfgGame').value = CFG.gameDir||'';
  const d = CFG.db||{databases:{}};
  $('#cfgHost').value=d.host||''; $('#cfgPort').value=d.port||''; $('#cfgUser').value=d.user||''; $('#cfgPass').value=d.password||'';
  $('#cfgWorld').value=(d.databases||{}).world||''; $('#cfgChars').value=(d.databases||{}).characters||''; $('#cfgAuth').value=(d.databases||{}).auth||'';
}
$('#coreSel').onchange = async () => { CFG.core = $('#coreSel').value; await F.config.save(CFG); status('Core set to '+CFG.core); };

async function detectTools(){
  status('Detecting tools…');
  const d = await F.tools.detect();
  const order = ['mpqEditor','blpConverter','wowExport','wdbxEditor','blender','noggit'];
  $('#dashTools').innerHTML = order.map(k=>{
    const t=d[k]||{}; const ok=!!t.path;
    return `<div class="toolrow"><span>${k}</span><span class="badge ${ok?'ok':'missing'}">${ok?'found':'missing'}</span></div>`;
  }).join('');
  $('#toolList').innerHTML = order.map(k=>{
    const t=d[k]||{}; const ok=!!t.path;
    return `<div class="toolcard"><div><b>${k}</b><div class="p">${esc(t.path||'not found')}</div></div>
      <div class="row">${ok?`<button class="btn launchx" data-k="${k}">Launch</button>`:''}</div></div>`;
  }).join('');
  $$('.launchx').forEach(b=>b.onclick=async()=>{ const r=await F.tools.launch(b.dataset.k); status(r.ok?`Launched ${b.dataset.k}`:r.error); });
  status('Tool detection done.');
  return d;
}
$('#btnDetect').onclick = detectTools;

// ---------- textures ----------
function fitCanvas(canvas,w,h){ const max=300; const s=Math.min(max/w,max/h,6)||1; canvas.width=Math.max(1,Math.round(w*s)); canvas.height=Math.max(1,Math.round(h*s)); }
function drawRGBA(canvas, d){
  const bin=atob(d.rgbaB64); const u=new Uint8ClampedArray(bin.length);
  for(let i=0;i<bin.length;i++) u[i]=bin.charCodeAt(i);
  const off=document.createElement('canvas'); off.width=d.width; off.height=d.height;
  off.getContext('2d').putImageData(new ImageData(u,d.width,d.height),0,0);
  fitCanvas(canvas,d.width,d.height); const ctx=canvas.getContext('2d');
  ctx.clearRect(0,0,canvas.width,canvas.height); ctx.imageSmoothingEnabled=false; ctx.drawImage(off,0,0,canvas.width,canvas.height);
}
async function previewTexture(p, canvasId, infoId){
  const canvas=$('#'+canvasId), info=$('#'+infoId); if(!p){ return; }
  const ext=p.split('.').pop().toLowerCase();
  if(ext==='blp'){
    const r=await F.blp.decode(p);
    if(!r.ok){ info.textContent='⚠ '+r.error; return; }
    drawRGBA(canvas, r.data); info.textContent=`${r.data.width}×${r.data.height} · ${r.data.format}`;
  } else if(['png','jpg','jpeg','tga','bmp','gif'].includes(ext)){
    const r=await F.image.dataUrl(p); if(!r.ok){ info.textContent='⚠ '+r.error; return; }
    const img=new Image(); img.onload=()=>{ fitCanvas(canvas,img.width,img.height); const ctx=canvas.getContext('2d'); ctx.clearRect(0,0,canvas.width,canvas.height); ctx.imageSmoothingEnabled=false; ctx.drawImage(img,0,0,canvas.width,canvas.height); info.textContent=`${img.width}×${img.height} · ${ext.toUpperCase()}`; };
    img.src=r.dataUrl;
  } else { info.textContent='no preview for .'+ext; }
}
$('#btnTexPreview').onclick = () => previewTexture($('#texIn').value.trim(),'texCanvasIn','texInfoIn');
$('#texIn').addEventListener('change', () => previewTexture($('#texIn').value.trim(),'texCanvasIn','texInfoIn'));
$('#btnConvert').onclick = async () => {
  const input=$('#texIn').value.trim(), output=$('#texOut').value.trim();
  if(!input||!output){ $('#texLog').textContent='Set both input and output paths.'; return; }
  $('#texLog').textContent='Converting…';
  await previewTexture(input,'texCanvasIn','texInfoIn');
  const r = await F.blp.convert(input,output);
  $('#texLog').textContent = r.ok ? `OK\n${r.out||''}${r.err||''}` : `FAILED: ${r.error||r.err||('exit '+r.code)}`;
  if(r.ok) await previewTexture(output,'texCanvasOut','texInfoOut');
  status(r.ok?'Converted.':'Convert failed.');
};

// ---------- DBC ----------
async function loadSchemas(){
  const list = await F.dbc.schemas();
  $('#dbcSchema').innerHTML = '<option value="">(generic / raw)</option>' + list.map(s=>`<option value="${s}">${s}</option>`).join('');
}
let lastDbc = null;
function editableTable(container, columns, rows){
  let h = '<div class="tablewrap"><table><thead><tr>'+columns.map(c=>`<th>${esc(c)}</th>`).join('')+'</tr></thead><tbody>';
  rows.forEach((r,ri)=>{ h += '<tr>'+columns.map(c=>`<td><input class="cellinp" data-r="${ri}" data-c="${esc(c)}" value="${esc(r[c])}"></td>`).join('')+'</tr>'; });
  container.innerHTML = h + '</tbody></table></div>';
}
$('#btnDbcRead').onclick = async () => {
  const file=$('#dbcFile').value.trim(); if(!file) return;
  const schema = $('#dbcSchema').value||undefined;
  const r = await F.dbc.read(file, schema);
  if(!r.ok){ $('#dbcMeta').textContent='Error: '+r.error; $('#dbcTable').innerHTML=''; $('#btnDbcSave').style.display='none'; return; }
  const d=r.data; lastDbc = { file, schema: d.schema, rows: d.rows };
  $('#dbcMeta').textContent = `${d.recordCount} records · ${d.fieldCount} fields · recordSize ${d.recordSize} · schema ${d.schema||'(raw)'}`;
  const editable = !!d.schema && d.recordCount <= 2000;
  if(editable){ editableTable($('#dbcTable'), d.columns, d.rows); $('#btnDbcSave').style.display=''; $('#dbcEditHint').textContent='cells are editable — Save writes a new .dbc (.bak kept)'; }
  else { table($('#dbcTable'), d.columns, d.rows.slice(0,500)); $('#btnDbcSave').style.display='none';
    $('#dbcEditHint').textContent = d.schema ? `${d.recordCount} rows — too many to edit inline (v0.2 cap 2000); showing first 500` : 'pick a schema to enable editing'; }
  status(`Read ${d.recordCount} DBC records.`);
};
$('#btnDbcSave').onclick = async () => {
  if(!lastDbc || !lastDbc.schema){ status('Read a schema-backed DBC first.'); return; }
  const rows = lastDbc.rows.map(r=>({...r}));
  $$('#dbcTable .cellinp').forEach(inp=>{ rows[+inp.dataset.r][inp.dataset.c] = inp.value; });
  if(!confirm(`Write ${rows.length} records back to:\n${lastDbc.file}\n(a .bak of the original is kept)`)) return;
  const r = await F.dbc.save(lastDbc.file, lastDbc.schema, rows);
  if(r.ok){ status(`Saved ${r.data.bytes} bytes. Backup: ${r.data.backup||'(existing)'}`); lastDbc.rows = rows; }
  else status('Save failed: '+r.error);
};

// ---------- database ----------
async function testDb(){
  status('Testing DB…'); const r = await F.db.test();
  const ok = Object.values(r).every(v=>v==='ok');
  $('#dbStatus').textContent = Object.entries(r).map(([k,v])=>`${k}: ${v}`).join('  |  ');
  $('#statusDot').className = 'dot '+(ok?'ok':'err');
  status(ok?'DB connected.':'DB issues — see status.');
}
$('#btnTestDb').onclick = testDb; $('#btnTestDb2').onclick = testDb;
function makeDbEditor(cfg){
  let originals = [];
  const el = id => $('#'+cfg[id]);
  function toggle(on){ el('pbtn').style.display=on?'':'none'; el('abtn').style.display='none'; }
  async function search(){
    const r = await cfg.fetch(el('search').value.trim());
    if(!r.ok){ el('tbl').innerHTML='<p class="hint">'+esc(r.error)+'</p>'; toggle(false); return; }
    originals = r.data.rows.map(x=>({...x}));
    editableTable(el('tbl'), r.data.columns, r.data.rows);
    el('preview').style.display='none'; el('preview').textContent='';
    toggle(r.data.rows.length>0); status(`${r.data.rows.length} rows (edit cells, then Preview).`);
  }
  function collect(){
    const byRow={};
    [...el('tbl').querySelectorAll('.cellinp')].forEach(inp=>{ const r=+inp.dataset.r; (byRow[r]=byRow[r]||{})[inp.dataset.c]=inp.value; });
    const updates=[];
    Object.keys(byRow).forEach(ri=>{ const orig=originals[ri]; if(!orig) return; const changes={};
      for(const c in byRow[ri]){ if(c===cfg.pk) continue; if(String(orig[c])!==String(byRow[ri][c])) changes[c]=byRow[ri][c]; }
      if(Object.keys(changes).length) updates.push({ pkVal: orig[cfg.pk], changes }); });
    return updates;
  }
  el('search').addEventListener('keydown',e=>{ if(e.key==='Enter') search(); });
  el('btn').onclick = search;
  el('pbtn').onclick = async () => {
    const updates=collect();
    if(!updates.length){ el('preview').style.display=''; el('preview').textContent='No changes detected.'; el('abtn').style.display='none'; return; }
    const r=await F.db.preview(cfg.table,updates);
    el('preview').style.display=''; el('preview').textContent = r.ok? '-- DRY RUN — nothing applied yet:\n'+r.data.sql : 'Error: '+r.error;
    el('abtn').style.display = r.ok?'':'none'; status(`${updates.length} row(s) changed — review SQL, then Apply.`);
  };
  el('abtn').onclick = async () => {
    const updates=collect(); if(!updates.length) return;
    if(!confirm(`Apply ${updates.length} UPDATE(s) to ${cfg.table} on the LIVE database?`)) return;
    const r=await F.db.apply(cfg.table,updates);
    status(r.ok?`Applied — ${r.data.affected} row(s) changed.`:'Apply failed: '+r.error);
    if(r.ok) search();
  };
}
makeDbEditor({table:'creature_template',pk:'entry',fetch:F.db.creatures,search:'crSearch',btn:'btnCr',tbl:'crTable',pbtn:'btnCrPreview',abtn:'btnCrApply',preview:'crPreview'});
makeDbEditor({table:'item_template',pk:'entry',fetch:F.db.items,search:'itSearch',btn:'btnIt',tbl:'itTable',pbtn:'btnItPreview',abtn:'btnItApply',preview:'itPreview'});
$('#btnSql').onclick = async () => {
  const r=await F.db.query($('#sqlWhich').value, $('#sqlBox').value);
  r.ok?table($('#sqlTable'),r.data.columns,r.data.rows):($('#sqlTable').innerHTML='<p class="hint">'+esc(r.error)+'</p>');
};

// ---------- scripts ----------
const SNIPPETS = {
  'Eluna: gossip NPC': `local NPC = 700100\nlocal function onGossip(event, player, unit)\n  player:GossipMenuAddItem(0, "Hello!", 0, 1)\n  player:GossipSendMenu(1, unit)\nend\nRegisterCreatureGossipEvent(NPC, 1, onGossip)`,
  'Eluna: chat command': `RegisterPlayerEvent(42, function(event, player, msg, Type, lang)\n  if msg == "#hi" then player:SendBroadcastMessage("Hi!") return false end\nend)`,
  'SQL: creature_template': `DELETE FROM creature_template WHERE entry=700100;\nINSERT INTO creature_template (entry,name,minlevel,maxlevel,faction,unit_class) VALUES\n(700100,'My NPC',80,80,35,1);`,
  'SQL: npc_vendor': `DELETE FROM npc_vendor WHERE entry=700100;\nINSERT INTO npc_vendor (entry,item) VALUES (700100,700200);`,
};
$('#snips').innerHTML = Object.keys(SNIPPETS).map(k=>`<button class="btn snip" data-k="${esc(k)}">${esc(k)}</button>`).join('');
$$('.snip').forEach(b=>b.onclick=()=>{ const ed=$('#editor'); ed.value += (ed.value?'\n\n':'')+SNIPPETS[b.dataset.k]; });
$$('#scripts .pick').forEach(b=>b.onclick=async()=>{ const r=await F.dialog.open({properties:['openFile']}); if(r){ $('#scriptPath').value=r[0]; const f=await F.file.read(r[0]); if(f.ok) $('#editor').value=f.text; } });
$('#btnScriptSave').onclick = async () => {
  const p=$('#scriptPath').value.trim(); if(!p){ status('Set a file path first.'); return; }
  const r=await F.file.write(p,$('#editor').value); status(r.ok?'Saved '+p:'Save failed: '+r.error);
};

// ---------- scaffold (templates + friendly combo-boxes -> WoW data; manual entry always allowed) ----------
const num = id => Number($('#'+id).value);
function fillSelect(id, pairs, val){ const el=$('#'+id); if(!el) return; el.innerHTML=pairs.map(([v,l])=>`<option value="${v}">${esc(l)}</option>`).join(''); if(val!=null) el.value=String(val); }
function updateHint(id){ const inp=$('#'+id), h=$('#h_'+id); if(!inp||!h) return; const pairs=inp.__pairs||[]; const v=inp.value.trim();
  const m=pairs.find(p=>String(p[0])===v); h.textContent = v===''?'' : (m?'→ '+m[1]:'✎ custom value'); h.classList.toggle('isCustom', !m && v!==''); }
function fillData(id, pairs, val){ const dl=$('#dl_'+id); if(dl) dl.innerHTML=pairs.map(([v,l])=>`<option value="${v}">${esc(l)}</option>`).join('');
  const inp=$('#'+id); if(inp){ inp.__pairs=pairs; if(val!=null) inp.value=String(val);
    if(!inp.__wired){ inp.addEventListener('input',()=>updateHint(id)); inp.__wired=1; } updateHint(id); } }
function setVal(id,v){ const el=$('#'+id); if(el && v!=null){ el.value=String(v); updateHint(id); } }
let lastScaffold=null;

function initScaffold(){
  const W=window.WOW; if(!W) return;
  fillData('i_class', W.itemClass, 2);
  fillData('i_quality', W.quality, 4);
  fillData('i_slot', W.inventoryType, 17);
  fillData('i_s1t', W.stat, 4);
  fillData('i_s2t', W.stat, 0);
  const refreshSub=(keep)=>{ const c=num('i_class'); fillData('i_subclass', W.itemSubclass[c]||[[0,'(any)']], keep!=null?keep:$('#i_subclass').value); };
  refreshSub(8);
  $('#i_class').addEventListener('input', ()=>refreshSub());
  fillData('c_faction', W.faction, 35);
  fillData('c_rank', W.rank, 0);
  $('#c_npcflags').innerHTML = W.npcflag.map(([v,l])=>`<label class="flagItem"><input type="checkbox" class="cflag" value="${v}"> ${esc(l)}</label>`).join('');
  // quest + spell combos
  fillData('q_xp', W.xpDifficulty, 2);
  fillData('s_base', W.baseSpell, 133);
  fillData('s_effect', W.spellEffect, 2);
  fillData('s_school', W.spellSchool, 4);
  // template selectors
  fillSelect('i_template', W.itemArchetypes.map((a,i)=>[i,a.name]), 0);
  fillSelect('c_template', W.creatureArchetypes.map((a,i)=>[i,a.name]), 0);
  fillSelect('q_template', W.questArchetypes.map((a,i)=>[i,a.name]), 0);
  fillSelect('s_template', W.spellArchetypes.map((a,i)=>[i,a.name]), 0);
  $('#i_template').onchange=()=>applyItemTpl(W.itemArchetypes[num('i_template')]);
  $('#c_template').onchange=()=>applyCreatureTpl(W.creatureArchetypes[num('c_template')]);
  $('#q_template').onchange=()=>applyQuestTpl(W.questArchetypes[num('q_template')]);
  $('#s_template').onchange=()=>applySpellTpl(W.spellArchetypes[num('s_template')]);
}
function applyQuestTpl(t){ if(!t||t.name[0]==='—') return;
  setVal('q_kill', t.kill?($('#q_kill').value||'900100'):0); setVal('q_killcount', t.killCount||0);
  setVal('q_collect', t.collect?($('#q_collect').value||'90000'):0); setVal('q_collectcount', t.collectCount||0);
  setVal('q_money', t.money||0); setVal('q_xp', t.xp||0);
  status('Quest template applied — set IDs/text, then Generate. (Kill/Collect 0 = not used.)');
}
function applySpellTpl(t){ if(!t||t.base==null) return;
  setVal('s_base',t.base); setVal('s_effect',t.effect||0); setVal('s_school',t.school||0);
  setVal('s_amount',t.amount||0); setVal('s_mana',t.mana||0); setVal('s_cd',t.cooldown||0);
  status('Spell template applied — name it, tweak fields, Generate. (0 = keep the base value.)');
}
function applyItemTpl(t){ if(!t||t.class==null) return;
  setVal('i_class',t.class); fillData('i_subclass', window.WOW.itemSubclass[t.class]||[[0,'(any)']], t.subclass);
  setVal('i_quality',t.quality); setVal('i_slot',t.slot);
  setVal('i_s1t',t.stat1||0); setVal('i_s1v',t.stat1v||0); setVal('i_s2t',t.stat2||0); setVal('i_s2v',t.stat2v||0);
  setVal('i_mind',t.mind||0); setVal('i_maxd',t.maxd||0); setVal('i_speed',t.speed||0);
  status('Template applied — rename it & tweak values (every box still takes a manual value), then Generate.');
}
function applyCreatureTpl(t){ if(!t||t.npcflag==null) return;
  setVal('c_faction',t.faction); setVal('c_rank',t.rank); setVal('c_scale',t.scale); setVal('c_npcraw',0);
  $$('.cflag').forEach(cb=>{ cb.checked = (t.npcflag & Number(cb.value))!==0; });
  status('Template applied — set a name & model, then Generate.');
}
function readNpcflag(){ const raw=num('c_npcraw'); if(raw>0) return raw; let f=0; $$('.cflag').forEach(cb=>{ if(cb.checked) f|=Number(cb.value); }); return f; }
function afterGenerate(r, reloads){
  lastScaffold={ sql:r.sql, reloads };
  $('#scaffoldOut').textContent = r.sql + (r.written?`\n-- written to: ${r.written}`:'');
  $('#scaffoldPipe').style.display=''; $('#scaffoldPipeMsg').textContent='';
  status(r.written?'SQL written to 20-source/sql/.':'SQL generated.');
}
$('#btnGenCreature').onclick = async () => {
  const opts={entry:num('c_entry'),name:$('#c_name').value,subname:$('#c_sub').value,model:num('c_model'),
    minLevel:num('c_min'),maxLevel:num('c_max'),faction:num('c_faction'),npcflag:readNpcflag(),rank:num('c_rank'),scale:num('c_scale'),
    spawnMap:num('c_map'),x:num('c_x'),y:num('c_y'),z:num('c_z'),o:num('c_o')};
  afterGenerate(await F.scaffold.generate('creature',opts), ['.reload creature_template']);
};
$('#btnGenItem').onclick = async () => {
  const opts={entry:num('i_entry'),name:$('#i_name').value,display:num('i_display'),class:num('i_class'),subclass:num('i_subclass'),
    quality:num('i_quality'),slot:num('i_slot'),itemLevel:num('i_ilvl'),reqLevel:num('i_req'),
    stat1Type:num('i_s1t'),stat1Val:num('i_s1v'),stat2Type:num('i_s2t'),stat2Val:num('i_s2v'),
    minDmg:num('i_mind'),maxDmg:num('i_maxd'),speed:num('i_speed')};
  afterGenerate(await F.scaffold.generate('item',opts), ['.reload item_template']);
};
$('#btnGenQuest').onclick = async () => {
  const opts={id:num('q_id'),title:$('#q_title').value,questLevel:num('q_qlevel'),minLevel:num('q_minlevel'),
    kill:num('q_kill'),killCount:num('q_killcount'),collect:num('q_collect'),collectCount:num('q_collectcount'),
    money:num('q_money'),xp:num('q_xp'),rewItem:num('q_rewitem'),rewQty:num('q_rewqty'),
    giver:num('q_giver'),prev:num('q_prev'),next:num('q_next'),objText:$('#q_objtext').value,description:$('#q_desc').value};
  const reloads=['.reload quest_template']; if(opts.giver>0) reloads.push('.reload creature_queststarter','.reload creature_questender');
  afterGenerate(await F.scaffold.generate('quest',opts), reloads);
};
$('#btnGenSpell').onclick = async () => {
  const opts={id:num('s_id'),name:$('#s_name').value,base:num('s_base'),effect:num('s_effect'),school:num('s_school'),
    amount:num('s_amount'),mana:num('s_mana'),cooldown:num('s_cd'),desc:$('#s_desc').value};
  afterGenerate(await F.scaffold.generate('spell',opts), ['.reload spell_dbc']);
};
$('#btnScaffoldApply').onclick = async () => {
  if(!lastScaffold) return; $('#scaffoldPipeMsg').textContent='Applying…';
  const r=await F.db.runScript('world', lastScaffold.sql);
  $('#scaffoldPipeMsg').textContent = r.ok?`✓ applied ${r.data.statements} statement(s) to world DB`:'✗ '+r.error;
  status(r.ok?'Applied to world DB.':'Apply failed.');
};
$('#btnScaffoldReload').onclick = async () => {
  if(!lastScaffold || !lastScaffold.reloads) return;
  $('#scaffoldPipeMsg').textContent='Reloading…'; const out=[];
  for(const cmd of lastScaffold.reloads){ const r=await F.soap.exec(cmd); out.push((r.ok?'✓ ':'✗ ')+cmd); }
  $('#scaffoldPipeMsg').textContent = out.join('  ');
};

// ---------- console (SOAP) ----------
const SOAP_SNIPS = ['.server info','.reload eluna','.reload creature_template','.reload item_template','.reload gossip_menu','.reload smart_scripts','.reload conditions'];
$('#soapSnips').innerHTML = SOAP_SNIPS.map(c=>`<button class="btn snip soapq" data-c="${esc(c)}">${esc(c)}</button>`).join('');
async function runSoap(cmd){
  if(!cmd) return; const el=$('#soapLog');
  el.textContent += `> ${cmd}\n`;
  const r = await F.soap.exec(cmd);
  el.textContent += (r.ok ? (r.result||'(no output)') : 'ERROR: '+r.error) + '\n\n';
  el.scrollTop = el.scrollHeight; status(r.ok?'Command sent.':'SOAP error.');
}
$('#btnSoap').onclick = () => runSoap($('#soapCmd').value.trim());
$('#soapCmd').addEventListener('keydown', e => { if(e.key==='Enter') runSoap($('#soapCmd').value.trim()); });
$$('.soapq').forEach(b=>b.onclick=()=>{ $('#soapCmd').value=b.dataset.c; runSoap(b.dataset.c); });

// ---------- build ----------
F.build.onData(chunk => { const el=$('#buildLog'); el.textContent += chunk; el.scrollTop = el.scrollHeight; });
$('#btnBuild').onclick = async () => {
  $('#buildLog').textContent=''; status('Building…');
  const r = await F.build.run();
  status(r.ok?'Build finished.':'Build failed.');
  $('#buildLog').textContent += `\n[exit ${r.code ?? '?'}] ${r.error||''}`;
};

// ---------- assets tree ----------
$('#btnLoadTree').onclick = async () => {
  status('Loading tree…'); const r = await F.project.tree();
  const filter = $('#assetFilter').value.trim().toLowerCase();
  const items = r.entries.filter(e => !filter || e.rel.toLowerCase().includes(filter));
  $('#tree').innerHTML = items.map(e=>{
    const depth = (e.rel.match(/[\\/]/g)||[]).length;
    return `<div class="tnode ${e.dir?'dir':''}" data-path="${esc(e.path)}" data-dir="${e.dir}" style="padding-left:${6+depth*14}px">${e.dir?'📁':'📄'} ${esc(e.name)}</div>`;
  }).join('');
  $$('#tree .tnode').forEach(n=>n.onclick=()=>openAsset(n.dataset.path, n.dataset.dir==='true'));
  status(`${items.length} entries.`);
};
$('#assetFilter').oninput = () => { if($('#tree').children.length) $('#btnLoadTree').click(); };
async function openAsset(p, isDir){
  if(isDir) return;
  const ext = p.split('.').pop().toLowerCase();
  if(['sql','lua','txt','md','conf','ps1','sh','py','json','xml','toc'].includes(ext)){
    $('#scriptPath').value=p; const f=await F.file.read(p); if(f.ok) $('#editor').value=f.text;
    $$('.railBtn').forEach(x=>x.classList.toggle('active',x.dataset.panel==='scripts'));
    $$('.panel').forEach(x=>x.classList.toggle('active',x.dataset.panel==='scripts'));
  } else if(ext==='dbc'){
    $('#dbcFile').value=p; $$('.railBtn').forEach(x=>x.classList.toggle('active',x.dataset.panel==='dbc'));
    $$('.panel').forEach(x=>x.classList.toggle('active',x.dataset.panel==='dbc'));
  } else if(['png','blp','jpg','jpeg','tga','bmp','gif'].includes(ext)){
    $('#texIn').value=p; $$('.railBtn').forEach(x=>x.classList.toggle('active',x.dataset.panel==='textures'));
    $$('.panel').forEach(x=>x.classList.toggle('active',x.dataset.panel==='textures'));
    previewTexture(p,'texCanvasIn','texInfoIn');
  } else { status('No viewer for .'+ext); }
}

// ---------- viewport / blender ----------
$('#btnBlender').onclick = async () => { const r=await F.blender.launch({runBridge:true}); $('#vpLog').textContent=r.ok?`Blender launched (pid ${r.pid}) with bridge.`:`Error: ${r.error}`; };
$('#btnBlenderInfo').onclick = async () => { $('#vpLog').textContent='Querying Blender…'; const r=await F.blender.info(); $('#vpLog').textContent = r.ok?(r.out||'').trim():`Error: ${r.error||r.err}`; };
(function grid(){ const c=$('#vp'); if(!c) return; const ctx=c.getContext('2d');
  function draw(){ const w=c.width=c.clientWidth, h=c.height=c.clientHeight; ctx.clearRect(0,0,w,h);
    ctx.strokeStyle='#1b1e26'; for(let x=0;x<w;x+=28){ctx.beginPath();ctx.moveTo(x,0);ctx.lineTo(x,h);ctx.stroke();}
    for(let y=0;y<h;y+=28){ctx.beginPath();ctx.moveTo(0,y);ctx.lineTo(w,y);ctx.stroke();} }
  draw(); window.addEventListener('resize',draw); })();

// ---------- save settings ----------
$('#btnSaveCfg').onclick = async () => {
  CFG.projectRoot=$('#cfgProject').value.trim(); CFG.gameDir=$('#cfgGame').value.trim(); CFG.core=$('#coreSel').value;
  CFG.db = CFG.db||{databases:{}};
  CFG.db.host=$('#cfgHost').value.trim(); CFG.db.port=Number($('#cfgPort').value)||3306;
  CFG.db.user=$('#cfgUser').value.trim(); CFG.db.password=$('#cfgPass').value;
  CFG.db.databases={world:$('#cfgWorld').value.trim(),characters:$('#cfgChars').value.trim(),auth:$('#cfgAuth').value.trim()};
  await F.config.save(CFG); $('#cfgSaved').textContent=' saved ✓'; setTimeout(()=>$('#cfgSaved').textContent='',1800);
  loadConfig();
};

// ---------- Quests (gamified learn-by-doing) ----------
const QKEY='af-quests', XP_STEP=10, XP_BONUS=40;
const Q_ICON={dashboard:'🏠',assets:'📁',textures:'🖼',dbc:'🗃',database:'🛢',scripts:'📜',scaffold:'✨',build:'📦',console:'🖥',viewport:'🧊',tools:'🔧','in-game':'🎮'};
let QUESTS=[], curQuest=null;
const qProg=()=>{ try{return JSON.parse(localStorage.getItem(QKEY)||'{}');}catch{return{};} };
const qSaveP=p=>localStorage.setItem(QKEY,JSON.stringify(p));
const stepsDone=id=>new Set(qProg()[id]||[]);
function inlineMd(t){ return esc(t).replace(/\*\*(.+?)\*\*/g,'<b>$1</b>').replace(/`([^`]+)`/g,'<code>$1</code>'); }
function computeXP(){ const p=qProg(); let xp=0,done=0; for(const q of QUESTS){ const n=(p[q.lesson]||[]).length, tot=(q.steps||[]).length;
  xp+=n*XP_STEP; if(tot&&n>=tot){ xp+=XP_BONUS; done++; } } return {xp,done}; }
function refreshHud(){ const {xp,done}=computeXP(); $('#qLevel').textContent=Math.floor(xp/100)+1;
  $('#qXpFill').style.width=(xp%100)+'%'; $('#qXpText').textContent=xp+' XP'; $('#qDone').textContent=done; $('#qTotal').textContent=QUESTS.length; }
async function loadQuests(){ QUESTS=await F.quests.list(); renderQuestList(); refreshHud(); }
function renderQuestList(){
  const p=qProg();
  $('#questList').innerHTML = QUESTS.length ? QUESTS.map(q=>{
    const n=(p[q.lesson]||[]).length, tot=(q.steps||[]).length, pct=tot?Math.round(n/tot*100):0, done=tot&&n>=tot;
    return `<button class="qLi ${curQuest&&curQuest.lesson===q.lesson?'active':''} ${done?'qLiDone':''}" data-id="${q.lesson}">
      <span class="qLiTitle">${done?'🏆 ':''}${esc(q.title||q.lesson)}</span>
      <span class="qLiMeta">${q.lesson} · ${n}/${tot}</span>
      <span class="qLiBar"><span style="width:${pct}%"></span></span></button>`;
  }).join('') : '<p class="hint">No quests found. (They live in <code>learn/quests/</code>.)</p>';
  $$('#questList .qLi').forEach(b=>b.onclick=()=>openQuest(b.dataset.id));
}
function openQuest(id){ curQuest=QUESTS.find(q=>q.lesson===id); if(!curQuest) return; renderQuestList(); renderQuestDetail(); }
function renderQuestDetail(){
  const q=curQuest, set=stepsDone(q.lesson);
  const steps=(q.steps||[]).map((s,i)=>{
    const go = s.panel && s.panel!=='in-game' ? `<button class="qGo" data-panel="${s.panel}">${Q_ICON[s.panel]||'▸'} Go to ${s.panel} →</button>`
      : (s.panel==='in-game'?`<span class="qpanel">🎮 do this in the WoW client</span>`:'');
    const cmd = s.cmd ? `<button class="qcmd" data-cmd="${esc(s.cmd)}">⧉ <code>${esc(s.cmd)}</code></button>`:'';
    const verify = s.verify? `<div class="qverify">✓ ${inlineMd(s.verify)}</div>`:'';
    return `<li class="qstep ${set.has(i)?'qdone':''}" data-i="${i}"><label><input type="checkbox" ${set.has(i)?'checked':''}>
      <span class="qnum">${i+1}</span><span class="qtext">${inlineMd(s.text)}</span></label>
      <div class="qactions">${go}${cmd}</div>${verify}</li>`;
  }).join('');
  $('#questDetail').innerHTML = `<div class="qdHead"><h2>${esc(q.title||q.lesson)}</h2><span class="qdLesson">${esc(q.lesson)}</span></div>
    ${q.intro?`<p class="qdIntro">${inlineMd(q.intro)}</p>`:''}<ol class="qsteps">${steps}</ol>`;
  $$('#questDetail .qstep input').forEach(cb=>cb.onchange=()=>{ const li=cb.closest('.qstep'); li.classList.toggle('qdone',cb.checked); toggleStep(q.lesson,+li.dataset.i,cb.checked); });
  $$('#questDetail .qGo').forEach(b=>b.onclick=()=>{ showPanel(b.dataset.panel); status(`Quest step → do it in the ${b.dataset.panel} panel, then check it off.`); });
  $$('#questDetail .qcmd').forEach(b=>b.onclick=()=>{ navigator.clipboard?.writeText(b.dataset.cmd); b.classList.add('copied'); setTimeout(()=>b.classList.remove('copied'),900); });
}
function toggleStep(id,i,on){
  const p=qProg(), set=new Set(p[id]||[]), before=set.size, tot=(QUESTS.find(q=>q.lesson===id).steps||[]).length;
  on?set.add(i):set.delete(i); p[id]=[...set]; qSaveP(p); refreshHud(); renderQuestList();
  if(on && set.size>=tot && before<tot) celebrate(`Quest complete — ${curQuest.title}!  +${tot*XP_STEP+XP_BONUS} XP`);
}
function celebrate(msg){ const t=document.createElement('div'); t.className='qToast'; t.textContent='🏆 '+msg;
  document.body.appendChild(t); requestAnimationFrame(()=>t.classList.add('show'));
  setTimeout(()=>{ t.classList.remove('show'); setTimeout(()=>t.remove(),300); },2800); }
$('#qReset').onclick=()=>{ if(confirm('Reset ALL quest progress?')){ localStorage.removeItem(QKEY); curQuest&&renderQuestDetail(); renderQuestList(); refreshHud(); } };

// ---------- boot ----------
(async function init(){
  initScaffold();
  await loadConfig();
  await loadSchemas();
  await detectTools();
  await loadQuests();
  status('Ready.');
})();
