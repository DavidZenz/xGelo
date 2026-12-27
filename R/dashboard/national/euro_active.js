// The accepted schedule and the static draw preview are mutually exclusive.
if (payload.edition_id!=='uefa_euro_2028_qualifying' || payload.schedule_preview) return;
const rows=key=>sections[key]?.status==='available' ? sections[key].rows : [];
const groups=rows('structure').slice().sort((a,b)=>a.display_name.localeCompare(b.display_name));
const table=rows('standings');
const groupName=k=>groups.find(g=>String(g.group_id)===String(k))?.display_name || 'Group pending';
const letter=k=>groupName(k).split(' ').pop();
const standing=id=>table.find(s=>s.team_id===id);
const groupOf=id=>letter(standing(id)?.group_id);
const gamesOf=(f,id)=>f.home_team_id===id || f.away_team_id===id;
const results=rows('results');
const forecasts=rows('match_forecasts');
const paths=rows('progression_probabilities');
const finishes=rows('projected_outcomes');
const games=rows('fixtures').slice().sort((a,b)=>a.confirmed_kickoff_at_utc.localeCompare(b.confirmed_kickoff_at_utc));
const done=f=>f.source_status==='FINISHED';
const pending=games.filter(f=>!done(f));
const played=games.filter(done).reverse();
const at=f=>f.confirmed_kickoff_at_utc;
const result=f=>results.find(r=>r.fixture_id===f.fixture_id);
const forecast=f=>forecasts.find(r=>r.fixture_id===f.fixture_id);
const elapsed=()=>Date.now()-Date.parse(m.last_refresh_at_utc);
const stale=()=>!Number.isFinite(elapsed()) || elapsed() < -300000 || elapsed() >= 48*3600000;
const started=()=>pending.some(f=>!(Date.parse(at(f))>Date.now()));
const numeric=x=>typeof x==='number'||(typeof x==='string' && x.trim()!=='')?Number(x):NaN;
const valid=p=>Number.isFinite(p) && p>=0 && p<=1;
const pct=(x,digits=1)=>valid(x)?(x>0 && 100*x<10**(-digits)?'&lt;'+10**(-digits)+'%':(x*100).toFixed(digits)+'%'):'—';
const unique=(list,k)=>new Set(list.map(x=>x[k])).size===list.length;
const columns={qualified:'Qualify',direct:'Direct',host_reserved:'Host place',playoff:'Play-offs',via_nl:'Via NL',playoff_winner:'Win play-offs'};
const route=(id,key)=>numeric(paths.find(x=>x.team_id===id && x.path_id===key)?.probability);
const rank=(id,k)=>numeric(finishes.find(r=>r.team_id===id && Number(r.rank)===k)?.probability);
const sumTo=(values,n)=>values.every(valid) && Math.abs(values.reduce((a,b)=>a+b,0)-n)<1e-9;
const proof=x=>x.projection_run_id===m.projection_run_id && Number(x.simulation_count)===m.simulation_count &&
  x.source_bundle_sha256===m.source_bundle_sha256 && valid(numeric(x.probability));
const rosterOK=groups.length===12 && teamIDs.length===54 && table.length===54 && teamIDs.every(standing) &&
  games.length===192 && unique(games,'fixture_id') && results.length===192 && unique(results,'fixture_id') &&
  games.every(f=>f.kickoff_confirmed===true && at(f)===f.scheduled_at_utc && Number.isFinite(Date.parse(at(f))) &&
    groupOf(f.home_team_id)===letter(f.group_id) && groupOf(f.away_team_id)===letter(f.group_id) &&
    result(f)?.home_team_id===f.home_team_id && result(f)?.away_team_id===f.away_team_id);
const verified=rosterOK && m.production_eligible===true && m.forecast_status==='available' &&
  m.source_status==='accepted' && m.freshness_status==='fresh' && !m.showing_last_accepted_snapshot &&
  ['scheduled','in_progress','complete'].includes(m.lifecycle_state) && m.simulation_count===10000 && m.simulation_seed===16017 &&
  [m.forecast_input_state_sha256,m.model_sha256,m.calibrator_sha256,m.outcomes_manifest_sha256].every(x=>/^[a-f0-9]{64}$/.test(x)) &&
  forecasts.length===192 && unique(forecasts,'fixture_id') && games.every(f=>{
    const p=forecast(f),r=result(f);
    if (!p || p.parent_state_manifest_sha256!==m.forecast_input_state_sha256) return false;
    if (done(f)) return r.match_status==='completed' && p.forecast_status==='unavailable' &&
      p.suppression_reason==='status_ineligible' && [r.final_home_goals,r.final_away_goals].every(Number.isInteger);
    return f.source_status==='UPCOMING' && r.match_status==='scheduled' && p.forecast_status==='available' &&
      p.primary_probability_view==='calibrated_1x2' && p.model_release_id===m.model_release_id &&
      p.model_sha256===m.model_sha256 && (!p.suppression_reason || p.suppression_reason==='none') &&
      sumTo([p.p_home,p.p_draw,p.p_away].map(numeric),1);
  }) && paths.length===324 && finishes.length===246 &&
  paths.every(p=>proof(p) && p.state_manifest_sha256===m.forecast_input_state_sha256 && p.status==='available') &&
  finishes.every(proof) && teamIDs.every(id=>{
    const n=teamIDs.filter(t=>groupOf(id)===groupOf(t)).length;
    return Object.keys(columns).every(key=>valid(route(id,key))) &&
      sumTo([route(id,'direct'),route(id,'host_reserved'),route(id,'playoff_winner')],route(id,'qualified')) &&
      sumTo(Array.from({length:n},(_,i)=>rank(id,i+1)),1);
  }) && sumTo(teamIDs.map(id=>route(id,'qualified')),24) && sumTo(teamIDs.map(id=>route(id,'direct')),20);
const live=()=>verified && !stale() && !started();
const notice=()=>stale()?'The last UEFA check has expired. Forecasts are hidden until the schedule is refreshed.':
  started()?'A scheduled match has kicked off. Forecasts are hidden until results are confirmed.':
  'Forecast inputs are incomplete. Only confirmed fixtures and results are shown.';
let filters={},sortKey='qualified',ascending=false,preview=0;
function header() {
  const available=live();
  return {title:'EURO 2028 qualifying',season:'2028',live:available,status:available?'Live forecast':'Forecasts off',
    updated:'Updated '+timestamp(m.last_refresh_at_utc),facts:[['club','54 teams'],['grid','12 groups'],['ball',played.length+' played'],
      ['calendar',pending.length+' scheduled'],...(available?[['layers','10,000 simulations']]:[])],
    alerts:available?'':esc(notice()),method:'Methodology and sources',credit:'UEFA · All times UTC'};
}
function match(f,compact=false) {
  const r=result(f),p=live() && !done(f) && forecast(f);
  const title=done(f)?r.final_home_goals+' – '+r.final_away_goals:time(at(f));
  const odds=p?['home','draw','away'].map((side,i)=>'<span>'+['Home','Draw','Away'][i]+' <b>'+pct(numeric(p['p_'+side]))+'</b></span>').join(''):'';
  const goals=p && [p.expected_home_goals,p.expected_away_goals].map(numeric).every(Number.isFinite)?
    '<div class="xg">Expected goals <b>'+numeric(p.expected_home_goals).toFixed(2)+' – '+numeric(p.expected_away_goals).toFixed(2)+'</b></div>':'';
  return '<article class="match" data-fixture="'+esc(f.fixture_id)+'"><div class="kick"><span>'+
    esc(groupName(f.group_id))+' · MD '+esc(f.matchday)+'</span><span>'+day(at(f))+(done(f)?'':' · UTC')+'</span></div>'+
    '<div class="pair">'+teamLink(f.home_team_id)+'<strong>'+esc(title)+'</strong>'+teamLink(f.away_team_id)+'</div>'+
    (p?'<div class="odds" aria-label="90-minute probabilities">'+odds+'</div>'+(compact?'':goals):
    '<div class="xg">'+(done(f)?'Final score':Date.parse(at(f))<=Date.now()?'Result pending':'Scheduled')+'</div>')+'</article>';
}
const byGroup=()=>field('group','Group',groups.map(g=>[letter(g.group_id),g.display_name]),filters.group,'All groups');
const byTeam=()=>field('team','Team',teamIDs.filter(id=>!filters.group||groupOf(id)===filters.group).map(id=>[id,nameOf(id)]),filters.team,'All teams');
function schedule() {
  const finished=view==='results', source=finished?played:pending;
  const filtered=source.filter(f=>(!filters.group||letter(f.group_id)===filters.group) &&
    (!filters.team||gamesOf(f,filters.team)) && (!filters.md||String(f.matchday)===filters.md));
  const days=Array.from(new Set(source.map(f=>f.matchday))).sort((a,b)=>a-b);
  return panel('calendar',finished?'Results':'Fixtures',tabSet([['fixtures','Fixtures',!finished],['results','Results',finished]]),
    tools(byGroup()+byTeam()+field('md','Matchday',days.map(i=>[i,'Matchday '+i]),filters.md,'All matchdays'))+
    note(filtered.length+' matches · '+(finished?'Confirmed scores':live()?'UTC · Home, draw and away chances over 90 minutes.':'UTC'))+
    (filtered.length?'<div class="games">'+filtered.map(f=>match(f)).join('')+'</div>':empty(finished&&!played.length?'No completed qualifiers yet.':'No matches for these filters.')));
}
function nextGames() {
  const source=pending.length?pending:played,chunk=source.slice(preview*3,preview*3+3);
  return panel('calendar',pending.length?'Upcoming matches':'Latest results',pager('matches',preview,Math.ceil(source.length/3)),
    '<div class="match-date">UEFA · UTC <span>'+(preview*3+1)+'–'+(preview*3+chunk.length)+' of '+source.length+'</span></div>'+
    chunk.map(f=>match(f,true)).join('')+'<div class="all">'+action(pending.length?'fixtures':'results','All matches')+'</div>','next');
}
const heat=p=>'<span class="heat" style="background:rgb(35 110 247 / '+(.08+p*.80)+')">'+pct(p,2)+'</span>';
function outlook(compact=false) {
  if (!live()) return panel('chart','Qualification chances','',empty(notice()));
  const selectedIds=teamIDs.filter(id=>!filters.group||groupOf(id)===filters.group);
  const value=id=>sortKey==='group'?groupOf(id):sortKey==='team'?nameOf(id):sortKey==='first'?rank(id,1):route(id,sortKey);
  const ids=selectedIds.sort((a,b)=>{
    const x=value(a),y=value(b);
    const diff=typeof x==='number'?x-y:x.localeCompare(y,'en');
    return (ascending?diff:-diff) || nameOf(a).localeCompare(nameOf(b),'en');
  }).slice(0,compact?9:54);
  const metrics=compact?{qualified:'Qualify',direct:'Direct'}:{...columns,first:'Win group'};
  const head=Object.entries({team:'Team',group:'Group',...metrics}).map(([key,title])=>
    '<th scope="col" '+(key===sortKey?'aria-sort="'+(ascending?'ascending':'descending')+'"':'')+
    '><button data-sort="'+key+'">'+title+(sortKey===key?(ascending?' ↑':' ↓'):'')+'</button></th>').join('');
  const body=ids.map(id=>'<tr data-team="'+id+'"><th scope="row">'+teamLink(id)+'</th><td>'+esc(groupOf(id))+'</td>'+
    Object.keys(metrics).map(k=>'<td data-route="'+k+'">'+heat(k==='first'?rank(id,1):route(id,k))+'</td>').join('')+'</tr>').join('');
  return panel('chart','Qualification chances',compact?action('predictions','All teams'):'<span class="scale">0% <i></i> 100%</span>',
    (compact?'':tools(byGroup()))+
    note(compact?'Total chance of reaching EURO 2028, including hosts and play-offs.':
      'Qualify combines direct qualification, a reserved host place and a play-off win. Via NL is the part of play-off entry earned through the Nations League.')+
    '<div class="scroll" tabindex="0" role="region" aria-label="Qualification chances"><table class="predictions"><thead><tr>'+
    head+'</tr></thead><tbody>'+body+'</tbody></table></div>'+
    (compact?'':note('Each play-off column shows a share of all simulations. Select a team for its group finishing chances.')),compact?'matrix euro-overview':'matrix');
}
function groupPanel(group) {
  const name=group.display_name,g=letter(group.group_id);
  const ids=teamIDs.filter(id=>groupOf(id)===g).sort((a,b)=>standing(b).points-standing(a).points ||
    standing(b).goal_difference-standing(a).goal_difference || standing(b).goals_for-standing(a).goals_for ||
    nameOf(a).localeCompare(nameOf(b),'en'));
  const quantitative=live();
  const head=['Team','Pts','P','W','D','L','GF','GA','GD',...(quantitative?['Win group','Direct','Qualify']:[])];
  const body=ids.map(id=>{
    const row=standing(id);
    return '<tr data-team="'+id+'"><th scope="row">'+teamLink(id)+'</th>'+
      ['points','played','wins','draws','losses','goals_for','goals_against','goal_difference'].map(k=>'<td>'+esc(row[k])+'</td>').join('')+
      (quantitative?[rank(id,1),route(id,'direct'),route(id,'qualified')].map(p=>'<td>'+heat(p)+'</td>').join(''):'')+'</tr>';
  }).join('');
  return panel('list',esc(name),action('fixtures/'+g,'Fixtures'),'<div class="scroll" tabindex="0" role="region" aria-label="'+
    esc(name)+' standings"><table class="euro-standings"><thead><tr>'+head.map(label=>'<th scope="col">'+label+'</th>').join('')+
    '</tr></thead><tbody>'+body+'</tbody></table></div>');
}
function groupView() {
  const list=groups.filter(g=>!filters.group||letter(g.group_id)===filters.group);
  return panel('grid','Group standings',action('predictions','Predictions'),tools(byGroup())+
    note('Provisional order by points, goal difference, goals scored and team name. The final projections use UEFA head-to-head tie-breaks.'))+
    list.map(groupPanel).join('');
}
function profile(id) {
  const g=groupOf(id), team=standing(id);
  const gamesFor=games.filter(f=>gamesOf(f,id));
  const stats=(key,value)=>'<div class="stat"><span>'+key+'</span><b>'+esc(value)+'</b></div>';
  const data=stats('Played',team.played)+stats('Points',team.points)+stats('Wins',team.wins)+
    stats('Draws',team.draws)+stats('Losses',team.losses)+stats('Goal difference',team.goal_difference);
  const chance=(key,value)=>'<div class="chance"><span>'+esc(key)+'</span><b>'+pct(value,2)+'</b></div>';
  const n=teamIDs.filter(t=>groupOf(t)===g).length;
  return '<section class="panel"><div class="profile">'+flag(id)+'<div><h2>'+esc(nameOf(id))+'</h2><p>Group '+esc(g)+'</p></div>'+
    action('groups/'+g,'Group standings')+'</div><div class="stats">'+data+'</div></section>'+
    (live()?'<div class="split">'+panel('chart','Qualification routes',action('predictions','Compare teams'),
      Object.entries(columns).map(([k,label])=>chance(label,route(id,k))).join('')+
      note('Via NL counts towards the chance of entering the play-offs.'))+
      panel('list','Group finish',action('groups/'+g,'Group '+g),Array.from({length:n},(_,i)=>chance('Position '+(i+1),rank(id,i+1))).join('')+
      note('Group winners and the eight best runners-up qualify directly.'))+'</div>':'')+
    panel('calendar','Qualifying matches',action('fixtures','All fixtures'),'<div class="games">'+gamesFor.map(f=>match(f)).join('')+'</div>')+action('teams','All teams');
}
function methods() {
  const info=[
    ['Match probabilities','The approved national-team Elo and negative binomial model estimates goals. Its calibrated home, draw and away chances cover 90 minutes. Unless UEFA confirms a different venue, the listed home team receives home advantage. Each simulation samples that outcome first, then a score compatible with it.'],
    ['Qualification','The 12 group winners and eight best runners-up qualify directly. Results against fifth-placed teams are excluded when comparing the top four finishers across groups. Up to two of the remaining places go to the best-ranked hosts who missed direct qualification.'],
    ['Play-offs','Remaining runners-up and eligible teams from the interim Nations League ranking enter the play-offs. The draw respects UEFA seeding and host separation. Depending on the reserved places used, there are two or three single-leg paths or four two-legged ties.'],
    ['Assumptions','Projections use discipline from completed matches and add no future cards. Possible play-off opponents use current team strength. Ties remaining after regulation or the two-leg aggregate are resolved by an equal-chance draw.'],
    ['Uncertainty','10,000 simulated tournaments give a worst-case approximate 95% sampling margin of one percentage point per probability. This excludes uncertainty in team strength, future line-ups and the model itself.']
  ];
  return panel('info','How to read the forecasts','',info.map(([k,v])=>'<p class="note"><b>'+k+'</b><br>'+v+'</p>').join('')+
    '<div class="all"><a class="action" href="https://www.uefa.com/european-qualifiers/fixtures-results/">Official UEFA schedule '+icon('arrow')+'</a></div>')+
    panel('layers','Sources and checks','',details);
}
function reset(route) {
  filters={group:'',team:'',md:''};
  preview=0;sortKey='qualified';ascending=false;
  if (route==='groups'||route==='fixtures'||route==='results'||route==='predictions') {
    if (groups.some(g=>letter(g.group_id)===selected)) filters.group=selected;
    else if (Object.hasOwn(teams,selected)) {filters.team=selected;filters.group=groupOf(selected);}
    else if (/^MD([1-9]|10)$/.test(selected)) filters.md=selected.slice(2);
  }
}
function page() {
  if (view==='groups') return groupView();
  if (view==='fixtures'||view==='results') return schedule();
  if (view==='teams') return Object.hasOwn(teams,selected)?profile(selected):teamsPanel(teamIDs);
  if (view==='predictions') return outlook();
  if (view==='methodology') return methods();
  return '<div class="split">'+outlook(true)+nextGames()+'</div>'+panel('grid','Qualifying groups',action('groups','Standings'),
    '<div class="picker">'+groups.map(g=>'<a href="#groups/'+esc(letter(g.group_id))+'">'+esc(letter(g.group_id))+
      '<small>'+teamIDs.filter(id=>groupOf(id)===letter(g.group_id)).length+' teams</small></a>').join('')+'</div>')+teamsPanel(teamIDs);
}
function change(key,value) {
  filters[key]=value;
  if (key==='group') filters.team='';
  paint();
}
function click(button) {
  const {step,sort,reset:clear}=button.dataset;
  if (step) preview+=Number(step);
  else if (sort) {
    ascending=sort===sortKey?!ascending:['team','group'].includes(sort);
    sortKey=sort;
  } else if (clear!=null) reset('');
  else return;
  paint();
  if (sort) app.querySelector('[data-sort="'+sort+'"]')?.focus({preventScroll:true});
  if (step) app.querySelector('[data-step="'+step+'"]:enabled')?.focus({preventScroll:true});
}
function watch() {
  let timer,showing=live();
  function update() {
    clearTimeout(timer);
    if (showing!==live()) {showing=live(); navigate(false,true);}
    if (showing) {
      const ms=Math.min(Date.parse(m.last_refresh_at_utc)+48*3600000,...pending.map(f=>Date.parse(at(f))))-Date.now();
      timer=setTimeout(update,Math.max(1,ms+5));
    }
  }
  window.addEventListener('pageshow',update);
  document.addEventListener('visibilitychange',update);
  update();
}
const dashboard={
  ready:rosterOK,
  tabs:{overview:['Overview','grid'],groups:['Groups','list'],fixtures:['Fixtures','calendar'],
    predictions:['Predictions','chart'],teams:['Teams','club'],methodology:['Methodology','info']},
  aliases:{standings:'groups',structure:'groups',results:'results',match_forecasts:'fixtures',projected_outcomes:'predictions',
    paths:'predictions',matchdays:'fixtures','source-lineage':'methodology','data-credits':'methodology'},
  header,page,reset,change,click,watch
};
