// The qualifying draw is a display schedule only. Never convert its printed clocks.
const schedule=payload.schedule_preview;
if (payload.edition_id!=='uefa_euro_2028_qualifying' || schedule?.forecasts_enabled!==false ||
    m.simulation_count!==0 || m.forecast_status!=='pre_draw') return;
const {groups,fixtures}=schedule;
const letters=Object.keys(groups);
const groupFor=t=>letters.find(k=>groups[k].includes(t));
const inGame=(f,t)=>f.home===t || f.away===t;
const idOf=t=>teamIDs.find(id=>(teams[id].euro||teams[id].name)===t);
const places=Object.values(groups).flat().filter(t=>t.startsWith('QF'));
const quarter=t=>t.split('-')[0];
const candidates=t=>t.split(' ')[1].split('/').map(code=>teamIDs.find(id=>teams[id].draw===code));
const ties=[...new Set(places.map(quarter))].sort().map(key=>{
  const win=places.find(t=>t.startsWith(key+'-WIN'));
  const loss=places.find(t=>t.startsWith(key+'-DFT'));
  return {key,win,loss,ids:candidates(win)};
});
const placeLabel=t=>quarter(t)+' '+(t.includes('-WIN')?'winner':'loser');
const matchdays=[...new Set(fixtures.map(f=>f.matchday))].sort((a,b)=>a-b);
const root=byId('fixtures'), group=byId('group'), team=byId('team');
const rows=[...byId('games').children];
const sources=document.querySelector('main footer').innerHTML;
const shortDate=d=>when(d,{day:'numeric',month:'short'});
const matchSelector=document.createElement('select');
matchSelector.id='matchday';
matchSelector.setAttribute('aria-label','Matchday');
const groupGames=k=>fixtures.filter(f=>!k || f.group===k);
let preview=0, prepared=false;
function entrant(t,literal=false) {
  const id=idOf(t);
  if (id) return '<a class="club" href="#teams/'+id+'">'+flag(id)+'<span>'+esc(t)+'</span></a>';
  if (!places.includes(t)) return esc(t);
  const title=placeLabel(t)+' · '+candidates(t).map(nameOf).join(' or ');
  return '<a class="club slot" href="#paths/'+quarter(t)+'" title="'+esc(title)+'" aria-label="'+esc(title)+'">'+
    '<span class="duo">'+candidates(t).map(flag).join('')+'</span><span>'+esc(literal?t:placeLabel(t))+'</span></a>';
}
function members(k,compact=false) {
  const games=groupGames(k);
  return '<div class="members">'+groups[k].map((t,i)=>{
    const dates=games.filter(f=>inGame(f,t));
    return '<div class="member"><span class="pos">'+(i+1)+'</span>'+entrant(t)+
      (compact?'':'<span class="debut">'+shortDate(dates[0].date)+'</span>')+
      '<a class="when" href="#fixtures/'+encodeURIComponent(t)+'" aria-label="'+esc(t)+' fixtures">'+dates.length+'<span> games</span>'+icon('right')+'</a></div>';
  }).join('')+'</div>';
}
function groupPanel(k,compact=false) {
  return panel('club','Group '+k,compact?action('fixtures/'+k,'Fixtures'):pager('group',letters.indexOf(k),letters.length),
    (compact?'':'<div class="member labels"><span></span><span>Team · draw order</span><span>First match</span><span>Fixtures</span></div>')+members(k,compact)+
    (compact?'':'<div class="all">'+action('groups','All groups')+'</div>'),'group-card');
}
function card(f) {
  return '<article class="match"><div class="kick">'+day(f.date)+' · Group '+esc(f.group)+' · MD '+f.matchday+'</div>'+
    '<div class="pair">'+entrant(f.home)+'<strong>'+esc(f.display_kickoff)+'</strong>'+entrant(f.away)+'</div>'+
    (f.note?'<p class="exception">'+esc(f.note)+'</p>':'')+'</article>';
}
function spotlight() {
  const target=byId('spotlight');
  if (!target) return;
  const k=group.value;
  const games=groupGames(k);
  const chunk=games.slice(preview*3,preview*3+3);
  const left=k?groupPanel(k):panel('grid','Qualifying groups',action('groups','All groups'),
    '<div class="picker">'+letters.map(letter=>'<a href="#overview/'+letter+'">'+letter+'<small>'+groups[letter].length+' teams</small></a>').join('')+'</div>');
  target.innerHTML=left+panel('calendar',(preview===0?'Opening':'Group')+' fixtures',pager('matches',preview,Math.ceil(games.length/3)),
    '<div class="match-date">UEFA clock · CET <span>'+(preview*3+1)+'–'+(preview*3+chunk.length)+' of '+games.length+'</span></div>'+
    chunk.map(card).join('')+'<div class="all">'+action('fixtures'+(k?'/'+k:''),'Full schedule')+'</div>','next');
}
function groupIndex() {
  return '<div class="groups-grid">'+letters.map(k=>groupPanel(k,true)).join('')+'</div>'+paths();
}
function paths() {
  const cards=ties.map(({key,win,loss,ids})=>'<article class="path '+(selected===key?'highlight':'')+'">'+
    '<div class="path-label">Quarter-final '+key.slice(2)+'</div><div class="pair">'+teamLink(ids[0])+'<strong>vs</strong>'+teamLink(ids[1])+'</div>'+
    '<div class="routes">'+[[win,'Winner'],[loss,'Loser']].map(([t,label])=>'<a href="#fixtures/'+encodeURIComponent(t)+'">'+label+icon('arrow')+'<b>Group '+groupFor(t)+'</b></a>').join('')+'</div></article>').join('');
  return panel('tree','Nations League paths','<a class="action" href="../nations-league/#knockout">View ties '+icon('arrow')+'</a>',
    note('Four quarter-finals decide eight group places. WIN marks the winner and DFT the defeated team. Choose a possible group to see its schedule.')+
    '<div class="paths">'+cards+'</div>');
}
function calendar() {
  return panel('calendar','Matchdays',action('fixtures','All fixtures'),
    '<div class="calendar">'+matchdays.map(md=>{
      const games=fixtures.filter(f=>f.matchday===md);
      const dates=[...new Set(games.map(f=>f.date))].sort();
      return '<a href="#fixtures/MD'+md+'"><b>MD '+md+'</b><span>'+shortDate(dates[0])+' – '+shortDate(dates.at(-1))+'</span><small>'+games.length+' matches '+icon('right')+'</small></a>';
    }).join('')+'</div>');
}
function profile(id) {
  const t=teams[id].euro||nameOf(id);
  const tie=ties.find(x=>x.ids.includes(id));
  const k=groupFor(t);
  const choices=tie?[tie.win,tie.loss]:[t];
  const heading='<section class="panel profile">'+flag(id)+'<div><h2>'+esc(t)+'</h2><p>'+
    (tie?'Group '+groupFor(tie.win)+' with a win · Group '+groupFor(tie.loss)+' with a loss':'Group '+k+' · '+fixtures.filter(f=>inGame(f,t)).length+' fixtures')+
    '</p></div><a class="action" href="../nations-league/#teams/'+id+'">Nations League profile '+icon('arrow')+'</a></section>';
  return heading+(tie?note('The quarter-final against '+esc(nameOf(tie.ids.find(x=>x!==id)))+' will decide which schedule applies.'):'')+
    choices.map(slot=>panel('calendar','Group '+groupFor(slot)+(tie?' · '+placeLabel(slot):' fixtures'),
      action('fixtures/'+groupFor(slot),'Full group'),note('Times follow the printed UEFA clock (CET).')+
      '<div class="games">'+fixtures.filter(f=>inGame(f,slot)).map(card).join('')+'</div>')).join('')+action('teams','All teams');
}
function methods() {
  return panel('info','Schedule and sources','','<div class="prose"><h3>Forecasts off</h3><p>'+esc(m.forecast_readiness)+'</p>'+
    '<h3>Reading the schedule</h3><p>UEFA lists times under KO (CET). The dashboard keeps that printed clock in every time zone. Conditional times depend on the Nations League quarter-finals. An asterisk marks a schedule note.</p>'+
    '<p>The Austrian federation reported a revised 18:00 kickoff for Austria vs Moldova on 29 March in Vienna. The fixture carries the update alongside the original time.</p>'+
    '<h3>Qualifying draw</h3><p>Groups A–F contain four teams and start on matchday 5. Groups G–L contain five teams and start in March. Each team plays its group opponents at home and away.</p>'+
    '<p>'+sources+'</p>'+details+'</div>');
}
// Move the existing filters and rows intact. Their original group and team
// handlers run first. Matchday only narrows those results.
function filterSchedule() {
  let count=0;
  rows.forEach((row,i)=>{
    const f=fixtures[i];
    row.hidden=!!((group.value && group.value!==f.group) || (team.value && !inGame(f,team.value)) ||
      (matchSelector.value && matchSelector.value!==String(f.matchday)));
    if (!row.hidden) count++;
  });
  byId('count').textContent=count+' fixtures'+(team.value?' · '+team.value:'')+(count?'':' · Clear a filter to see more matches.');
}
function updateDays(day='') {
  const games=groupGames(group.value).filter(f=>!team.value || inGame(f,team.value));
  const options=matchdays.filter(md=>games.some(f=>f.matchday===md));
  matchSelector.replaceChildren(new Option('All matchdays',''),...options.map(md=>new Option('Matchday '+md,String(md))));
  if (options.includes(Number(day))) matchSelector.value=day;
  filterSchedule();
}
function selectGroup(k,t='',md='') {
  group.value=k;
  group.dispatchEvent(new Event('change'));
  team.value=t;
  updateDays(md);
}
function prepare() {
  root.id='qualifying-schedule';
  const controls=root.querySelector('.controls');
  const label=document.createElement('label');
  label.textContent='Matchday';
  label.append(matchSelector);
  controls.append(label);
  controls.insertAdjacentHTML('beforeend','<button class="action reset" data-reset>Reset filters</button>');
  root.querySelector('#members').hidden=true;
  root.querySelector('.guide').textContent='UEFA clock (CET) · Times are shown as published. WIN and DFT mark the winner and loser of a Nations League quarter-final.';
  root.insertAdjacentHTML('afterbegin','<header><h2>'+icon('calendar')+'Fixtures</h2>'+action('matchdays','Matchdays')+'</header>');
  rows.forEach((row,i)=>{
    const f=fixtures[i];
    row.querySelector('strong').innerHTML=entrant(f.home,true)+' <span>vs</span> '+entrant(f.away,true);
  });
  group.addEventListener('change',()=>{preview=0;updateDays();spotlight();});
  team.addEventListener('change',()=>updateDays());
  matchSelector.addEventListener('change',filterSchedule);
  prepared=true;
}
const dashboard={
  ready: rows.length===fixtures.length && rows.every((r,i)=>r.dataset.home===fixtures[i].home && r.dataset.away===fixtures[i].away) &&
    ties.every(x=>x.ids.every(Boolean)) && teamIDs.every(id=>teams[id].draw||groupFor(teams[id].euro||nameOf(id))),
  tabs:{overview:['Overview','grid'],groups:['Groups','list'],fixtures:['Fixtures','calendar'],matchdays:['Matchdays','layers'],
    paths:['Draw paths','tree'],teams:['Teams','club'],methodology:['Sources','info']},
  aliases:{structure:'groups','source-lineage':'methodology','data-credits':'methodology'},
  header:()=>({title:'EURO 2028 qualifying',season:'2028',status:'Forecasts off',live:false,updated:'UEFA schedule · 17 Dec 2026',
    facts:[['club',teamIDs.length+' teams'],['grid',letters.length+' groups'],['ball',fixtures.length+' fixtures'],['calendar','Mar – Nov 2027']],
    alerts:'',credit:'UEFA · ÖFB update checked 21 Dec 2026 · Generated '+timestamp(m.generated_at_utc),method:'Schedule and sources'}),
  reset(){preview=0;},
  page() {
    if (view==='groups') return groupIndex();
    if (view==='matchdays') return calendar();
    if (view==='paths') return paths();
    if (view==='teams') return Object.hasOwn(teams,selected)?profile(selected):teamsPanel(teamIDs);
    if (view==='methodology') return methods();
    return (view==='overview'?'<div id="spotlight" class="split"></div>':'')+'<div id="schedule"></div>'+(view==='overview'?paths():'');
  },
  mount() {
    if (!byId('schedule')) return;
    byId('schedule').append(root);
    if (!prepared) prepare();
    const t=groupFor(selected)?selected:'';
    const k=letters.includes(selected)?selected:groupFor(t)||(view==='overview'?'L':'');
    selectGroup(k,t,/^MD\d+$/.test(selected)?selected.slice(2):'');
  },
  click(button) {
    const d=button.dataset;
    if ('reset' in d) selectGroup('');
    if ('step' in d) {
      if (button.closest('.group-card')) selectGroup(letters[letters.indexOf(group.value)+Number(d.step)]);
      else { preview+=Number(d.step);spotlight(); }
      app.querySelector('[aria-label="'+button.getAttribute('aria-label')+'"]:enabled')?.focus({preventScroll:true});
    }
  }
};
