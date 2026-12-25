// Nations League presentation. All probabilities, interval endpoints, outcomes
// and kickoffs come from the public snapshot. Never predict a missing match.
if (payload.edition_id!=='uefa_nations_league_2026_27') return;
const facts = key => ['available','partial','stale'].includes(sections[key]?.status) ? sections[key].rows : [];
const standings=payload.current_standings||[];
const groups=facts('structure').slice().sort((a,b)=>a.display_name.localeCompare(b.display_name));
const groupName=g=>groups.find(x=>String(x.source_group_id)===String(g))?.display_name || 'Group pending';
const groupOf=id=>groupName(standing(id)?.group_id);
const standing=id=>standings.find(s=>s.team_id===id);
const gamesOf=(f,id)=>[f.home_team_id,f.away_team_id].includes(id);
const clean=x=>!x || x==='none';
const pct=(p,digits=2)=>Number.isFinite(p) && p>=0 && p<=1 ? (100*p).toFixed(digits)+'%' : '—';
const number=x=>Number.isFinite(x)?Number(x.toFixed(2)).toString():'—';
const letters=['A','B','C','D'];
const stages={league_a_quarter_final:'Quarter-finals',a_b_playoff:'A/B play-offs',b_c_playoff:'B/C play-offs',
  league_a_semi_final:'Semi-finals',league_a_final:'Final',league_a_third_place:'Third-place match'};
const stage=f=>Object.hasOwn(stages,f.stage_id)?stages[f.stage_id]:groupName(f.group_id);
const label=f=>stage(f)+(f.stage_type==='play_off'||f.stage_id==='league_a_quarter_final'?' · Leg '+f.leg_number:f.matchday?' · MD '+f.matchday:'');
const tree=payload.tournament_tree||[];
const confirmed=tree.filter(f=>['official','completed'].includes(f.stage_status) && f.source_fixture_id && f.source_artifact_id);
const scoreOK=f=>Number.isInteger(f.final_home_goals) && Number.isInteger(f.final_away_goals);
const resultOK=f=>['completed','finished'].includes(f.match_status) && scoreOK(f);
const clock=f=>f.confirmed_kickoff_at_utc||f.scheduled_at_utc;
const byDate=(a,b)=>String(clock(a)||'Z').localeCompare(String(clock(b)||'Z')) ||
  String(a.source_fixture_id||a.fixture_id).localeCompare(String(b.source_fixture_id||b.fixture_id));
const completed=facts('results').filter(resultOK);
const groupFixtures=facts('fixtures').filter(f=>!completed.some(r=>r.fixture_id===f.fixture_id));
const results=[...completed,...confirmed.filter(f=>f.stage_status==='completed' && scoreOK(f))].sort((a,b)=>byDate(b,a));
const fixtures=[...groupFixtures,...confirmed.filter(f=>!results.includes(f))].sort(byDate);
const future=f=>Number.isFinite(Date.parse(clock(f))) && Date.parse(clock(f))>Date.now() &&
  (f.stage_status==='official' || (!f.stage_id && ['scheduled','timed','upcoming','not_started'].includes(f.source_status?.toLowerCase())));
const upcoming=()=>fixtures.filter(future);
const fixtureState=f=>results.includes(f)?'Final':future(f)?'Scheduled':
  ['postponed','cancelled','abandoned','awarded','suspended'].includes(f.source_status?.toLowerCase())?f.source_status:
  !Number.isFinite(Date.parse(clock(f)))?'Kickoff unconfirmed':Date.parse(clock(f))<=Date.now()?'Result awaiting confirmation':'Fixture status unconfirmed';
const mc=m.monte_carlo_precision;
const N=m.simulation_count;
const authorized=m.source_status==='accepted' && m.forecast_input_status==='validated' &&
  ['active','scheduled','in_progress'].includes(m.lifecycle_state) && ['active','scheduled','in_progress','available'].includes(m.forecast_status);
const projectionOK=authorized && mc?.sufficient===true && mc.simulation_count===N && N>0;
const stale=()=>{
  const elapsed=Date.now()-Date.parse(m.last_refresh_at_utc);
  return m.freshness_status==='stale' || !Number.isFinite(elapsed) || elapsed< -3600000 || elapsed>1000*m.freshness_threshold_seconds;
};
const projection=id=>projectionOK && (payload.progression_probabilities||[]).find(p=>p.team_id===id &&
  p.status==='projected' && p.simulation_count===N && clean(p.suppression_reason));
const priority=id=>projectionOK && payload.euro_safety_net?.status==='projected' && payload.euro_safety_net.rows.find(p=>
  p.team_id===id && p.status==='projected' && p.simulation_count===N && clean(p.suppression_reason));
const interval=(id,key)=> (payload.monte_carlo_intervals||[]).find(r=>r.team_id===id && r.metric===key &&
  r.simulation_count===N && Math.abs(r.estimate-projection(id)?.[key])<1e-10);
const leaders=teamIDs.filter(id=>projection(id)?.p_champion>0).sort((a,b)=>projection(b).p_champion-projection(a).p_champion);
function forecast(f) {
  if (!authorized || stale() || !future(f)) return;
  const keys=['source_fixture_id','stage_id','leg_number','scheduled_at_utc','home_team_id','away_team_id'];
  const candidates=f.stage_status==='official' ? (payload.nl_stage_forecasts||[]).filter(p=>
    p.forecast_scope==='regulation_time_1x2' && keys.every(k=>f[k]!=null && f[k]!=='' && String(f[k])===String(p[k]))) :
    (sections.match_forecasts?.status==='available' ? sections.match_forecasts.rows.filter(p=>p.fixture_id===f.fixture_id):[]);
  const valid=candidates.filter(p=>p.forecast_status==='available' && clean(p.suppression_reason));
  if (valid.length===1 && [valid[0].p_home,valid[0].p_draw,valid[0].p_away].every(p=>Number.isFinite(p)&&p>=0&&p<=1)) return valid[0];
}
function header() {
  const games=upcoming(), available=games.filter(forecast).length;
  const live=!!(available || leaders.length);
  const state=stale()?'Stale snapshot':m.freshness_status==='delayed'?'Delayed snapshot':
    m.showing_last_accepted_snapshot?'Last accepted snapshot':m.lifecycle_state==='complete'?'Complete':
    !live?'Results only':!available?'Tournament only':!leaders.length?'Match forecasts only':'Live forecast';
  const warning=[m.warnings].flat().filter(w=>!clean(w));
  if (stale()) warning.push('The source check has expired. Match forecasts are hidden. Tournament figures describe the last published snapshot.');
  if (m.showing_last_accepted_snapshot) warning.push('Showing the last accepted snapshot.');
  if (!authorized && m.lifecycle_state!=='complete') warning.push('Forecasts are on hold for this snapshot.');
  if (fixtures.some(f=>fixtureState(f)==='Result awaiting confirmation')) warning.push('Kickoff has passed for a scheduled match. Its result is awaiting confirmation.');
  if (available<games.length && authorized && !stale()) warning.push(available+' of '+games.length+' upcoming matches have a published forecast.');
  const precision=projectionOK?'95% pointwise Monte Carlo intervals · Up to ±'+(100*mc.worst_case_half_width).toFixed(2)+' pp of sampling error. They exclude model uncertainty and do not provide simultaneous coverage.':
    mc && !mc.sufficient?'Low simulation precision. Tournament projections are unavailable.':'Tournament projections unavailable.';
  const facts=[['club',standings.length+' teams'],['ball',results.length+' played'],['calendar',games.length+' upcoming']];
  if (projectionOK) facts.push(['layers',N.toLocaleString('en-US')+' simulations']);
  return {title:'Nations League',season:'2026/27',status:state,live:live && !stale() && !m.showing_last_accepted_snapshot && m.freshness_status==='fresh',
    updated:'Updated '+timestamp(m.last_refresh_at_utc),facts,
    alerts:warning.map(w=>'<p class="warn" role="status">'+esc(w)+'</p>').join('')+
      '<div class="precision">'+icon('info')+'<span>'+precision+' <a href="#methodology">How to read this</a></span></div>',
    credit:'UEFA · Sources checked '+timestamp(m.source_as_of_utc)+' · Generated '+timestamp(m.generated_at_utc),method:'Data and methodology'};
}
function titleRace() {
  if (!leaders.length) return panel('cup','Title favourites',action('standings','Standings'),empty('Title forecasts are unavailable for this snapshot.'));
  const rows=leaders.slice(0,8).map((id,i)=>{
    const p=projection(id).p_champion;
    return '<div class="runner" data-team="'+id+'"><span class="pos">'+(i+1)+'</span>'+teamLink(id)+
      '<span class="track"><i style="width:'+100*p/projection(leaders[0]).p_champion+'%"></i></span><strong>'+pct(p)+'</strong></div>';
  });
  return panel('cup','Title favourites',action('predictions','All predictions'),'<div class="race">'+rows.join('')+'</div>','title-race');
}
function modelNote(p,f) {
  const venue={listed_home_advantage:'Home advantage assumed for '+nameOf(f.home_team_id),
    listed_home_confirmed:'Home advantage confirmed for '+nameOf(f.home_team_id),away_ground_confirmed:'Home advantage confirmed for '+nameOf(f.away_team_id),
    neutral_ground_confirmed:'Neutral venue'}[p.venue_assumption];
  return '<details><summary>Forecast inputs</summary>Data through '+timestamp(p.information_cutoff_utc)+
    (venue?'. '+esc(venue)+'.':'')+(p.return_leg_assumption==='first_leg_aggregate_excluded'?' This forecast excludes the first-leg score.':'')+'</details>';
}
function match(f,compact=false) {
  const p=forecast(f), final=results.includes(f);
  const middle=final?f.final_home_goals+' – '+f.final_away_goals:future(f)?time(clock(f)):'—';
  const odds=p?['home','draw','away'].map((side,i)=>'<span>'+['Home','Draw','Away'][i]+' <b>'+pct(p['p_'+side],1)+'</b></span>').join(''):'';
  const goals=p && [p.expected_home_goals,p.expected_away_goals].every(Number.isFinite)?
    '<div class="xg">Expected goals <b>'+p.expected_home_goals.toFixed(2)+' – '+p.expected_away_goals.toFixed(2)+'</b></div>':'';
  const shootout=final && Number.isInteger(f.penalty_shootout_home_goals) && Number.isInteger(f.penalty_shootout_away_goals)?
    ' · Penalties '+f.penalty_shootout_home_goals+'–'+f.penalty_shootout_away_goals:'';
  return '<article class="match" data-fixture="'+esc(f.source_fixture_id||f.fixture_id)+'">'+
    '<div class="kick"><span>'+esc(label(f))+'</span><span>'+day(clock(f))+(final||compact?'':' · UTC')+'</span></div>'+
    '<div class="pair">'+teamLink(f.home_team_id)+'<strong>'+middle+'</strong>'+teamLink(f.away_team_id)+'</div>'+
    (p?'<div class="odds" aria-label="90-minute probabilities">'+odds+'</div>'+(compact?'':goals+modelNote(p,f)):
      '<div class="xg">'+esc(fixtureState(f))+shootout+(future(f)?' · Forecast unavailable':'')+'</div>')+'</article>';
}
let fixturePage=0,filters={},sort={};
function nextGames() {
  const games=upcoming(),pages=Math.ceil(games.length/3);
  if (!pages) return panel('calendar','Upcoming matches',action('fixtures','All fixtures'),empty('No upcoming confirmed matches.'));
  fixturePage=Math.min(fixturePage,pages-1);
  const chunk=games.slice(fixturePage*3,fixturePage*3+3);
  return panel('calendar','Upcoming matches',pager('matches',fixturePage,pages),
    '<div class="match-date">90 minutes · UTC <span>'+(fixturePage*3+1)+'–'+(fixturePage*3+chunk.length)+' of '+games.length+'</span></div>'+
    chunk.map(f=>match(f,true)).join('')+'<div class="all">'+action('fixtures','All fixtures')+'</div>','next');
}
const titleColumns={p_champion:'Champion',p_final:'Final',p_semi_final:'Semi-final',p_third_place:'Third-place match',p_quarter_final:'Quarter-final'};
const movementColumns={p_promotion:'Promoted',p_relegation:'Relegated',p_playoff_eligibility:'Play-off',
  p_playoff_win:'Win play-off',p_playoff_loss:'Lose play-off',p_direct_promotion:'Direct up',p_direct_relegation:'Direct down'};
const safetyColumns={expected_queue_position:'Mean position',expected_interim_rank:'Mean rank',p_group_winner:'Group winner',
  p_winner_priority:'Winner priority',queue_position_p10:'10th pct.',queue_position_p90:'90th pct.'};
const matrixInfo={
  title:['cup','Title race',titleColumns,'p_champion','The four quarter-final winners reach the semi-finals. The losing semi-finalists play for third place.'],
  movement:['layers','Promotion and relegation',movementColumns,'p_promotion','Direct moves and play-off outcomes contribute to the total promotion and relegation chances. A play-off win can also secure a team’s place in its current league.'],
  priority:['list','EURO 2028 priority',safetyColumns,'expected_queue_position','Queue positions show priority before teams qualify elsewhere. A lower number means earlier consideration. These figures do not give the probability of entering a EURO play-off.']
};
const byLeague=()=>field('league','League',letters.map(x=>[x,'League '+x]),filters.league,'All leagues');
const byTeam=(ids=teamIDs)=>field('team','Team',ids.map(id=>[id,nameOf(id)]),filters.team,'All teams');
const keep=id=>(!filters.league || standing(id)?.league===filters.league) && (!filters.team || id===filters.team) &&
  (!filters.query || matches(id,filters.query));
const queryField=()=>'<label>Team search<input type="search" data-query placeholder="Search teams" value="'+esc(filters.query)+'"></label>';
const sortState=(key,defaultKey)=>sort.key===key || (!sort.key && key===defaultKey);
const sortable=(key,title,current,asc)=>'<th scope="col" '+(current?'aria-sort="'+(asc?'ascending':'descending')+'"':'')+
  '><button data-sort="'+key+'">'+esc(title)+(current?(asc?' ↑':' ↓'):'')+'</button></th>';
function heat(id,key,p,label) {
  if (pct(p)==='—') return '—';
  const ci=interval(id,key);
  const title=nameOf(id)+' · '+label+' '+pct(p)+(ci?' · 95% sampling interval '+pct(ci.mc_lower_95)+' to '+pct(ci.mc_upper_95):'');
  const tag=ci?'button':'span';
  return '<'+tag+' class="heat" data-metric="'+key+'" style="background:rgb(35 110 247 / '+(.08+p*.80)+')" '+
    (ci?'data-ci="'+esc(title)+'" aria-label="'+esc(title)+'"':'')+'>'+pct(p)+'</'+tag+'>';
}
function matrix(key,compact=false) {
  const [symbol,title,metrics,primary,description]=matrixInfo[key];
  const columns={team:'Team',group:'Group',...metrics};
  if (key==='title') delete columns.group;
  const getter=key==='priority'?priority:projection;
  const ids=(compact?leaders:teamIDs.filter(id=>key!=='title'||standing(id).league==='A')).filter(keep);
  const asc=sort.key?sort.asc:key==='priority';
  const field=sort.key||primary;
  const value=id=>field==='team'?nameOf(id):field==='group'?groupOf(id):getter(id)?.[field];
  ids.sort((a,b)=>{
    const x=value(a),y=value(b);
    if (x==null||y==null) return (x==null)-(y==null);
    return (asc?1:-1)*(typeof x==='string'?x.localeCompare(y):x-y) || nameOf(a).localeCompare(nameOf(b));
  });
  const head=Object.entries(columns).map(([k,label])=>sortable(k,label,sortState(k,primary),asc)).join('');
  const body=ids.map(id=>{
    const row=getter(id);
    return '<tr data-team="'+id+'"><th scope="row">'+teamLink(id)+'</th>'+
      (key==='title'?'':'<td>'+esc(groupOf(id).replace('Group ',''))+'</td>')+Object.entries(metrics).map(([k,label])=>{
        const v=row?.[k];
        return '<td>'+(!clean(row?.[k+'_reason'])?'<span title="'+esc(row[k+'_reason'])+'">—</span>':
          k.startsWith('p_')?heat(id,k,v,label):number(v))+'</td>';
      }).join('')+'</tr>';
  }).join('');
  const available=teamIDs.some(getter);
  const legend=compact?action('predictions','All League A'):'<span class="scale">0% <i></i> 100%</span>';
  const toolbar=compact?'':tools((key==='title'?'':byLeague())+queryField());
  const message=key==='priority'?payload.euro_safety_net?.reason:'';
  const output=!available?empty(clean(message)?'Projections unavailable for this snapshot.':message):
    !ids.length?empty('No matching teams. Try another filter.'):
    '<div class="scroll" tabindex="0" role="region" aria-label="'+title+'"><table class="predictions"><thead><tr>'+head+
    '</tr></thead><tbody>'+body+'</tbody></table></div>';
  return panel(symbol,title,legend,toolbar+note(description)+output+
    (key==='priority'?'<div class="all"><a class="action" href="../euro-qualifying/">EURO qualifying schedule '+icon('arrow')+'</a></div>':
    available?note('Select a probability to see its 95% simulation interval. A dash means the value is unavailable.'):''),
    'matrix');
}
function predictions() {
  const key=['movement','priority'].includes(selected)?selected:'title';
  return tabSet([['predictions','Title race',key==='title'],['predictions/movement','League movement',key==='movement'],
    ['predictions/priority','EURO priority',key==='priority']])+matrix(key);
}
function form(id) {
  const seq=facts('form').find(x=>x.team_id===id && x.availability_status==='available')?.result_sequence;
  return seq && /^[WDL]+$/.test(seq)?'<span class="form" title="Oldest to newest" aria-label="Recent form '+seq+'">'+
    [...seq].map(s=>'<b class="f'+s+'">'+s+'</b>').join('')+'</span>':'—';
}
function pathway(id) {
  const r=projection(id);
  if (!r || standing(id)?.blocked || standing(id)?.ordering_status!=='ready') return '—';
  if (r.p_quarter_final===1) return 'Quarter-finals';
  if (r.p_direct_promotion===1) return 'Promoted';
  if (r.p_direct_relegation===1) return 'Relegated';
  if (r.p_playoff_eligibility===1) {
    const tie=confirmed.find(f=>gamesOf(f,id) && f.stage_type==='play_off');
    return tie?stage(tie):'Play-offs';
  }
  return r.p_promotion===0 && r.p_relegation===0?'Stay in '+r.league:'Pending';
}
function groupPanel(g) {
  const rows=standings.filter(r=>String(r.group_id)===String(g.source_group_id)).sort((a,b)=>a.group_position-b.group_position);
  const heading=['#','Team','Pts','P','W','D','L','GF','GA','GD','Form','Path'].map(x=>'<th scope="col">'+x+'</th>').join('');
  const body=rows.map(r=>{
    const id=r.team_id,rank=(!r.blocked && r.ordering_status==='ready')?number(r.group_position):'Pending';
    return '<tr data-team="'+id+'" '+(filters.team===id?'class="highlight"':'')+'><td>'+rank+'</td><th scope="row">'+teamLink(id)+'</th>'+
      [r.points,r.played,r.wins,r.draws,r.losses,r.goals_for,r.goals_against,r.goal_difference].map(n=>'<td>'+number(n)+'</td>').join('')+
      '<td>'+form(id)+'</td><td>'+esc(pathway(id))+'</td></tr>';
  }).join('');
  return panel('list',esc(g.display_name),action('results/'+g.source_group_id,'Results'),
    '<div class="scroll" tabindex="0" role="region" aria-label="'+esc(g.display_name)+' standings"><table class="standings">'+
    '<thead><tr>'+heading+'</tr></thead><tbody>'+body+'</tbody></table></div>');
}
const byGroup=()=>field('group','Group',groups.filter(g=>!filters.league||filters.league===g.league).map(g=>[g.source_group_id,g.display_name]),filters.group,'All groups');
function tableView() {
  const active=groups.filter(g=>(!filters.group||String(g.source_group_id)===filters.group) &&
    (!filters.league||filters.league===g.league) && (!filters.team||groupOf(filters.team)===g.display_name));
  return panel('layers','League standings',action('predictions/movement','League movement'),tools(byLeague()+byGroup()+byTeam())+
    note('Computed group standings · Recent form runs from left to right, with the newest result last.'))+
    (active.map(groupPanel).join('')||empty('No matching group. Clear a filter to see more teams.'));
}
function scheduleView() {
  const finished=view==='results', matches=finished?results:fixtures;
  const statusNames=[...new Set(matches.map(fixtureState))];
  const days=[...new Set(matches.map(f=>clock(f)?.slice(0,10)).filter(Boolean))].sort();
  const competitions=[...new Set(matches.map(f=>f.stage_id||String(f.group_id)))];
  const select=field('stage','Group or stage',competitions.map(k=>[k,stage(matches.find(f=>(f.stage_id||String(f.group_id))===k))]).sort((a,b)=>a[1].localeCompare(b[1])),filters.stage,'All stages');
  const filtered=matches.filter(f=>(!filters.stage || (f.stage_id||String(f.group_id))===filters.stage) &&
    (!filters.team || gamesOf(f,filters.team)) && (!filters.date || clock(f)?.startsWith(filters.date)) &&
    (!filters.status || fixtureState(f)===filters.status));
  return panel('calendar',finished?'Results':'Fixtures',tabSet([['fixtures','Fixtures',!finished],['results','Results',finished]]),
    tools(select+byTeam()+field('date','Date',days.map(d=>[d,day(d)]),filters.date,'All dates')+
    (finished?'':field('status','Status',statusNames.map(s=>[s,s]),filters.status,'All statuses')))+
    note(filtered.length+' matches · UTC'+(finished?' · Confirmed scores':' · Home, draw and away probabilities cover 90 minutes only. Return legs exclude first-leg scores.'))+
    (filtered.length?'<div class="games">'+filtered.map(f=>match(f)).join('')+'</div>':empty('No matches for these filters.')));
}
// The per-slot modal pairings are independent. Never thread them together
// as one simulated draw, or infer the semi-final order from fixture dates.
function drawPairs(pairs) {
  const ties=pairs.filter(legs=>legs[0].stage_id==='league_a_quarter_final');
  if (ties.length!==4 || !Array.isArray(semifinal_draw) || semifinal_draw.length!==4) return;
  if (semifinal_draw.some(x=>!x)) return;
  const slots=[...semifinal_draw].sort((a,b)=>a.semifinal_slot-b.semifinal_slot);
  const ordered=slots.map((slot,i)=>ties.find(([a,b,...rest])=>
    +slot.semifinal_slot===i+1 && String(a.source_fixture_id)===String(slot.first_leg_fixture_id) &&
    a.home_team_id===slot.home_team_id && a.away_team_id===slot.away_team_id &&
    a.leg_number===1 && b?.leg_number===2 && !rest.length &&
    b.home_team_id===a.away_team_id && b.away_team_id===a.home_team_id));
  if (ordered.some(x=>!x) || new Set(ordered.flat().map(f=>String(f.source_fixture_id))).size!==8) return;
  const ids=ordered.flat().map(f=>f.home_team_id);
  if (new Set(ids).size===8 && ids.every(id=>Object.hasOwn(teams,id))) return ordered;
}
function titleTree(pairs) {
  const draw=drawPairs(pairs);
  if (!draw) return pairs.some(legs=>legs[0].stage_id==='league_a_quarter_final')?
    note('Bracket pending verification of all four quarter-finals.'):'';
  const entrants=draw.map(([a])=>[a.home_team_id,a.away_team_id]);
  const index=entrants.findIndex(ids=>ids.includes(filters.team));
  if (filters.team && index<0) return ''; // promotion/relegation ties have their own route
  const side=Math.floor(index/2);
  const active=i=>i===index && index>=0;
  const short=id=>esc(teams[id].draw);
  const club=id=>flag(id)+esc(nameOf(id));
  const settled=legs=>legs.every(f=>results.includes(f) && clean(f.suppression_reason));
  function outcome(legs) {
    if (!settled(legs)) return;
    const [a,b]=legs, last=b||a;
    const margin=a.final_home_goals-a.final_away_goals+(b?b.final_away_goals-b.final_home_goals:0);
    if (margin) return margin>0?a.home_team_id:a.away_team_id;
    const h=last.penalty_shootout_home_goals, v=last.penalty_shootout_away_goals;
    if (Number.isInteger(h) && Number.isInteger(v) && h!==v) return h>v?last.home_team_id:last.away_team_id;
  }
  const winners=draw.map(outcome);
  const connected=(stage,ids)=>{
    if (!ids.every(Boolean)) return;
    const matches=confirmed.filter(f=>f.stage_id===stage && ids.every(id=>gamesOf(f,id)));
    if (matches.length===1) return matches[0];
  };
  const semis=[0,1].map(i=>winners.slice(i*2,i*2+2));
  const finalists=semis.map(ids=>{
    const f=connected('league_a_semi_final',ids);
    return f && outcome([f]);
  });
  const bronze=semis.map((ids,i)=>finalists[i] && ids.find(id=>id!==finalists[i]));
  const stillIn=side>=0 && (!winners[index] || winners[index]===filters.team);
  const title=stillIn && (!finalists[side] || finalists[side]===filters.team);
  const thirdPlace=stillIn && (!bronze[side] || bronze[side]===filters.team);
  const route=projection(filters.team);
  const line=(label,content,lit=false)=>'<div class="nl-node'+(lit?' highlight':'')+'"><div class="nl-caption">'+label+'</div>'+content+'</div>';
  const dates=legs=>legs.map(f=>when(clock(f),{day:'numeric',month:'short'})).join(' · ');
  const quarters=draw.map((legs,i)=>{
    const rows=entrants[i].map(id=>{
      const p=projection(id);
      const value=settled(legs)?legs.reduce((s,f)=>s+(f.home_team_id===id?f.final_home_goals:f.final_away_goals),0):
        p?pct(p.p_semi_final):'';
      const hot=id===filters.team;
      return '<button class="nl-entrant'+(hot?' selected':'')+'" data-trace="'+id+'" aria-pressed="'+hot+
        '" aria-label="Highlight '+esc(nameOf(id))+(value!==''?', '+value:'')+'"><span>'+club(id)+'</span><b>'+(winners[i]===id?icon('right'):'')+value+'</b></button>';
    }).join('');
    return line(dates(legs)+(settled(legs)?' · Aggregate':''),rows,active(i));
  }).join('');
  const feeder=(id,desc,lit)=>'<div class="nl-feeder'+(lit?' selected':'')+'">'+(id?club(id):desc)+'</div>';
  const semifinals=semis.map((ids,i)=>line('Semi-final '+(i?'B':'A'),ids.map((id,j)=>{
    const k=2*i+j;
    return feeder(id,'Winner · '+entrants[k].map(short).join(' / '),active(k) && stillIn);
  }).join(''),side===i && stillIn)).join('');
  const medal=(ids,third)=>line((third?icon('layers')+' Third place':icon('cup')+' Final'),
    ids.map((id,i)=>feeder(id,(third?'Loser':'Winner')+' of semi-final '+(i?'B':'A'),
      side===i && (third?thirdPlace:title))).join(''),third?(thirdPlace && !title):title);
  const col=(title,body)=>'<div class="nl-round"><h3>'+title+'</h3><div>'+body+'</div></div>';
  const ribbon=route?'<div class="nl-progression">'+teamLink(filters.team)+[
    ['Semi-final','p_semi_final'],['Final','p_final'],['Champion','p_champion'],['Third-place match','p_third_place']
  ].map(([label,key])=>'<span>'+label+'<b>'+pct(route[key])+'</b></span>').join('')+'</div>':'';
  return '<div class="nl-guide">'+(projectionOK?'Percentages show the chance of advancing over both legs. ':'')+
    'Select a team to trace its route. '+
    '<a href="https://www.uefa.com/uefanationsleague/news/02ab-221d9e23448d-d862e943f6f2-1000/">UEFA draw</a></div>'+
    ribbon+'<div class="scroll nl-draw" role="region" aria-label="Nations League title bracket" tabindex="0"><div class="nl-bracket">'+
    col('Quarter-finals',quarters)+col('Semi-finals · 9–10 Jun',semifinals)+
    col('Medal matches · 13 Jun',medal(finalists,false)+'<div class="nl-bronze">'+medal(bronze,true)+'</div>')+
    '</div></div>';
}
function knockout() {
  const ties=new Map();
  for (const f of confirmed) {
    // Official IDs refer to individual legs. Only reverse fixtures in the
    // same stage and between the same two teams can share a pairing.
    const key=[f.stage_id,...[f.home_team_id,f.away_team_id].sort()].join('/');
    if (!ties.has(key)) ties.set(key,[]);
    ties.get(key).push(f);
  }
  const pairs=[...ties.values()].map(legs=>legs.sort((a,b)=>a.leg_number-b.leg_number));
  const order=[...new Set(['league_a_quarter_final','a_b_playoff','b_c_playoff',...confirmed.map(f=>f.stage_id)])];
  const cards=order.map(k=>{
    const rounds=pairs.filter(legs=>legs[0].stage_id===k && (!filters.team || gamesOf(legs[0],filters.team)));
    if (!rounds.length) return '';
    const metric=k==='league_a_quarter_final'?'p_semi_final':k.endsWith('_playoff')?'p_playoff_win':'';
    return panel('tree',stage(rounds[0][0]),action('fixtures/'+k,'Match forecasts'),
      (metric?note(metric==='p_semi_final'?'Chance of reaching the semi-finals over both legs.':'Chance of winning the play-off over both legs.'):'')+
      '<div class="paths">'+rounds.map(legs=>{
        const {home_team_id:h,away_team_id:a}=legs[0];
        const chance=id=>metric && projection(id)?'<b>'+pct(projection(id)[metric])+'</b>':'';
        const team=id=>'<div class="contender">'+teamLink(id)+chance(id)+'</div>';
        return '<article class="path series">'+team(h)+team(a)+'<div class="legs">'+legs.map(f=>
          '<div><span>'+esc(nameOf(f.home_team_id))+' at home</span><span>'+(results.includes(f)?f.final_home_goals+' – '+f.final_away_goals:
          future(f)?timestamp(clock(f)):esc(fixtureState(f)))+'</span></div>').join('')+'</div></article>';
      }).join('')+'</div>');
  }).join('');
  const simulated=projectionOK?tree.filter(f=>f.stage_status==='projected' && clean(f.suppression_reason) &&
    (!filters.team || gamesOf(f,filters.team)) && Object.hasOwn(teams,f.home_team_id) && Object.hasOwn(teams,f.away_team_id)):[];
  const later=simulated.length?panel('cup','Projected pairings',action('predictions','Team chances'),
    note('Each slot shows its most frequent simulated pairing. These examples are independent, so the same team may appear in conflicting slots. The teams shown are possible opponents.')+
    '<div class="paths">'+simulated.map(f=>'<article class="path"><span class="path-label">'+esc(stage(f))+' · Illustration</span><div class="pair">'+
      teamLink(f.home_team_id)+'<strong>vs</strong>'+teamLink(f.away_team_id)+'</div></article>').join('')+'</div>'):'';
  return panel('tree','Knockout bracket','<a class="action" href="../euro-qualifying/#paths">EURO draw paths '+icon('arrow')+'</a>',
    tools(byTeam(teamIDs.filter(id=>confirmed.some(f=>gamesOf(f,id)))))+titleTree(pairs))+
    (cards||empty('No official ties to show.'))+later;
}
function profile(id) {
  const s=standing(id), p=projection(id), q=priority(id);
  const recent=results.filter(f=>gamesOf(f,id)), next=fixtures.filter(f=>gamesOf(f,id));
  const history=payload.forecast_input_evidence?.per_team?.find(r=>r.team_id===id);
  const info=(key,value)=>'<div class="stat"><span>'+key+'</span><b>'+esc(value)+'</b></div>';
  const position=s.ordering_status==='ready' && !s.blocked?number(s.group_position):'Pending';
  const stats=info('Position',position)+info('Points',number(s.points))+info('Played',number(s.played))+
    info('W / D / L',[s.wins,s.draws,s.losses].map(number).join(' / '))+info('Goals',number(s.goals_for)+' – '+number(s.goals_against))+
    info('Path',pathway(id));
  const metrics=s.league==='A'?{...titleColumns,...movementColumns}:movementColumns;
  const chances=!p?[]:Object.entries(metrics).map(([k,title])=>{
    const ci=interval(id,k);
    return '<div class="chance"><span>'+title+'</span><b>'+pct(p[k])+'</b><small>'+(ci?pct(ci.mc_lower_95)+' – '+pct(ci.mc_upper_95):'—')+'</small></div>';
  });
  const forecastPanel=p?panel('chart','Tournament chances',action('predictions','Predictions'),
    '<div class="chance labels"><span>Outcome</span><span>Chance</span><span>95% interval</span></div>'+chances.join('')+
    note('Intervals reflect simulation sampling error only.')):panel('chart','Tournament chances','',empty('No projections available.'));
  const ranks=sections.projected_outcomes?.status==='available' && projectionOK?
    facts('projected_outcomes').filter(r=>r.team_id===id && ['resolved','projected'].includes(r.ranking_status) && clean(r.suppression_reason)).sort((a,b)=>a.rank-b.rank):[];
  const rankPanel=ranks.length?panel('list','Group finish',action('standings/'+s.group_id,esc(groupOf(id))),
    '<div class="finish">'+ranks.map(r=>info('Rank '+number(r.rank),pct(r.probability))).join('')+'</div>'):'';
  const games=(title,rows,url)=>panel('calendar',title,action(url,'All matches'),'<div class="games">'+rows.map(f=>match(f)).join('')+'</div>');
  const queue=q?panel('list','EURO priority',action('predictions/priority','Full queue'),
    note('Mean queue position <b>'+number(q.expected_queue_position)+'</b> before other qualification routes are applied.')):'';
  return '<section class="panel"><div class="profile">'+flag(id)+'<div><h2>'+esc(nameOf(id))+'</h2><p>'+esc(groupOf(id))+'</p></div>'+
    form(id)+'<a class="action" href="../euro-qualifying/#teams/'+id+'">EURO fixtures '+icon('arrow')+'</a></div>'+
    '<div class="stats">'+stats+'</div></section><div class="split">'+forecastPanel+'<div>'+rankPanel+queue+
    (next.length?games('Next matches',next,'fixtures'):'')+'</div></div>'+
    (recent.length?games('Recent results',recent,'results'):'')+
    (history?note('Forecast inputs include '+number(history.consumed_result_count)+' results for this team, through '+timestamp(history.latest_evidence_at_utc)+'.'):'')+action('teams','All teams');
}
function methodology() {
  const rules=[...document.querySelectorAll('#format .nl-format-card')].map(card=>{
    const title=card.querySelector('h3')?.textContent;
    if (card.classList.contains('article15-card')) {
      const inputs=[...card.querySelectorAll('li')].map(li=>li.firstChild.textContent.replace(/:$/,'')+' · '+li.childNodes[1].textContent.trim());
      const hashes=[...card.querySelectorAll('.provenance-hash')].map(h=>'<p>'+esc(h.textContent)+'</p>');
      return '<h3>'+esc(title)+'</h3><p>'+inputs.map(esc).join('<br>')+'</p>'+
        '<details><summary>Ranking input hashes</summary>'+hashes.join('')+'</details>';
    }
    const value=card.querySelector('p:last-of-type')?.textContent;
    return title && value?'<h3>'+esc(title)+'</h3><p>'+esc(value)+'</p>':'';
  }).join('');
  return panel('info','Forecasts and format','','<div class="prose"><h3>Match probabilities</h3>'+
    '<p>The published Elo and calibrated goal model provides home win, draw and away win chances for 90 minutes. Extra time and penalties are excluded. Second legs are forecast independently of the first-leg score. Open a match’s forecast inputs for its cutoff and venue assumption.</p>'+
    '<h3>Tournament chances</h3><p>Simulations combine the accepted results, competition rules and remaining fixtures. Winning a tie and winning one leg are separate outcomes. The EURO queue describes priority before other routes to qualification are applied.</p>'+
    '<h3>Reading the intervals</h3><p>Each 95% Wilson interval estimates sampling variation from repeated simulations for one team and outcome. Percentage points are abbreviated pp. The intervals exclude uncertainty in the football model and do not provide simultaneous coverage across teams or outcomes. A zero estimate means the event occurred in none of the simulations.</p>'+
    '<h3>Data and refresh</h3><p>UEFA competition data through '+timestamp(m.accepted_data_cutoff_utc)+'. This page was generated '+timestamp(m.generated_at_utc)+'. All times are UTC. A pending result stays unscored until confirmed.</p>'+
    rules+details+'</div>');
}
function reset(route) {
  filters={}; sort={};fixturePage=0;
  if (route==='euro-2028') selected='priority';
  if (view==='standings' && groups.some(g=>String(g.source_group_id)===selected)) filters.group=selected;
  if (view==='fixtures' && confirmed.some(f=>f.stage_id===selected)) filters.stage=selected;
  if (view==='results' && groups.some(g=>String(g.source_group_id)===selected)) filters.stage=selected;
}
function page() {
  switch(view) {
    case 'standings': return tableView();
    case 'fixtures': case 'results': return scheduleView();
    case 'predictions': return predictions();
    case 'knockout': return knockout();
    case 'teams': return standing(selected)?profile(selected):teamsPanel(teamIDs);
    case 'methodology': return methodology();
    default: return '<div class="split">'+titleRace()+nextGames()+'</div>'+matrix('title',true);
  }
}
function change(key,value) {
  filters[key]=value;
  if (key==='league') {filters.group='';filters.team='';}
  if (key==='group') filters.team='';
  if (view==='standings' && key==='team') {filters.group='';filters.league='';}
  paint();
}
function click(button) {
  const d=button.dataset;
  if ('trace' in d) {
    change('team',filters.team===d.trace?'':d.trace);
    app.querySelector('[data-trace="'+d.trace+'"]')?.focus({preventScroll:true});
    return;
  }
  if ('reset' in d) {filters={};paint();return;}
  if ('step' in d) {
    fixturePage+=Number(d.step);
    app.querySelector('.next').outerHTML=nextGames();
    app.querySelector('[data-step="'+d.step+'"]:enabled')?.focus({preventScroll:true});
  }
  if ('sort' in d) {
    const asc=button.closest('th').getAttribute('aria-sort');
    sort={key:d.sort,asc:asc?asc==='descending':!d.sort.startsWith('p_')};
    const region=button.closest('.scroll'),x=region.scrollLeft;
    paint();
    const target=app.querySelector('[data-sort="'+d.sort+'"]');
    target.closest('.scroll').scrollLeft=x;
    target.focus({preventScroll:true});
  }
  if ('ci' in d) {
    const active=button.classList.contains('active');
    hideInterval();
    if (active) return;
    button.classList.add('active');
    const tip=document.createElement('div');
    tip.className='ci';tip.setAttribute('role','status');tip.textContent=d.ci;
    app.append(tip);
    const rect=button.getBoundingClientRect();
    tip.style.top=Math.max(8,Math.min(innerHeight-tip.offsetHeight-8,rect.top>tip.offsetHeight+80?rect.top-tip.offsetHeight-8:rect.bottom+8))+'px';
  }
}
function hideInterval() {
  app.querySelector('.heat.active')?.classList.remove('active');
  app.querySelector('.ci')?.remove();
}
function watch() {
  document.addEventListener('keydown',e=>{if(e.key==='Escape')hideInterval();});
  document.addEventListener('click',e=>{if(!e.target.closest('[data-ci]'))hideInterval();});
  window.addEventListener('scroll',hideInterval,true);
  const snapshot=()=>[stale(),...fixtures.map(fixtureState)].join('|');
  let last=snapshot(),timer;
  const update=()=>{
    const now=snapshot();
    if (now!==last) {
      last=now;
      navigate(false,true);
    }
    // Refresh at kickoff even when a page stays open between scheduled checks.
    clearTimeout(timer);
    const events=[...upcoming().map(f=>Date.parse(clock(f))),Date.parse(m.last_refresh_at_utc)+1000*m.freshness_threshold_seconds+1];
    const wait=Math.min(30000,...events.map(t=>t-Date.now()).filter(ms=>ms>0));
    timer=setTimeout(update,wait);
  };
  document.addEventListener('visibilitychange',update);
  window.addEventListener('pageshow',update);
  update();
}
const dashboard={
  ready:standings.length===teamIDs.length && teamIDs.every(standing) && groups.length>0 && facts('standings').length>0,
  tabs:{overview:['Overview','grid'],standings:['Standings','list'],fixtures:['Fixtures','calendar'],
    predictions:['Predictions','chart'],knockout:['Knockout','tree'],teams:['Teams','club'],methodology:['Methodology','info']},
  aliases:{groups:'standings',outlook:'predictions','euro-2028':'predictions',tree:'knockout',format:'methodology',
    results:'results',match_forecasts:'fixtures',projected_outcomes:'predictions',form:'standings',structure:'standings',
    'source-lineage':'methodology','data-credits':'methodology'},
  header,page,reset,change,click,watch,
  input(input) {
    if (!input.hasAttribute('data-query')) return;
    filters.query=input.value;
    const pos=input.selectionStart;
    paint();
    const field=app.querySelector('[data-query]');
    field.focus({preventScroll:true});
    field.setSelectionRange(pos,pos);
  }
};
