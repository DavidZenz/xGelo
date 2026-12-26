// Run with Node and Playwright against the published national dashboards.
// DASHBOARD_BROWSER selects chromium (default), webkit or firefox.
// Pass an alternate directory holding the two route folders for local previews.
const playwright=require('playwright');
const engine=process.env.DASHBOARD_BROWSER||'chromium';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const root=process.argv[2]||'docs/competitions';
const routes=['nations-league','euro-qualifying'];
const pattern=/(<script id="dashboard-data" type="application\/json">)(.*?)(<\/script>)/s;
const catalog=/<script type="application\/json" id="national-catalog">(.*?)<\/script>/s;
const html=routes.map(route=>fs.readFileSync(path.join(root,route,'index.html'),'utf8'));
const [nl,eu]=html.map(s=>JSON.parse(s.match(pattern)[2]));
const {teams}=JSON.parse(html[0].match(catalog)[1]);
const ids=Object.keys(teams);
const errors=[];
const pct=(x,d=2)=>(100*x).toFixed(d)+'%';
const app='#national-app';
const view='#national-view';
let browser;

async function open(index,width,change,js=true,now) {
  const page=await browser.newPage({viewport:{width,height:900},javaScriptEnabled:js,timezoneId:'America/New_York'});
  page.setDefaultTimeout(5000);
  page.on('pageerror',e=>errors.push(String(e)));
  const p=structuredClone([nl,eu][index]);
  if (change) change(p);
  const body=change?html[index].replace(pattern,(_,start,old,end)=>start+JSON.stringify(p).replaceAll('<','\\u003c')+end):html[index];
  await page.route('**/*',r=>r.request().resourceType()==='document'?r.fulfill({contentType:'text/html',body}):r.abort());
  await page.clock.setFixedTime(new Date(now||p.metadata.generated_at_utc));
  await page.goto('http://localhost/competitions/'+routes[index]+'/');
  if (js) await page.locator(app).waitFor();
  return page;
}
async function go(page,hash) {
  await page.evaluate(async hash=>{
    if (location.hash==='#'+hash) return;
    await new Promise(resolve=>{
      window.addEventListener('hashchange',()=>resolve(),{once:true});
      location.hash=hash;
    });
  },hash);
  assert.equal(await page.locator(app+' .tabs [aria-current]').count(),1,hash);
  assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=document.documentElement.clientWidth),
    'Overflow on '+hash+' at '+page.viewportSize().width);
}
async function shared(index,width) {
  const page=await open(index,width);
  const current=page.locator(app+' .switch [aria-current]');
  assert.equal(await current.getAttribute('href'),'../'+routes[index]+'/');
  await page.locator(app+' .switch summary').click();
  assert.equal(await page.locator(app+' .switch a:visible').count(),3);
  assert.ok(await page.locator(app+' .switch a').evaluateAll(as=>as.every(a=>{
    const b=a.getBoundingClientRect();return b.height>=44 && b.left>=0 && b.right<=innerWidth;
  })));
  await page.keyboard.press('Escape');
  await page.keyboard.press('/');
  await page.locator('dialog input').fill('turkiye');
  assert.equal(await page.locator('#matches a').count(),1);
  await page.keyboard.press('Enter');
  await page.locator(view+' .profile').waitFor();
  assert.equal(await page.locator(view+' .profile h2').innerText(),'Türkiye');
  const tabs=index?['overview','groups','fixtures','matchdays','paths','teams','methodology']:
    ['overview','standings','fixtures','results','predictions','predictions/movement','predictions/priority','knockout','teams','methodology'];
  for (const tab of tabs) {
    await go(page,tab);
    assert.ok((await page.locator(view).innerText()).length>40,tab);
    if (!index) assert.match(await page.locator(app+' .precision').innerText(),/95%.*Monte Carlo.*0.98.*sampling.*model uncertainty/);
    if (index) {
      assert.equal(await page.locator(app+' .status').textContent(),'Forecasts off');
      assert.equal(await page.locator(app+' .heat,'+app+' .odds').count(),0);
    }
    if (tab==='teams') {
      assert.equal(await page.locator(view+' .club-grid .club').count(),54);
      assert.ok(await page.locator(view+' img').evaluateAll(imgs=>imgs.every(x=>x.complete && x.naturalWidth>0)));
    }
  }
  await go(page,'overview');
  const first=await page.locator('.next .match').first().innerText();
  await page.getByRole('button',{name:'Next matches'}).click();
  assert.notEqual(await page.locator('.next .match').first().innerText(),first);
  await page.getByRole('button',{name:'Previous matches'}).click();
  assert.equal(await page.locator('.next .match').first().innerText(),first);
  await page.close();
}
async function euro() {
  const page=await open(1,1280);
  const {groups,fixtures}=eu.schedule_preview;
  assert.equal(await page.locator('#group').inputValue(),'L');
  await page.getByRole('button',{name:'Previous group'}).click();
  assert.equal(await page.locator('#group').inputValue(),'K');
  await page.locator('#matchday').selectOption('2');
  const count=()=>page.locator('#games .game:visible').count();
  assert.equal(await count(),2);
  await page.getByRole('button',{name:'Reset filters'}).click();
  assert.equal(await count(),192);
  const rows=await page.locator('#games .game').evaluateAll(list=>list.map(r=>[
    r.dataset.group,r.querySelector('time').dateTime,r.querySelector('strong').textContent,
    r.querySelector('.clock').textContent,r.querySelector('.note')?.textContent||null]));
  assert.deepEqual(rows,fixtures.map(f=>[f.group,f.date,f.home+' vs '+f.away,f.display_kickoff,f.note]));
  for (const md of new Set(fixtures.map(x=>x.matchday))) {
    await go(page,'fixtures/MD'+md);
    assert.equal(await count(),fixtures.filter(f=>f.matchday===md).length);
  }
  await go(page,'paths');
  const slots=Object.values(groups).flat().filter(t=>t.startsWith('QF'));
  for (const t of slots) {
    const link=page.locator('.routes a[href="#fixtures/'+encodeURIComponent(t)+'"]');
    assert.equal(await link.count(),1);
    await link.click();
    await page.locator('#team').waitFor();
    assert.equal(await page.locator('#team').inputValue(),t);
    assert.equal(await count(),fixtures.filter(f=>[f.home,f.away].includes(t)).length);
    await go(page,'paths');
  }
  for (const id of ids) {
    await go(page,'teams/'+id);
    const t=teams[id];
    const slotsForTeam=t.draw?slots.filter(slot=>slot.includes(t.draw)):[t.euro||t.name];
    const want=fixtures.filter(f=>slotsForTeam.includes(f.home)||slotsForTeam.includes(f.away));
    const actual=await page.locator(view+' .match strong').allTextContents();
    assert.deepEqual(actual.sort(),want.map(f=>f.display_kickoff).sort(),id);
    assert.equal(await page.locator(view+' .games').count(),t.draw?2:1);
  }
  await page.close();
  console.log('EURO verified all 192 printed times, notes, matchdays, eight conditional places and 54 profiles.');
}
async function nations() {
  const page=await open(0,1280);
  const runners=await page.locator(app+' .runner').evaluateAll(rows=>rows.map(r=>[r.dataset.team,r.querySelector('strong').textContent]));
  const leaders=nl.progression_probabilities.filter(r=>r.p_champion>0).sort((a,b)=>b.p_champion-a.p_champion);
  assert.deepEqual(runners,leaders.map(r=>[r.team_id,pct(r.p_champion)]));
  await go(page,'fixtures');
  assert.equal(await page.locator(view+' .match').count(),24);
  for (const f of nl.nl_stage_forecasts) {
    const card=page.locator(view+' [data-fixture="'+f.source_fixture_id+'"]');
    assert.deepEqual(await card.locator('.odds b').allTextContents(),[f.p_home,f.p_draw,f.p_away].map(n=>pct(n,1)));
    assert.equal(await card.locator('.xg b').innerText(),f.expected_home_goals.toFixed(2)+' – '+f.expected_away_goals.toFixed(2));
    assert.equal(await card.locator('.pair strong').innerText(),f.scheduled_at_utc.slice(11,16));
    if (f.leg_number===2) assert.match(await card.locator('details').textContent(),/excludes the first-leg score/);
  }
  await page.selectOption('[data-field=stage]','league_a_quarter_final');
  assert.equal(await page.locator(view+' .match').count(),8);
  await page.selectOption('[data-field=team]','team_esp');
  assert.equal(await page.locator(view+' .match').count(),2);
  await page.selectOption('[data-field=date]','2027-03-25');
  assert.equal(await page.locator(view+' .match').count(),1);
  await go(page,'results');
  const scores=await page.locator(view+' .match').evaluateAll(cards=>Object.fromEntries(cards.map(c=>[c.dataset.fixture,c.querySelector('.pair strong').textContent])));
  assert.deepEqual(scores,Object.fromEntries(nl.sections.results.rows.map(f=>[f.fixture_id,f.final_home_goals+' – '+f.final_away_goals])));
  assert.equal(await page.locator(view+' .odds').count(),0);
  await go(page,'standings');
  const ranks=await page.locator(view+' tbody tr').evaluateAll(rows=>Object.fromEntries(rows.map(r=>[r.dataset.team,[+r.cells[0].textContent,+r.cells[2].textContent]])));
  assert.deepEqual(ranks,Object.fromEntries(nl.current_standings.map(s=>[s.team_id,[s.group_position,s.points]])));
  await page.selectOption('[data-field=league]','D');
  assert.equal(await page.locator(view+' .standings tbody tr').count(),6);
  await go(page,'knockout');
  assert.equal(await page.locator('.path.series').count(),12);
  assert.equal(await page.locator('.series .legs>div').count(),24);
  assert.equal(await page.locator('.path:not(.series)').count(),4);
  const tree=page.locator('.nl-bracket');
  assert.equal(await tree.locator('.nl-node').count(),8);
  assert.deepEqual(await tree.locator('.nl-feeder').allTextContents(),[
    'Winner · NED / POR','Winner · ESP / FRA','Winner · BEL / GER','Winner · NOR / ENG',
    'Winner of semi-final A','Winner of semi-final B','Loser of semi-final A','Loser of semi-final B'
  ]);
  const bracket=['ned','por','esp','fra','bel','deu','nor','eng'].map(c=>'team_'+c);
  assert.deepEqual(await tree.locator('[data-trace]').evaluateAll(xs=>xs.map(x=>x.dataset.trace)),bracket);
  for (const [i,id] of bracket.entries()) {
    const p=nl.progression_probabilities.find(r=>r.team_id===id);
    const button=tree.locator('[data-trace='+id+']');
    assert.equal(await button.locator('b').textContent(),pct(p.p_semi_final));
    await button.focus();
    await page.keyboard.press('Enter');
    assert.equal(await button.getAttribute('aria-pressed'),'true');
    assert.equal(await page.locator('[data-field=team]').inputValue(),id);
    assert.deepEqual(await tree.locator('.nl-node.highlight').evaluateAll(nodes=>
      nodes.map(n=>[...document.querySelectorAll('.nl-node')].indexOf(n))),[Math.floor(i/2),i<4?4:5,6]);
    assert.deepEqual(await page.locator('.nl-progression b').allTextContents(),
      ['p_semi_final','p_final','p_champion','p_third_place'].map(k=>pct(p[k])));
  }
  await page.locator('[data-reset]').click();
  assert.equal(await tree.locator('.selected').count(),0);
  await page.selectOption('[data-field=team]','team_bih');
  assert.equal(await tree.count(),0);
  await page.selectOption('[data-field=team]','team_bel');
  assert.equal(await page.locator('.path.series').count(),1);
  await go(page,'predictions');
  await page.locator('[data-sort=p_champion]').click();
  assert.equal(await page.locator('th[aria-sort]').getAttribute('aria-sort'),'ascending');
  await page.locator('[data-query]').fill('Spain');
  assert.equal(await page.locator('.predictions tbody tr').count(),1);
  await page.locator('[data-metric=p_champion]').click();
  assert.match(await page.locator('.ci').innerText(),/Spain.*25.01%.*95%/);
  await page.keyboard.press('Escape');
  assert.equal(await page.locator('.ci').count(),0);
  await page.locator('[data-reset]').click();
  for (const route of ['predictions','predictions/movement','predictions/priority']) {
    await go(page,route);
    const cells=await page.locator(view+' .heat').evaluateAll(nodes=>nodes.map(c=>[c.closest('tr').dataset.team,c.dataset.metric,c.textContent,c.dataset.ci]));
    const priority=route.endsWith('priority');
    const data=priority?nl.euro_safety_net.rows:nl.progression_probabilities;
    assert.equal(cells.length,route==='predictions'?16*5:54*(priority?2:7));
    for (const [id,key,text,ci] of cells) {
      const row=data.find(t=>t.team_id===id);
      assert.equal(text,pct(row[key]),id+key);
      if (!priority) {
        const interval=nl.monte_carlo_intervals.find(i=>i.team_id===id&&i.metric===key);
        assert.ok(ci.endsWith(pct(interval.mc_lower_95)+' to '+pct(interval.mc_upper_95)));
      }
    }
  }
  for (const id of ids) {
    await go(page,'teams/'+id);
    assert.equal(await page.locator(view+' .profile h2').innerText(),teams[id].name);
    const row=nl.progression_probabilities.find(r=>r.team_id===id);
    const values=await page.locator(view+' .chance b').allTextContents();
    assert.equal(values.length,row.league==='A'?12:7);
    assert.deepEqual(await page.locator(view+' .finish b').allTextContents(),
      nl.sections.projected_outcomes.rows.filter(r=>r.team_id===id).sort((a,b)=>a.rank-b.rank).map(r=>pct(r.probability)));
  }
  await page.close();
  console.log('Nations League verified 24 legs, 156 scores, 12 ties, all standings, probabilities, intervals, ranks and profiles.');
}
async function availability() {
  const first=nl.nl_stage_forecasts[0];
  const kickoff=Date.parse(first.scheduled_at_utc);
  const p=await open(0,390,d=>{d.metadata.last_refresh_at_utc=new Date(kickoff-60000).toISOString();},true,kickoff-5000);
  await go(p,'fixtures');
  const card=p.locator(view+' [data-fixture="'+first.source_fixture_id+'"]');
  assert.equal(await card.locator('.odds').count(),1);
  await p.clock.setFixedTime(new Date(kickoff));
  await p.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
  assert.equal(await card.locator('.odds').count(),0);
  assert.match(await card.innerText(),/Result awaiting confirmation/);
  await p.close();
  const stale=await open(0,390,null,true,Date.parse(nl.metadata.last_refresh_at_utc)+49*3600*1000);
  assert.equal(await stale.locator(app+' .status').textContent(),'Stale snapshot');
  assert.equal(await stale.locator(app+' .odds').count(),0);
  await stale.close();
  const mismatch=await open(0,390,d=>{
    d.nl_stage_forecasts[0].home_team_id='unknown';
    d.nl_stage_forecasts[1].forecast_status='suppressed';
    d.nl_stage_forecasts.push({...d.nl_stage_forecasts[2]});
    d.metadata.monte_carlo_precision.sufficient=false;
  });
  assert.equal(await mismatch.locator(view+' .runner').count(),0);
  await go(mismatch,'fixtures');
  assert.equal(await mismatch.locator(view+' .odds').count(),21);
  await mismatch.close();
  const disabled=await open(0,390,d=>{d.metadata.forecast_status='suppressed';});
  for (const hash of ['overview','fixtures','predictions','predictions/priority','knockout','teams/team_esp']) {
    await go(disabled,hash);
    assert.equal(await disabled.locator(view+' .heat,'+view+' .runner,'+view+' .odds,'+view+' .chance,'+view+' .contender b').count(),0);
  }
  await disabled.close();
  for (const change of [
    d=>{d.tournament_tree.find(r=>r.source_fixture_id===2050900).source_fixture_id=1234;},
    d=>{d.tournament_tree.find(r=>r.source_fixture_id===2050897).home_team_id='team_por';},
    d=>{d.tournament_tree.push(d.tournament_tree.find(r=>r.source_fixture_id===2050901));}
  ]) {
    const incomplete=await open(0,320,change);
    await go(incomplete,'knockout');
    assert.equal(await incomplete.locator('.nl-bracket').count(),0);
    assert.match(await incomplete.locator(view).innerText(),/Bracket pending verification/);
    await incomplete.close();
  }
  const legs=await open(0,390,d=>{
    d.metadata.monte_carlo_precision.sufficient=false;
    for (const f of d.tournament_tree.filter(r=>[2050900,2050897].includes(r.source_fixture_id))) {
      Object.assign(f,{stage_status:'completed',final_home_goals:1,final_away_goals:0});
      if (f.leg_number===2) Object.assign(f,{penalty_shootout_home_goals:5,penalty_shootout_away_goals:3});
    }
  });
  await go(legs,'knockout');
  await legs.locator('[data-trace=team_esp]').click();
  assert.equal(await legs.locator('.nl-feeder').nth(1).textContent(),'France');
  assert.equal(await legs.locator('.nl-node.highlight').count(),1);
  assert.equal(await legs.locator('.nl-progression').count(),0);
  assert.doesNotMatch(await legs.locator('.nl-bracket').innerText(),/%/);
  await legs.close();
  // Completed quarter-finals feed the fixed draw in slot order even when
  // the single-leg semi-final names the other side as host. A shootout
  // loser takes the bronze route, never the projected modal pairing.
  const medals=await open(0,390,d=>{
    d.metadata.monte_carlo_precision.sufficient=false;
    for (const f of d.tournament_tree.filter(r=>r.stage_id==='league_a_quarter_final'))
      Object.assign(f,{stage_status:'completed',final_home_goals:f.leg_number===1?2:0,final_away_goals:0});
    const semis=d.tournament_tree.filter(f=>f.stage_id==='league_a_semi_final');
    const result={stage_status:'completed',source_artifact_id:'test-fixture',suppression_reason:null,
      scheduled_at_utc:'2027-06-09T19:00:00Z',final_home_goals:1,final_away_goals:1};
    Object.assign(semis[0],result,{home_team_id:'team_esp',away_team_id:'team_ned',source_fixture_id:991,
      penalty_shootout_home_goals:4,penalty_shootout_away_goals:5});
    Object.assign(semis[1],result,{home_team_id:'team_bel',away_team_id:'team_nor',source_fixture_id:992,
      final_away_goals:2});
    d.tournament_tree.reverse();
  });
  await go(medals,'knockout');
  assert.deepEqual(await medals.locator('.nl-feeder').allTextContents(),[
    'Netherlands','Spain','Belgium','Norway','Netherlands','Norway','Spain','Belgium'
  ]);
  for (const [id,caption] of [['team_esp','Third place'],['team_bel','Third place'],['team_ned','Final'],['team_nor','Final']]) {
    await medals.locator('[data-trace='+id+']').click();
    assert.equal(await medals.locator('.nl-node.highlight').count(),3);
    assert.equal((await medals.locator('.nl-round:last-child .nl-node.highlight .nl-caption').textContent()).trim(),caption);
  }
  await medals.close();
  const fallback=await open(0,390,null,false);
  assert.equal(await fallback.locator('#groups .nl-group-card:visible').count(),14);
  await fallback.close();
  const euroFallback=await open(1,390,null,false);
  assert.equal(await euroFallback.locator('#games .game:visible').count(),192);
  await euroFallback.close();
  console.log('Kickoff, stale, suppression, precision, ambiguous forecasts and static fallbacks passed.');
}
(async()=>{
  assert.ok(['chromium','webkit','firefox'].includes(engine));
  browser=await playwright[engine].launch(engine==='chromium'?{executablePath:process.env.CHROMIUM_PATH||process.env.CHROMIUM}:{});
  try {
    assert.equal(ids.length,54);
    for (const width of [1440,768,390,320]) {
      for (const index of [0,1]) await shared(index,width);
      console.log(width+'px navigation, search, flags, tab layouts and controls passed.');
    }
    await euro();
    await nations();
    await availability();
    assert.deepEqual(errors,[]);
  } finally {await browser.close();}
})().catch(err=>{console.error(err);process.exitCode=1;});
