// CL presentation reads the approved public sections. No network or inference.
(() => {
  'use strict';
  const byId = id => document.getElementById(id);
  const app = byId('cl-app');
  const payload = JSON.parse(byId('dashboard-payload').textContent);
  const {metadata:m, sections, cl_tournament_evidence:evidence} = payload;
  const catalog = JSON.parse(byId('cl-catalog').textContent);
  const esc = x => String(x ?? '').replace(/[&<>"']/g, c => ({
    '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'
  })[c]);
  if (!CSS.supports('selector(&)') || !Object.hasOwn || !window.HTMLDialogElement) return;
  const rows = id => sections[id]?.status === 'available' ? sections[id].rows : [];
  const facts = id => ['available','stale','partial'].includes(sections[id]?.status) ? sections[id].rows : [];
  const eligible = m.production_eligible === true && m.source_status === 'accepted' &&
    !['blocked','revision_blocked','pre_draw'].includes(m.lifecycle_state);
  const tournament = eligible && m.tournament_status === 'available' &&
    ['progression_probabilities','qualification_bands','projected_outcomes','rank_distributions']
      .every(id=>rows(id).length>0);
  const forecasts = eligible && m.forecast_status === 'available' && rows('match_forecasts').length>0;
  const clubs = facts('standings');
  if (!clubs.length) return;
  const team = name => Object.hasOwn(catalog.clubs,name) ? catalog.clubs[name] : {};
  const short = name => esc(team(name).name || name);
  const when = (date, options) => date && Number.isFinite(Date.parse(date)) ?
    new Date(date).toLocaleString('en-GB',{...options,timeZone:'UTC'}) : 'Unavailable';
  const day = date => when(date,{day:'numeric',month:'short',year:'numeric'});
  const time = date => when(date,{hour:'2-digit',minute:'2-digit'});
  const timestamp = date => date ? day(date)+' · '+time(date)+' UTC' : 'Unavailable';
  const ko = f => f['Kickoff (UTC)'];
  const key = f => JSON.stringify([ko(f),f.Home,f.Away]);
  const upcoming = () => facts('fixtures').filter(f => Date.parse(ko(f)) > Date.now());
  const predictions = new Map((forecasts ? rows('match_forecasts') : []).map(f=>[key(f),f]));
  const stages = ['Direct round of 16','Knockout play-off','Eliminated after league phase',
    'Round of 16','Quarter-final','Semi-final','Final','Winner'];
  const stageNames = ['Top 8','Play-off','Out','Last 16','QF','SF','Final','Winner'];
  const fields = ['direct_round_of_16','knockout_play_off','eliminated','round_of_16',
    'quarter_final','semi_final','final','champion'];
  const values = tournament ? rows('progression_probabilities') : [];
  const N = evidence?.simulation_count;
  const interval = row => row?.['95% sampling interval'] || 'Unavailable';
  const number = row => row && /^\d+(\.\d+)?%$/.test(row.Chance) ? parseFloat(row.Chance) : null;
  const counts = (name,kind) => evidence?.[kind+'_counts']?.filter(c=>c.club_id === team(name).id) || [];
  const stats = clubs.map(c => {
    const name = c.Club, samples = counts(name,'stage');
    const stagesForClub = stages.map((label,j) => {
      const row = values.find(r=>r.Club === name && r.Outcome === label);
      const n = samples.find(x=>x.stage_id === fields[j])?.count;
      const pct = number(row);
      return {value:pct != null && N && Number.isInteger(n) ? n*100/N : pct,
        text:esc(row?.Chance || '—'), ci:esc(interval(row))};
    });
    const rank = tournament ? rows('rank_distributions').filter(r=>r.Club===name).sort((a,b)=>a.Position-b.Position) : [];
    const ranks = counts(name,'rank');
    const mean = rank.length && N && ranks.length===clubs.length && ranks.reduce((a,r)=>a+r.count,0)===N
      ? ranks.reduce((a,r)=>a+r.rank*r.count,0)/N : null;
    return {...c,rank,mean,stages:stagesForClub, form:facts('form').find(x=>x.Club===name)?.Form};
  });
  const leaders = stats.filter(c=>c.stages[7].value!=null).sort((a,b)=>b.stages[7].value-a.stages[7].value);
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
  function crest(name) {
    return team(name).crest ? '<img alt="" class="crest" src="'+team(name).crest+'">' : icon('club');
  }
  function link(name,full=false) {
    return '<a class="club" aria-label="'+esc(name)+'" href="#clubs/'+encodeURIComponent(name)+'">'+crest(name)+'<span>'+(full?esc(name):short(name))+'</span></a>';
  }
  const action = (id,label) => '<a class="action" href="#'+id+'">'+label+icon('arrow')+'</a>';
  const empty = (id,fallback) => '<p class="empty">'+esc(sections[id]?.reason || fallback)+'</p>';
  const panel = (symbol,title,tools,body,extra='') => '<section class="panel '+extra+'"><header><h2>'+icon(symbol)+title+'</h2>'+tools+'</header>'+body+'</section>';
  const note = '<p class="note">95% intervals measure simulation sampling error only. Model and tie-break uncertainty are excluded.</p>';
  const tabs = {overview:['Overview','grid'],standings:['Standings','list'],fixtures:['Fixtures','calendar'],
    predictions:['Predictions','chart'], knockout:['Knockout','tree'],clubs:['Clubs','club'],methodology:['Methodology','info']};
  const aliases = {structure:'methodology',form:'standings',match_forecasts:'fixtures',rank_distributions:'clubs',
    qualification_bands:'standings',knockout_paths:'knockout',progression_probabilities:'predictions',projected_outcomes:'overview',results:'fixtures'};
  let view, selected, fixturePage=0, results=false, matchday='', bracketClub='', sort={}, lastTime='';
  const season = m.competition_display_name.match(/\d{4}\/\d{2}/)?.[0] || '';
  const league = m.competition_display_name.replace('UEFA ','').replace(season,'').trim();
  const oldNav = document.querySelector('.competition-navigation');
  const brand = '<a class="brand" href="#overview" aria-label="xGelo home"><svg width="34" height="30" viewBox="0 0 36 30" aria-hidden="true"><path fill="#4188ff" d="M0 26 10 10h7L7 26zm10 0L24 4h8L18 26z"/><path fill="#77cfff" d="m21 26 8-13 5 8-3 5z"/></svg>xGelo</a>';
  const status = () => {
    const elapsed = Date.now()-Date.parse(m.last_refresh_at_utc);
    if (!Number.isFinite(elapsed) || elapsed > m.freshness_threshold_seconds*1000 || elapsed < -3600000 || m.freshness_status==='stale') return 'Stale snapshot';
    if (m.freshness_status==='delayed') return 'Delayed snapshot';
    if (m.showing_last_accepted_snapshot) return 'Last accepted snapshot';
    return forecasts && tournament ? 'Live forecast' : forecasts ? 'Match forecasts only' : tournament ? 'Tournament only' : 'Results only';
  };
  function shell() {
    const state = status();
    const nav = Object.entries(tabs).map(([id,[label,symbol]])=>'<a href="#'+id+'" '+(view===id?'aria-current="page"':'')+'>'+icon(symbol)+label+'</a>').join('');
    const warnings = (!tournament || !forecasts || m.showing_last_accepted_snapshot)
      ? [!forecasts && (sections.match_forecasts.reason || 'Match forecasts unavailable.'), !tournament && (['progression_probabilities','qualification_bands','projected_outcomes','rank_distributions'].map(id=>sections[id]).find(s=>s?.status!=='available')?.reason || 'Tournament projections unavailable.'), m.showing_last_accepted_snapshot && 'Showing the last accepted snapshot.'].filter(Boolean) : [];
    if (facts('fixtures').some(f=>Date.parse(ko(f))<=Date.now())) {
      warnings.push('Kickoff has passed for a scheduled match. Its forecast is archived until results are confirmed.');
    }
    if (/venue baseline/i.test(m.forecast_model_quality)) warnings.push(m.forecast_model_quality);
    if (m.result_confirmation_pending_count>0) warnings.push(m.result_confirmation_pending_count+' result(s) awaiting confirmation.');
    if (state==='Stale snapshot') warnings.push('Stale snapshot. Check the last update before relying on these forecasts.');
    return '<div class="top"><div class="wrap line">'+brand+'<details class="switch"><summary>Competitions '+icon('down')+'</summary><div>'+oldNav.innerHTML+'</div></details>'+
      '<button class="find" aria-label="Search clubs" data-search>'+icon('search')+'<span>Search clubs</span><kbd>/</kbd></button>'+
      '<span class="updated">'+icon('clock')+'Updated '+esc(timestamp(m.last_refresh_at_utc))+'</span></div></div>'+
      '<div class="banner"><div class="wrap"><div class="tagline"><span class="status '+(state==='Live forecast'?'live':'')+'">'+state+'</span><span>UEFA &nbsp; / &nbsp; '+season+'</span></div>'+
      '<h1>'+esc(league)+'</h1><div class="facts"><span>'+icon('club')+clubs.length+' clubs</span><span>'+icon('ball')+esc(m.completed_result_count)+' played</span>'+
      '<span>'+icon('calendar')+upcoming().length+' upcoming</span>'+(tournament?'<span>'+icon('layers')+Number(m.simulation_count).toLocaleString('en-US')+' simulations</span>':'')+'</div></div></div>'+
      '<div class="tabs"><nav class="wrap" aria-label="Champions League sections">'+nav+'</nav></div>'+
      '<div class="wrap"><div id="alerts">'+[...new Set(warnings)].map(w=>'<p class="warn">'+esc(w)+'</p>').join('')+'</div>'+
      '<main id="cl-view" tabindex="-1"></main><footer><span class="phone-time">Updated '+esc(timestamp(m.last_refresh_at_utc))+'</span><span>'+esc(payload.credits.attribution)+'</span><a href="#methodology">Data &amp; methodology</a></footer></div>'+
      '<dialog aria-label="Search clubs"><div class="searchline">'+icon('search')+'<input type="search" aria-label="Search clubs" placeholder="Search clubs"><button class="tool" aria-label="Close" data-close>'+icon('close')+'</button></div><div id="matches"></div></dialog>';
  }
  function titleRace() {
    if (!leaders.length) return panel('cup','Title favourites','','<p class="empty">Tournament forecasts are unavailable for this snapshot.</p>');
    const rows = leaders.slice(0,8).map((c,i)=>{
      const s=c.stages[7], width=leaders[0].stages[7].value ? 100*s.value/leaders[0].stages[7].value : 0;
      return '<div class="runner"><span class="pos">'+(i+1)+'</span>'+link(c.Club)+
        '<span class="track"><i style="width:'+width+'%"></i></span><strong title="95% sampling interval '+s.ci+'">'+s.text+'</strong></div>';
    });
    return panel('cup','Title favourites',action('predictions','All clubs'),'<div class="race">'+rows.join('')+'</div>','title-race');
  }
  function match(f,compact=false) {
    const past = Date.parse(ko(f)) <= Date.now();
    const pred = !past && predictions.get(key(f));
    const details = pred ? ['Home win','Draw','Away win'].map((k,i)=>'<span>'+['Home','Draw','Away'][i]+' <b>'+esc(pred[k])+'</b></span>').join('') : '';
    const mid = f.Score || (past?'—':time(ko(f)));
    return '<article class="match">'+(!compact?'<div class="kick">MD '+esc(f.Matchday)+' · '+esc(timestamp(ko(f)))+'</div>':'')+
      '<div class="pair">'+link(f.Home)+'<strong>'+esc(mid)+'</strong>'+link(f.Away)+'</div>'+
      (pred?'<div class="odds">'+details+'</div>'+(!compact?'<div class="xg">Expected goals <b>'+esc(pred['Expected home goals'])+' – '+esc(pred['Expected away goals'])+'</b> · Likely score <b>'+esc(pred['Most likely score'])+'</b></div>':''):
        '<div class="xg">'+esc(past && !f.Score && facts('fixtures').includes(f)?'Result awaiting confirmation':f.Status)+(past?'':' · Forecast unavailable')+'</div>')+'</article>';
  }
  function nextGames() {
    const games=upcoming(), pages=[];
    for (const f of games) {
      if (!pages.length || pages.at(-1).length===3 || day(ko(pages.at(-1)[0]))!==day(ko(f))) pages.push([]);
      pages.at(-1).push(f);
    }
    fixturePage=Math.min(fixturePage,Math.max(0,pages.length-1));
    const group = pages[fixturePage];
    if (!group) return panel('calendar','Upcoming matches',action('results','Results'),empty('fixtures','No upcoming matches.'));
    const next = (dir,disabled) => '<button class="tool" aria-label="'+(dir==='left'?'Previous':'Next')+' matches" data-page="'+dir+'" '+(disabled?'disabled':'')+'>'+icon(dir)+'</button>';
    return panel('calendar','Upcoming matches','<div class="line">'+next('left',!fixturePage)+next('right',fixturePage===pages.length-1)+'</div>',
      '<div class="match-date">'+when(ko(group[0]),{weekday:'short',day:'numeric',month:'short',year:'numeric'})+' <span>Matchday '+esc(group[0].Matchday)+' · UTC</span></div>'+
      group.map(f=>match(f,true)).join('')+'<div class="all">'+action('fixtures','All fixtures')+'</div>','next');
  }
  const dot = n => '<i class="dot z'+n+'"></i>';
  function form(c) {
    return c.form ? '<span class="form" title="Oldest to newest">'+c.form.split(' ').map(x=>'<b class="f'+esc(x)+'">'+esc(x)+'</b>').join('')+'</span>' : '—';
  }
  const scale = '<span class="scale">0% <i></i> 100% · Red for elimination</span>';
  function heat(s, j, name) {
    if (s.value==null) return '<td>—</td>';
    const color = j===2 ? '223,85,113' : '42,122,255';
    return '<td><button class="heat" data-ci title="'+s.ci+'" aria-label="'+esc(name)+' · '+stages[j]+' '+s.text+' · 95% sampling interval '+s.ci+'" style="background:rgba('+color+','+(.06+.77*Math.sqrt(s.value/100))+')">'+s.text+'</button></td>';
  }
  function matrix(standing=false,limit=null) {
    const id=standing?'standings':'predictions';
    const cols=standing?['#','Club','P','W','D','L','GF','GA','GD','Pts','Form','Avg. finish']:['Club'];
    const titles=standing?['Position','Club','Played','Won','Drawn','Lost','GF','GA','GD','Points','Form','mean']:['Club'];
    const end=standing?3:8;
    if (tournament) {
      cols.push(...stageNames.slice(0,end));
      titles.push(...stages.slice(0,end));
    }
    const {index,dir} = sort[id] || {index:standing?0:8,dir:standing?1:-1};
    const field=titles[index];
    const value=c=>stages.includes(field) ? c.stages[stages.indexOf(field)].value : field==='Form' ?
      c.form?.split(' ').reduce((t,x)=>t+(x==='W'?3:x==='D'?1:0),0) : c[field];
    const sorted=[...stats].sort((a,b)=>{
      const x=value(a),y=value(b);
      if (x==null || y==null) return Number(x==null)-Number(y==null);
      return dir*(field==='Club'?team(a.Club).name?.localeCompare(team(b.Club).name) || a.Club.localeCompare(b.Club):x-y);
    });
    const data = sorted.slice(0,limit||clubs.length);
    if (standing && !tournament) {cols.pop();titles.pop();}
    const head=cols.map((label,j)=>'<th scope="col" '+(j===index?'aria-sort="'+(dir>0?'ascending':'descending')+'"':'')+'><button data-sort="'+id+'" data-index="'+j+'" title="'+(titles[j]==='mean'?'Expected finishing position':titles[j])+'">'+label+(j===index?(dir===1?' ↑':' ↓'):'')+'</button></th>').join('');
    const body=data.map(c=>{
      const pos=Number(c.Position);
      const points=standing?['Played','Won','Drawn','Lost','GF','GA','GD','Points'].map(k=>'<td>'+(k==='GD'&&c[k]>0?'+':'')+esc(c[k])+'</td>').join('')+
        '<td>'+form(c)+'</td>'+(tournament?'<td>'+(c.mean?.toFixed(1)??'—')+'</td>':''):'';
      return '<tr class="'+(standing && !index && [8,24].includes(pos) && dir===1?'cut':'')+'">'+
        (standing?'<td>'+dot(pos<=8?1:pos<=24?2:3)+pos+'</td>':'')+'<th scope="row">'+link(c.Club)+'</th>'+points+
        (tournament?c.stages.slice(0,end).map((s,j)=>heat(s,j,c.Club)).join(''):'')+'</tr>';
    }).join('');
    const legend = standing ? '<p class="note">'+dot(1)+'Top 8 &nbsp; '+dot(2)+'Play-off &nbsp; '+dot(3)+'Eliminated · Form runs oldest to newest.'+(tournament?' Average finish is the mean simulated rank.':'')+'</p>':
      '<p class="note">Top 8 qualify directly. Last 16 includes play-off winners. Select a probability for its 95% sampling interval.</p>';
    const grid='<div class="scroll" tabindex="0" role="region" aria-label="'+id+'"><table class="'+id+'"><thead><tr>'+head+'</tr></thead><tbody>'+body+'</tbody></table></div>';
    return panel(standing?'list':'chart',standing?'League standings':'Progression probabilities',
      limit?action('predictions','Full table'):standing?'':scale, '<div role="status" class="ci" hidden></div>'+grid+legend);
  }
  function schedule() {
    const past = facts('results').concat(facts('fixtures').filter(f=>Date.parse(ko(f))<=Date.now()));
    const games = results ? past.slice().reverse() : upcoming();
    const days = [...new Set(games.map(g=>String(g.Matchday)))];
    if (!days.includes(matchday)) matchday='';
    const controls = '<div class="line"><div class="toggle">'+['Upcoming','Results'].map((x,i)=>'<button data-games="'+i+'" aria-pressed="'+(Boolean(i)===results)+'">'+x+'</button>').join('')+'</div>'+
      '<select aria-label="Matchday" id="md"><option value="">All matchdays</option>'+days.map(x=>'<option value="'+esc(x)+'" '+(x===matchday?'selected':'')+'>Matchday '+esc(x)+'</option>').join('')+'</select></div>';
    const shown=games.filter(f=>!matchday || String(f.Matchday)===matchday);
    const archive=results && forecasts && document.querySelector('#match_forecasts .past-kickoff-archive');
    return panel('calendar',results?'Results & status':'Fixtures & forecasts',controls,(shown.length?
      '<div class="games">'+shown.map(f=>match(f)).join('')+'</div>':empty(results?'results':'fixtures','No matches in this view.'))+(archive?archive.outerHTML:''));
  }
  function profile(name) {
    const c=stats.find(x=>x.Club===name);
    if (!c) return panel('club','All clubs','', '<div class="club-grid">'+[...clubs].sort((a,b)=>a.Club.localeCompare(b.Club)).map(r=>link(r.Club,true)).join('')+'</div>');
    const elo=eligible && team(name).elo;
    const top='<div class="profile">'+crest(name)+'<div><h2>'+esc(name)+'</h2><p>'+esc(c.Position)+' / '+clubs.length+' in the league · '+esc(c.Points)+' points'+
      (elo?' · '+elo+' Elo at '+day(m.forecast_provenance?.rating_cutoff_utc):'')+'</p></div>'+form(c)+'</div>';
    const max=Math.max(...c.rank.map(number),1);
    const chart = c.rank.length ? '<div class="rank-chart">'+c.rank.map(r=>'<button data-rank aria-label="Position '+esc(r.Position)+' · '+esc(r.Chance)+'" title="Position '+esc(r.Position)+' · '+esc(r.Chance)+'"><i class="z'+(r.Position<=8?1:r.Position<=24?2:3)+'" style="height:'+(number(r)*100/max)+'%"></i><small>'+esc(r.Position)+'</small></button>').join('')+'</div>'+
      '<p class="note" id="rank-label">Select a bar for the probability of finishing in that position.</p>'+
      '<details><summary>All position probabilities</summary><div class="rank-list">'+c.rank.map(r=>'<span>'+esc(r.Position)+' · '+esc(r.Chance)+'</span>').join('')+'</div></details>' : empty('rank_distributions','Position probabilities unavailable.');
    const games=upcoming().filter(f=>[f.Home,f.Away].includes(name));
    const forecast = panel('chart','Progression','','<div class="breakdown">'+c.stages.map((s,i)=>'<p><span>'+stages[i]+'</span><b>'+s.text+'</b><small>'+s.ci+'</small></p>').join('')+'</div>'+note);
    const other = bracketRows().filter(r=>sides(r).includes(name));
    const path = other.length ? '<p class="note">'+esc(sections.knockout_paths.reason)+'</p>'+other.map(r=>'<p class="opp">'+esc(r.Round)+link(sides(r).find(n=>n!==name))+'</p>').join('') : '';
    return panel('club','Club profile', action('clubs','All clubs'),top)+
      '<div class="split"><div>'+panel('calendar','Remaining fixtures','',games.map(f=>match(f)).join('')||empty('fixtures','No remaining fixtures.'))+
      (tournament?panel('chart','Finishing position',c.mean?'Mean '+c.mean.toFixed(1):'',chart):'')+'</div><div>'+
      (tournament?forecast:'')+(path?panel('tree',m.forecast_scope==='unconditioned_regulations_prior'?'Sample opponents':'Opponents',action('knockout','Bracket'),path):'')+'</div></div>';
  }
  const bracketRows = () => tournament ? rows('knockout_paths') : [];
  const sides = r => [r['Club A'],r['Club B']];
  function bracket() {
    const paths=bracketRows();
    if (!paths.length) return panel('tree','Knockout', '',empty('knockout_paths','No bracket available.'));
    const rounds = [stages[1],...stages.slice(3,7)];
    let prior = paths.filter(r=>r.Round==='Final');
    const order=[prior];
    for (const stage of rounds.slice(0,-1).reverse()) {
      const pairs = paths.filter(r=>r.Round===stage);
      const next = prior.flatMap(row=>sides(row).map(name=>pairs.find(p=>sides(p).includes(name))).filter(Boolean));
      prior = next.length===pairs.length && new Set(next).size===pairs.length ? next : pairs;
      order.unshift(prior);
    }
    const controls='<select id="path-filter" aria-label="Highlight route"><option value="">Highlight a club</option>'+
      [...new Set(paths.flatMap(sides))].sort().map(n=>'<option '+(bracketClub===n?'selected':'')+' value="'+esc(n)+'">'+short(n)+'</option>').join('')+'</select>';
    const tree=order.map((round,i)=>'<div class="round r'+i+'"><h3>'+rounds[i]+'</h3><div>'+round.map(r=>{
      const goesOn = order[i+1]?.flatMap(sides) || [];
      return '<div class="tie '+(bracketClub && sides(r).includes(bracketClub)?'highlight':'')+'" title="'+esc(r.Format)+'">'+sides(r).map(n=>'<div class="'+(n===bracketClub?'selected':'')+'">'+link(n)+(goesOn.includes(n)?icon('right'):'')+'</div>').join('')+'</div>';
    }).join('')+'</div></div>').join('');
    return panel('tree',m.forecast_scope==='unconditioned_regulations_prior'?'Sample knockout bracket':'Knockout bracket',controls,
      '<p class="note">'+esc(sections.knockout_paths.reason)+' Arrows show who advances. Two legs per tie, then a single neutral final.</p><div tabindex="0" class="scroll"><div class="bracket">'+tree+'</div></div>');
  }
  function history() {
    if (leaders.length!==clubs.length || !N || leaders.some(c=>team(c.Club).wins==null) ||
        Date.parse(m.tournament_information_cutoff_utc)<Date.parse(catalog.tournament_information_cutoff_utc)) return '';
    const delta=leaders.map(c=>[c,c.stages[7].value-100*team(c.Club).wins/catalog.simulation_count]).sort((a,b)=>b[1]-a[1]);
    const changes=delta.some(([,v])=>Math.abs(v)>.00001);
    return panel('clock','Title chances since '+day(catalog.tournament_information_cutoff_utc),'',
      changes?'<p class="note">Change since the first published forecast, in percentage points.</p><div class="club-grid">'+delta.map(([c,v])=>'<div class="opp">'+link(c.Club)+'<b>'+(v>0?'+':'')+v.toFixed(2)+' pp</b></div>').join('')+'</div>':
        '<p class="note">Title chances are unchanged since the first published forecast ('+catalog.completed_result_count+' results).</p>');
  }
  function methods() {
    const info=document.querySelector('main.shell .source-details');
    const crestCredit=Object.values(catalog.clubs).some(club=>club.crest) ? 'Club crests from football-data.org. ' : '';
    const provenance=m.forecast_provenance;
    const modelNote=forecasts && provenance?.probability_view==='calibrated_1x2' ?
      '<p>Elo ratings measure relative strength from historical results. Probabilities use the model’s calibration. Expected goals and likely scores use the underlying negative binomial score model.</p>' : '';
    return panel('info','How the forecast works','', '<div class="prose"><h3>Competition</h3><p>'+esc(rows('structure')[0]?.Format || sections.structure.reason)+'</p>'+
      '<h3>Match probabilities</h3><p>'+esc(sections.match_forecasts.reason)+'</p>'+
      modelNote+
      '<h3>Tournament</h3><p>'+esc(sections.progression_probabilities.reason)+'</p>'+
      (tournament?'<p>Each chance is the share of '+Number(N).toLocaleString('en-US')+' simulations in which the club reached that outcome. Displayed percentages are rounded. A displayed 0% does not rule out an event.</p>':'')+
      '<h3>Source and model</h3>'+info.innerHTML+'<p>'+crestCredit+'Ratings use the approved model’s training cutoff.</p></div>');
  }
  function paint() {
    const content = {
      overview:()=>'<div class="split">'+titleRace()+nextGames()+'</div>'+(tournament?matrix(false,8):matrix(true,8)),
      standings:()=>matrix(true), fixtures:schedule,
      predictions:()=>tournament?matrix()+note+history():panel('chart','Predictions','',empty('progression_probabilities','Projections unavailable.'))+action('fixtures','Match forecasts'),
      knockout:bracket, clubs:()=>profile(selected), methodology:methods
    };
    byId('cl-view').innerHTML=content[view]();
    lastTime=[status(),upcoming().length].join();
  }
  function navigate(initial=false) {
    const [page,slug] = location.hash.slice(1).split('/');
    view=Object.hasOwn(tabs,page)?page:Object.hasOwn(aliases,page)?aliases[page]:'overview';
    try {selected=decodeURIComponent(slug||'');} catch {selected='';}
    results=page==='results' || (!upcoming().length && page==='fixtures');
    matchday='';fixturePage=0;
    app.innerHTML=shell();
    app.querySelector('.tabs nav').scrollLeft=0;
    paint();
    app.hidden=false;
    document.body.classList.add('cl-ready');
    const active=app.querySelector('.tabs [aria-current]');
    active.parentNode.scrollLeft=Math.max(0,active.offsetLeft-(active.parentNode.clientWidth-active.offsetWidth)/2);
    if (!initial) {
      byId('cl-view').focus({preventScroll:true});
      window.scrollTo({top:0,behavior:'instant'});
    }
  }
  function search(query='') {
    const normalize=s=>s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'');
    const names=clubs.map(c=>c.Club).filter(n=>normalize(n+' '+(team(n).name||'')).includes(normalize(query)));
    byId('matches').innerHTML=names.map(n=>link(n,true)).join('') || '<p class="note">No matching clubs.</p>';
  }
  function showSearch() {
    search();
    const d=app.querySelector('dialog');
    d.querySelector('input').value='';
    d.showModal();
  }
  app.addEventListener('click',event=>{
    const button=event.target.closest('button');
    const dialog=app.querySelector('dialog');
    if (event.target===dialog || event.target.closest('a') || button?.hasAttribute('data-close')) dialog.close();
    if (!button) return;
    const d=button.dataset;
    if ('search' in d) return showSearch();
    if ('rank' in d) {byId('rank-label').textContent=button.getAttribute('aria-label');return;}
    if ('ci' in d) {
      const t=button.closest('.panel').querySelector('.ci');
      t.hidden=false;t.textContent=button.getAttribute('aria-label');
      const box=button.getBoundingClientRect();
      t.style.top=Math.max(8,Math.min(innerHeight-105,box.bottom+5))+'px';
      clearTimeout(t.timer);
      t.timer=setTimeout(()=>{t.hidden=true;},6500);
      app.querySelectorAll('.heat.active').forEach(x=>x.classList.remove('active'));
      button.classList.add('active');
      return;
    }
    const before=app.querySelector('.scroll')?.scrollLeft || 0;
    let focus;
    if (d.sort) {
      const index=Number(d.index),stand=d.sort==='standings';
      const prev=sort[d.sort]||{index:stand?0:8,dir:stand?1:-1};
      sort[d.sort]={index,dir:index===prev.index?-prev.dir:index===0 || (stand && [1,11].includes(index))?1:-1};
      focus='[data-index="'+index+'"]';
    } else if (d.page) {
      fixturePage+=d.page==='right'?1:-1;
      focus='[data-page="'+d.page+'"]';
    } else if (d.games) {
      results=d.games==='1';matchday='';focus='[data-games="'+d.games+'"]';
    } else return;
    paint();
    const scroller=app.querySelector('.scroll');
    if (scroller) scroller.scrollLeft=before;
    app.querySelector(focus)?.focus({preventScroll:true});
  });
  app.addEventListener('input',e=>{if(e.target.type==='search') search(e.target.value);});
  app.addEventListener('change',e=>{
    if (e.target.id==='md') matchday=e.target.value;
    else if (e.target.id==='path-filter') bracketClub=e.target.value;
    else return;
    paint(); byId(e.target.id)?.focus({preventScroll:true});
  });
  document.addEventListener('keydown',e=>{
    if (e.key==='/' && !/INPUT|SELECT/.test(e.target.tagName) && !e.metaKey && !e.ctrlKey) {
      e.preventDefault();showSearch();
    }
    if (e.key==='Escape') {
      app.querySelector('.switch').open=false;
      app.querySelectorAll('.ci').forEach(t=>{t.hidden=true;});
    }
  });
  document.addEventListener('click',e=>{if(!e.target.closest('.switch')) app.querySelector('.switch').open=false;});
  window.addEventListener('hashchange',()=>navigate());
  navigate(true);
  setInterval(()=>{
    if (lastTime!==[status(),upcoming().length].join()) navigate(true);
  },30000);
})();
