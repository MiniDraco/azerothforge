// WoW ModKit course — sidebar nav, markdown lessons, progress tracking.
const MODULES = [
  { name: 'Get Started', lessons: [
    { id: '00-install', title: 'Install the Toolkit' },
    { id: '01-engine',  title: 'Engine Setup — Dev Server' },
  ]},
  { name: 'Make Content', lessons: [
    { id: '02-texture',  title: 'Texture Reskin' },
    { id: '03-item',     title: 'Custom Item / Weapon' },
    { id: '04-creature', title: 'Custom Creature + Model' },
  ]},
  { name: 'Bring It Alive', lessons: [
    { id: '05-lua',   title: 'Lua Events & NPCs' },
    { id: '06-story', title: 'Quests & Story' },
  ]},
  { name: 'Populate the World', lessons: [
    { id: '07-vendors-loot', title: 'Vendors, Trainers & Loot' },
    { id: '08-smartai',      title: 'SmartAI — No-Code AI' },
  ]},
  { name: 'Spells & Magic', lessons: [
    { id: '09-spells',             title: 'Custom Spells & Effects' },
    { id: '10-mounts-pets-sounds', title: 'Mounts, Pets & Sounds' },
  ]},
  { name: 'Build the World', lessons: [
    { id: '11-gameobjects',       title: 'GameObjects & Props' },
    { id: '12-dungeons-bosses',   title: 'Dungeons & Boss Encounters' },
    { id: '13-phasing-conditions',title: 'Phasing & Conditions' },
  ]},
  { name: 'Make It Cinematic', lessons: [
    { id: '14-cutscenes',     title: 'Cutscenes & Cinematics' },
    { id: '15-world-editing', title: 'World Editing — Noggit & WMO' },
  ]},
  { name: 'Power-Ups', lessons: [
    { id: '16-modules',  title: 'The Module Ecosystem' },
    { id: '17-ui-addons',title: 'Custom UI & AddOns' },
  ]},
  { name: 'Ship & Master', lessons: [
    { id: '18-packaging', title: 'Packaging & Distribution' },
    { id: '19-debugging', title: 'Debugging & Troubleshooting' },
    { id: '20-cpp',       title: 'C++ Core Scripting' },
  ]},
  { name: 'Custom Character Systems', lessons: [
    { id: '21-races',                    title: 'Custom Playable Races' },
    { id: '22-classes-talents',          title: 'Classes, Talents & Glyphs' },
    { id: '23-achievements-titles-factions', title: 'Achievements, Titles & Factions' },
    { id: '24-professions',              title: 'Professions & Recipes' },
  ]},
  { name: 'Advanced World & PvP', lessons: [
    { id: '25-transports-vehicles', title: 'Transports & Vehicles' },
    { id: '26-pvp',                 title: 'Battlegrounds & Arenas' },
    { id: '27-events-triggers',     title: 'Game Events & Triggers' },
  ]},
  { name: 'Item Mastery', lessons: [
    { id: '28-item-sets-gems', title: 'Item Sets, Gems & Enchants' },
    { id: '29-currencies',     title: 'Currencies & Economy' },
  ]},
  { name: 'Run the Realm', lessons: [
    { id: '30-server-config', title: 'Server Config & Rates' },
    { id: '31-website',       title: 'Account & Website Integration' },
    { id: '32-backups',       title: 'Backups & Version Control' },
    { id: '33-security',      title: 'Security & Anti-Cheat' },
    { id: '34-performance',   title: 'Performance & Scaling' },
  ]},
  { name: 'Polish & Mastery', lessons: [
    { id: '35-localization',  title: 'Localization' },
    { id: '36-animations-fx', title: 'Animations & Visual FX' },
    { id: '38-loose-ends',    title: 'Loose Ends — Every System' },
    { id: '37-reference',     title: 'Reference & Cheat-Sheets' },
  ]},
  { name: 'Launch & Grow Your Server', lessons: [
    { id: '39-hosting',          title: 'Hosting & Going Live' },
    { id: '40-staff-moderation', title: 'Staff, Moderation & Community' },
    { id: '41-growth',           title: 'Growth & Marketing' },
    { id: '42-legal',            title: 'Legal, Safety & Donations' },
  ]},
];
const ORDER = MODULES.flatMap(m => m.lessons.map(l => l.id));
const LMAP = Object.fromEntries(MODULES.flatMap(m => m.lessons.map(l => [l.id, l])));
const PROGRESS_KEY = 'modkit-progress';

const $ = (s) => document.querySelector(s);
let done = new Set(JSON.parse(localStorage.getItem(PROGRESS_KEY) || '[]'));
let current = null;

function saveProgress() { localStorage.setItem(PROGRESS_KEY, JSON.stringify([...done])); updateProgress(); }
function updateProgress() {
  $('#doneCount').textContent = done.size;
  $('#totalCount').textContent = ORDER.length;
  $('#progressFill').style.width = (ORDER.length ? (done.size / ORDER.length * 100) : 0) + '%';
  document.querySelectorAll('.navItem').forEach(n => n.classList.toggle('done', done.has(n.dataset.id)));
}

function buildSidebar() {
  const nav = $('#sidebar'); nav.innerHTML = '';
  let n = 0;
  for (const mod of MODULES) {
    const h = document.createElement('div'); h.className = 'modTitle'; h.textContent = mod.name; nav.appendChild(h);
    for (const lesson of mod.lessons) {
      n++;
      const a = document.createElement('a');
      a.className = 'navItem'; a.dataset.id = lesson.id; a.href = '#' + lesson.id;
      a.innerHTML = `<span class="num">${String(n).padStart(2,'0')}</span><span class="lt">${lesson.title}</span>` +
                    (lesson.wip ? `<span class="wip">soon</span>` : `<span class="check">✓</span>`);
      nav.appendChild(a);
    }
  }
}

async function loadLesson(id) {
  if (!LMAP[id]) id = ORDER[0];
  current = id;
  $('.lessonNav').style.display = '';
  document.querySelectorAll('.navItem').forEach(n => n.classList.toggle('active', n.dataset.id === id));
  const el = $('#lesson');
  el.innerHTML = '<p class="muted">Loading…</p>';
  try {
    const res = await fetch('lessons/' + id + '.md', { cache: 'no-cache' });
    if (!res.ok) throw new Error('not found');
    const md = await res.text();
    el.innerHTML = marked.parse(md);
    el.querySelectorAll('pre code').forEach(b => { try { hljs.highlightElement(b); } catch {} });
    el.querySelectorAll('a[href^="http"]').forEach(a => { a.target = '_blank'; a.rel = 'noopener'; });
    // wrap images in figures with captions (uses the alt text)
    el.querySelectorAll('img').forEach(img => {
      const fig = document.createElement('figure'); fig.className = 'figure';
      img.parentNode.insertBefore(fig, img); fig.appendChild(img);
      if (img.alt) { const cap = document.createElement('figcaption'); cap.textContent = img.alt; fig.appendChild(cap); }
    });
    // turn links into 'files/...' into download buttons
    el.querySelectorAll('a[href^="files/"]').forEach(a => { a.classList.add('filedl'); a.setAttribute('download', ''); });
    // convert cross-lesson .md links into in-course hash routes (so clicking them navigates)
    el.querySelectorAll('a[href$=".md"]').forEach(a => {
      const lid = a.getAttribute('href').replace(/^.*\//, '').replace(/\.md$/, '');
      a.setAttribute('href', '#' + lid);
    });
    // give section headings stable ids + build a clickable "In this lesson" table of contents
    const heads = [...el.querySelectorAll('h2')];
    heads.forEach(h => { if (!h.id) h.id = slugify(h.textContent); });
    if (heads.length >= 3) {
      const toc = document.createElement('nav'); toc.className = 'lessonToc';
      toc.innerHTML = '<div class="tocTitle">In this lesson</div><ul>' +
        heads.map(h => `<li><a href="#${h.id}">${h.textContent}</a></li>`).join('') + '</ul>';
      const h1 = el.querySelector('h1');
      if (h1) h1.insertAdjacentElement('afterend', toc); else el.prepend(toc);
    }
    await renderQuest(id, el);
  } catch {
    el.innerHTML = `<h1>${LMAP[id].title}</h1><blockquote>This lesson is being written. Check back soon — the
      course structure is here so you can see what's coming.</blockquote>`;
  }
  // complete button state
  const cb = $('#completeBtn');
  cb.classList.toggle('isdone', done.has(id));
  cb.textContent = done.has(id) ? '✓ Completed — continue →' : 'Mark complete & continue →';
  window.scrollTo(0, 0);
  updateProgress();
}

function go(delta) {
  const i = ORDER.indexOf(current);
  const j = Math.min(ORDER.length - 1, Math.max(0, i + delta));
  location.hash = ORDER[j];
}

function renderWelcome() {
  current = null;
  document.querySelectorAll('.navItem').forEach(n => n.classList.remove('active'));
  $('.lessonNav').style.display = 'none';
  const firstUndone = ORDER.find(id => !done.has(id)) || ORDER[0];
  const resume = (done.size > 0 && done.size < ORDER.length)
    ? `<a class="heroBtn ghost" href="#${firstUndone}">Resume — ${LMAP[firstUndone].title} →</a>` : '';
  const cards = MODULES.map((m, mi) => {
    let n = MODULES.slice(0, mi).reduce((a, x) => a + x.lessons.length, 0);
    const items = m.lessons.map(l => {
      n++;
      const d = done.has(l.id) ? ' done' : '';
      return `<a class="wlLesson${d}" href="#${l.id}"><span class="wlNum">${String(n).padStart(2,'0')}</span>${l.title}</a>`;
    }).join('');
    return `<div class="wlCard"><div class="wlCardHead">${m.name}</div>${items}</div>`;
  }).join('');
  $('#lesson').innerHTML = `
    <section class="welcome">
      <div class="wlHero">
        <div class="wlLogo">⚒️</div>
        <h1>Build Your Own World of Warcraft</h1>
        <p class="wlSub">Learn 3.3.5a (WotLK) server modding <strong>by doing it</strong> — every lesson opens with a
          <strong>⚔ Quest</strong> that walks you through the task right inside <strong>AzerothForge</strong>, step by step.
          Textures, items, creatures, spells, quests, world-building, C++, and running a live realm —
          for <strong>AzerothCore</strong> and <strong>TrinityCore</strong>.</p>
        <div class="wlStats">
          <span><b>${ORDER.length}</b> lessons</span>
          <span><b>${MODULES.length}</b> modules</span>
          <span><b>150+</b> downloadable files</span>
          <span><b>${done.size}</b> completed</span>
        </div>
        <div class="wlCtas">
          <a class="heroBtn" href="#${ORDER[0]}">Start from the beginning →</a>
          ${resume}
        </div>
      </div>
      <div class="wlGrid">${cards}</div>
    </section>`;
  window.scrollTo(0, 0);
  updateProgress();
}

function slugify(s) { return String(s).toLowerCase().replace(/[^\w]+/g, '-').replace(/(^-|-$)/g, ''); }

// ---- Quests: "do it in AzerothForge" interactive step-throughs ----
const QKEY = id => 'quest:' + id;
function questDone(id) { try { return new Set(JSON.parse(localStorage.getItem(QKEY(id)) || '[]')); } catch { return new Set(); } }
function saveQuest(id, set) { localStorage.setItem(QKEY(id), JSON.stringify([...set])); }
const PANEL_ICON = { dashboard:'🏠', assets:'📁', textures:'🖼', dbc:'🗃', database:'🛢', scripts:'📜', scaffold:'✨', build:'📦', console:'🖥', viewport:'🧊', tools:'🔧', 'in-game':'🎮' };

async function renderQuest(id, el) {
  let quest;
  try { const r = await fetch('quests/' + id + '.json', { cache: 'no-cache' }); if (!r.ok) return; quest = await r.json(); }
  catch { return; }
  if (!quest || !Array.isArray(quest.steps) || !quest.steps.length) return;

  const inline = (t) => { try { return marked.parseInline(String(t)); } catch { return t; } };
  const doneSet = questDone(id);
  const card = document.createElement('section');
  card.className = 'quest';
  const stepHtml = quest.steps.map((s, i) => {
    const checked = doneSet.has(i) ? 'checked' : '';
    const panel = s.panel ? `<span class="qpanel" title="AzerothForge panel">${PANEL_ICON[s.panel]||'▸'} ${s.panel}</span>` : '';
    const cmd = s.cmd ? `<button class="qcmd" data-cmd="${String(s.cmd).replace(/"/g,'&quot;')}" title="Copy">⧉ <code>${inline(s.cmd)}</code></button>` : '';
    const verify = s.verify ? `<div class="qverify">✓ ${inline(s.verify)}</div>` : '';
    return `<li class="qstep ${checked?'qdone':''}" data-i="${i}">
      <label><input type="checkbox" ${checked}><span class="qnum">${i+1}</span>
      <span class="qtext">${inline(s.text)} ${panel}</span></label>${cmd}${verify}</li>`;
  }).join('');

  card.innerHTML = `
    <div class="questHead">
      <div class="questTitle">⚔ Quest — ${inline(quest.title || 'Do it in AzerothForge')}</div>
      <button class="questReset" title="Reset this quest">↺</button>
    </div>
    ${quest.intro ? `<p class="questIntro">${inline(quest.intro)}</p>` : ''}
    <div class="questBar"><div class="questFill"></div><span class="questCount"></span></div>
    <ol class="qsteps">${stepHtml}</ol>
    <div class="questFoot muted">Follow along in AzerothForge — check off each step as you do it. Progress is saved.</div>`;

  // place it right after the H1 (above the TOC) as the call-to-action
  const h1 = el.querySelector('h1');
  if (h1) h1.insertAdjacentElement('afterend', card); else el.prepend(card);

  const fill = card.querySelector('.questFill'), count = card.querySelector('.questCount');
  const refresh = () => { const set = questDone(id); const pct = Math.round(set.size / quest.steps.length * 100);
    fill.style.width = pct + '%'; count.textContent = `${set.size}/${quest.steps.length}`; };
  refresh();
  card.querySelectorAll('.qstep input').forEach(cb => cb.onchange = () => {
    const li = cb.closest('.qstep'); const i = +li.dataset.i; const set = questDone(id);
    if (cb.checked) set.add(i); else set.delete(i);
    li.classList.toggle('qdone', cb.checked); saveQuest(id, set); refresh();
  });
  card.querySelector('.questReset').onclick = () => { saveQuest(id, new Set());
    card.querySelectorAll('.qstep input').forEach(cb => { cb.checked = false; cb.closest('.qstep').classList.remove('qdone'); }); refresh(); };
  card.querySelectorAll('.qcmd').forEach(b => b.onclick = () => { navigator.clipboard?.writeText(b.dataset.cmd); b.classList.add('copied'); setTimeout(()=>b.classList.remove('copied'), 900); });
}

// empty hash / #welcome -> landing page; a lesson-id hash loads that lesson;
// any other hash is an in-page section anchor (scroll to it)
function route() {
  const hash = decodeURIComponent(location.hash.slice(1));
  if (!hash || hash === 'welcome') return renderWelcome();
  if (LMAP[hash]) return loadLesson(hash);
  const target = document.getElementById(hash);
  if (target) target.scrollIntoView({ behavior: 'smooth', block: 'start' });
  else renderWelcome();
}

function init() {
  buildSidebar();
  updateProgress();
  $('#prevBtn').onclick = () => go(-1);
  $('#nextBtn').onclick = () => go(1);
  $('#completeBtn').onclick = () => { done.add(current); saveProgress(); go(1); };
  $('#resetProgress').onclick = () => { if (confirm('Reset your course progress?')) { done = new Set(); saveProgress(); loadLesson(current); } };
  const brand = document.querySelector('.brand');
  if (brand) { brand.style.cursor = 'pointer'; brand.title = 'Course home'; brand.onclick = () => { location.hash = 'welcome'; }; }
  window.addEventListener('hashchange', route);
  route();
}
init();
