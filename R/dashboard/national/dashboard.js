// Shared national dashboard controls. The renderer appends one route and calls start().
if (!CSS.supports('selector(&)') || !Object.hasOwn || !window.HTMLDialogElement) return;
const byId = id => document.getElementById(id);
const app = byId('national-app');
const payload = JSON.parse(byId('dashboard-data').textContent);
const {metadata:m, sections} = payload;
const {teams, license, semifinal_draw} = JSON.parse(byId('national-catalog').textContent);
const esc = x => String(x ?? '').replace(/[&<>"']/g, c => ({
  '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'
})[c]);
const when = (date, options) => date && Number.isFinite(Date.parse(date)) ?
  new Date(date).toLocaleString('en-GB',{...options,timeZone:'UTC'}) : 'Unavailable';
const day = date => when(date,{day:'numeric',month:'short',year:'numeric'});
const time = date => when(date,{hour:'2-digit',minute:'2-digit'});
const timestamp = date => date ? day(date)+' · '+time(date)+' UTC' : 'Unavailable';
const icons = {
  cup:'M6 3h12v5a6 6 0 0 1-12 0z M6 5H2v2a5 5 0 0 0 5 5m11-7h4v2a5 5 0 0 1-5 5m-5 2v5m-5 2h10m-9 0 1-2h6l1 2',
  grid:'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z',
  list:'M4 5h1m4 0h11M4 12h1m4 0h11M4 19h1m4 0h11',
  calendar:'M5 5h14q2 0 2 2v12q0 2-2 2H5q-2 0-2-2V7q0-2 2-2M3 10h18M8 3v4m8-4v4M8 14h.1m4 0h.1m4 0h.1M8 17h.1m4 0h.1',
  chart:'M4 20v-6m5 6V9m5 11V4m5 16v-9',
  tree:'M3 4h6v7H3 M3 14h6v6H3M9 7.5h5v9.5H9M14 12h7',
  club:'M12 2c2 2 6 3 8 3v7q0 6-8 10-8-4-8-10V5q4 0 8-3z',
  info:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M12 11v5m0-9v.5',
  search:'M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0m-2 5 6 6',
  left:'M15 5l-7 7 7 7', right:'M9 5l7 7-7 7',down:'M5 9l7 7 7-7',
  arrow:'M4 12h16m-6-6 6 6-6 6', close:'M5 5l14 14M5 19 19 5',
  clock:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M12 7v5l3 2',
  layers:'M2 7l10-5 10 5-10 5z M2 12l10 5 10-5 M2 17l10 5 10-5',
  ball:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M12 7l5 4-2 5H9l-2-5z M12 7V2m5 9 4-2m-6 7 3 4m-9-4-3 4m1-9-4-2'
};
const icon = k => '<svg class="ico" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="'+icons[k]+'"/></svg>';
const action = (id,label) => '<a class="action" href="#'+esc(id)+'">'+label+icon('arrow')+'</a>';
const panel = (symbol,title,tools,body,extra='') => '<section class="panel '+extra+'"><header><h2>'+icon(symbol)+title+'</h2>'+tools+'</header>'+body+'</section>';
const oldNav = document.querySelector('.competition-navigation');
const brand = '<a class="brand" href="#overview" aria-label="xGelo home"><svg width="34" height="30" viewBox="0 0 36 30" aria-hidden="true"><path fill="#4188ff" d="M0 26 10 10h7L7 26zm10 0L24 4h8L18 26z"/><path fill="#77cfff" d="m21 26 8-13 5 8-3 5z"/></svg>xGelo</a>';
const teamIDs = Object.keys(teams).sort((a,b)=>teams[a].name.localeCompare(teams[b].name, 'en'));
const nameOf = id => Object.hasOwn(teams,id) ? teams[id].name : 'To be confirmed';
const flag = id => Object.hasOwn(teams,id) ? '<img class="crest" width="28" height="21" alt="" src="'+teams[id].flag+'">' : icon('club');
const teamLink = id => Object.hasOwn(teams,id) ? '<a class="club" href="#teams/'+encodeURIComponent(id)+'">'+flag(id)+'<span>'+esc(nameOf(id))+'</span></a>' : 'To be confirmed';
const normalize = s => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/[^a-z0-9]/g,'');
const matches = (id,q) => [nameOf(id),teams[id]?.euro,teams[id]?.draw,id.slice(5)].some(n=>n && normalize(n).includes(normalize(q)));
const note = message => '<p class="note">'+message+'</p>';
const empty = message => '<p class="empty" role="status">'+esc(message)+'</p>';
const grid = ids => '<div class="club-grid">'+ids.map(teamLink).join('')+'</div>';
const teamsPanel = ids => panel('club','Teams','<button class="action" data-search>'+icon('search')+' Search teams</button>',grid(ids));
const field = (key,label,values,current='',all='All') => '<label>'+esc(label)+'<select data-field="'+key+'" aria-label="'+esc(label)+'">'+
  [...(all==null?[]:[['',all]]),...values].map(([value,label])=>'<option value="'+esc(value)+'" '+(String(value)===current?'selected':'')+'>'+esc(label)+'</option>').join('')+'</select></label>';
const tools = controls => '<div class="controls">'+controls+'<button class="action reset" data-reset>Reset filters</button></div>';
const pager = (label,index,total) => '<div class="line">'+[-1,1].map(n=>'<button class="tool" aria-label="'+
  (n<0?'Previous ':'Next ')+label+'" data-step="'+n+'" '+(index+n<0||index+n>=total?'disabled':'')+'>'+icon(n<0?'left':'right')+'</button>').join('')+'</div>';
const tabSet = entries => '<div class="subnav">'+entries.map(([url,label,selected])=>'<a href="#'+url+'" '+(selected?'aria-current="page"':'')+'>'+label+'</a>').join('')+'</div>';
const details = ['source-lineage','data-credits'].map(id=>byId(id)?.innerHTML)
  .filter(Boolean).map(html=>'<details>'+html+'</details>').join('')+
  '<details><summary>Artwork and flag credits</summary><p>Illustrated trophy banners. National flags from <a href="https://github.com/lipis/flag-icons">flag-icons</a>.</p><p>'+esc(license)+'</p></details>';
let view, selected;
function shell() {
  const {title,season,status,live,facts,updated,alerts,credit,method} = dashboard.header();
  const nav = Object.entries(dashboard.tabs).map(([id,[label,symbol]])=>'<a href="#'+id+'" '+(view===id || (view==='results' && id==='fixtures')?'aria-current="page"':'')+'>'+icon(symbol)+label+'</a>').join('');
  return '<header><div class="top"><div class="wrap line">'+brand+'<details class="switch"><summary>Competitions '+icon('down')+'</summary><div>'+oldNav.innerHTML+'</div></details>'+
    '<button class="find" aria-label="Search teams" data-search>'+icon('search')+'<span>Search teams</span><kbd>/</kbd></button>'+
    '<span class="updated">'+icon('clock')+esc(updated)+'</span></div></div>'+
    '<div class="banner"><div class="wrap"><div class="tagline"><span role="status" class="status '+(live?'live':'')+'">'+esc(status)+'</span><span>UEFA &nbsp; / &nbsp; '+esc(season)+'</span></div>'+
    '<h1>'+esc(title)+'</h1><div class="facts">'+facts.map(([symbol,text])=>'<span>'+icon(symbol)+esc(text)+'</span>').join('')+'</div></div></div>'+
    '</header><div class="tabs"><nav class="wrap" aria-label="'+esc(title)+' sections">'+nav+'</nav></div>'+
    '<div class="wrap">'+(alerts?'<aside aria-label="Forecast notes">'+alerts+'</aside>':'')+'<main id="national-view" tabindex="-1"></main>'+
    '<footer><span class="phone-time">'+esc(updated)+'</span><span>'+esc(credit)+'</span><a href="#methodology">'+method+'</a></footer></div>'+
    '<dialog aria-label="Search teams"><div class="searchline">'+icon('search')+'<input type="search" aria-label="Search teams" placeholder="Search teams">'+
    '<button class="tool" aria-label="Close" data-close>'+icon('close')+'</button></div><div id="matches"></div></dialog>';
}
function scrollHints() {
  for (const box of app.querySelectorAll('.scroll')) {
    if (!box.previousElementSibling?.classList.contains('scroll-hint')) {
      box.insertAdjacentHTML('beforebegin','<div class="scroll-hint" hidden>Scroll for more columns '+icon('arrow')+'</div>');
    }
    box.previousElementSibling.hidden=box.scrollWidth<=box.clientWidth+1;
  }
}
function paint() {
  const main = byId('national-view');
  main.innerHTML = dashboard.page();
  dashboard.mount?.();
  scrollHints();
}
function navigate(initial=false, refresh=false) {
  const [route,slug] = location.hash.slice(1).split('/');
  view = Object.hasOwn(dashboard.tabs,route) ? route :
    Object.hasOwn(dashboard.aliases,route) ? dashboard.aliases[route] : 'overview';
  try { selected = decodeURIComponent(slug||''); } catch { selected = ''; }
  if (!refresh) dashboard.reset(route);
  app.innerHTML = shell();
  paint();
  app.hidden = false;
  document.body.classList.add('national-ready');
  scrollHints();
  const active = app.querySelector('.tabs a[aria-current]');
  active.parentNode.scrollLeft = Math.max(0,active.offsetLeft-(active.parentNode.clientWidth-active.offsetWidth)/2);
  if (!initial && !refresh) {
    byId('national-view').focus({preventScroll:true});
    window.scrollTo({top:0,behavior:'instant'});
  }
}
function search(query='') {
  const ids = teamIDs.filter(id=>matches(id,query));
  byId('matches').innerHTML = ids.map(teamLink).join('') || empty('No matching teams.');
}
function showSearch() {
  search();
  const d=app.querySelector('dialog');
  d.querySelector('input').value='';
  d.showModal();
  d.querySelector('input').focus();
}
function start() {
  // Retain the complete server-rendered page for unsupported browsers or snapshots.
  if (!dashboard.ready || !oldNav) return;
  navigate(true);
  window.addEventListener('hashchange',()=>navigate());
  window.addEventListener('resize',scrollHints);
  document.fonts?.ready.then(scrollHints);
  document.addEventListener('click',event=>{
    const menu=app.querySelector('.switch');
    if (!menu.contains(event.target) || event.target.closest('a')) menu.open=false;
  });
  document.addEventListener('keydown',event=>{
    if (event.key==='Escape') app.querySelector('.switch').open=false;
    if (event.key==='/' && !event.ctrlKey && !event.metaKey && !event.altKey && !event.target.matches('input,select,textarea')) {
      event.preventDefault();
      showSearch();
    }
    if (event.target.matches('dialog input') && event.key==='Enter') {
      event.preventDefault();
      byId('matches').querySelector('a')?.click();
    }
  });
  app.addEventListener('input',event=>{
    if (event.target.matches('dialog input')) search(event.target.value);
    else dashboard.input?.(event.target);
  });
  app.addEventListener('change',event=>{
    const control=event.target;
    if (control.dataset.field) {
      dashboard.change(control.dataset.field,control.value);
      app.querySelector('[data-field="'+control.dataset.field+'"]')?.focus({preventScroll:true});
    }
  });
  app.addEventListener('click',event=>{
    const dialog=app.querySelector('dialog'), link=event.target.closest('a'), button=event.target.closest('button');
    if (event.target===dialog || link || button?.hasAttribute('data-close')) dialog.close();
    if (link && link.hash && link.href===location.href) {
      event.preventDefault();
      navigate();
    }
    if (!button) return;
    if (button.hasAttribute('data-search')) return showSearch();
    dashboard.click(button);
    if (button.hasAttribute('data-reset')) app.querySelector('[data-reset]')?.focus({preventScroll:true});
  });
  dashboard.watch?.();
}
