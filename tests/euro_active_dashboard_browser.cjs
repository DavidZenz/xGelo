// Pass a private, fully validated qualifying route. The published preview is
// separately tested by national_dashboard_browser.cjs. No network requests.
const fs=require('node:fs');
const path=require('node:path');
const assert=require('node:assert/strict');
const playwright=require('playwright');
const engine=process.env.DASHBOARD_BROWSER||'chromium';
const file=path.join(process.argv[2]||'docs/competitions/euro-qualifying','index.html');
const html=fs.readFileSync(file,'utf8');
const pattern=/(<script id="dashboard-data" type="application\/json">)(.*?)(<\/script>)/s;
const source=JSON.parse(html.match(pattern)[2]);
const rows=k=>source.sections[k].rows;
const ids=rows('standings').map(r=>r.team_id);
const errors=[];
const view='#national-view';
const root='#national-app';
const last=Date.parse(source.metadata.last_refresh_at_utc);
const next=rows('fixtures').filter(f=>f.source_status==='UPCOMING');
const completed=192-next.length;
const pct=(x,d)=>100*x>0&&100*x<10**(-d)?'<'+10**(-d)+'%':(x*100).toFixed(d)+'%';
let browser;

async function open(width,change=null,js=true,now=last) {
  const page=await browser.newPage({viewport:{width,height:900},timezoneId:'America/New_York',javaScriptEnabled:js});
  page.setDefaultTimeout(6000);
  page.on('pageerror',err=>errors.push(String(err)));
  const p=structuredClone(source);
  if(change) change(p);
  const body=change?html.replace(pattern,(_,start,old,end)=>start+JSON.stringify(p).replaceAll('<','\\u003c')+end):html;
  await page.route('**/*',r=>r.request().resourceType()==='document'?r.fulfill({contentType:'text/html',body}):r.abort());
  await page.clock.setFixedTime(new Date(now));
  await page.goto('https://localhost/competitions/euro-qualifying/');
  if(js) await page.locator(root).waitFor();
  return page;
}
async function go(p,hash) {
  await p.evaluate(async hash=>{
    if(location.hash==='#'+hash) return;
    await new Promise(resolve=>{window.addEventListener('hashchange',()=>resolve(),{once:true});location.hash=hash;});
  },hash);
  assert.equal(await p.locator(root+' .tabs [aria-current]').count(),1);
  assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=document.documentElement.clientWidth),
    hash+' overflows at '+p.viewportSize().width);
}
async function layout(width) {
  const p=await open(width);
  assert.equal(await p.locator(root+' .status').textContent(),'Live forecast');
  assert.equal(await p.locator(view+' .euro-overview .heat').count(),18);
  assert.ok(await p.locator('.euro-overview .scroll').evaluate(el=>el.scrollWidth<=el.clientWidth+1));
  assert.equal(await p.locator(view+' .match').count(),3);
  await p.locator('[data-step="1"]').click();
  assert.match(await p.locator('.match-date').innerText(),/4–6/);
  await go(p,'groups');
  assert.equal(await p.locator(view+' .euro-standings').count(),12);
  assert.equal(await p.locator(view+' .heat').count(),162);
  await p.selectOption('[data-field=group]','A');
  assert.equal(await p.locator(view+' .euro-standings').count(),1);
  await go(p,'predictions');
  assert.equal(await p.locator(view+' .heat').count(),378);
  await p.locator('[data-sort=direct]').click();
  assert.equal(await p.locator('[aria-sort=descending]').innerText(),'Direct ↓');
  await p.locator('[data-sort=direct]').click();
  assert.equal(await p.locator('[aria-sort=ascending]').innerText(),'Direct ↑');
  await p.selectOption('[data-field=group]','L');
  assert.equal(await p.locator(view+' tbody tr').count(),5);
  await p.locator('[data-reset]').click();
  assert.equal(await p.locator(view+' tbody tr').count(),54);
  await go(p,'fixtures');
  assert.equal(await p.locator(view+' .odds').count(),next.length);
  await go(p,'results');
  assert.equal(await p.locator(view+' .match').count(),completed);
  assert.equal(await p.locator(view+' .odds').count(),0);
  await go(p,'teams');
  assert.equal(await p.locator(view+' .club').count(),54);
  await p.keyboard.press('/');
  await p.locator('dialog input').fill('Netherlands');
  await p.keyboard.press('Enter');
  await p.locator(view+' .profile').waitFor();
  assert.match(await p.locator(view+' h2').first().textContent(),/Netherlands/);
  await go(p,'methodology');
  assert.ok(await p.locator(view+' details').count()>=3);
  await p.close();
  console.log(width+'px layout, routes, paging, sorting, filters and keyboard search passed');
}
async function values() {
  const p=await open(1440);
  await go(p,'fixtures');
  const rendered=await p.locator('.match').evaluateAll(nodes=>Object.fromEntries(nodes.map(el=>[el.dataset.fixture,
    [el.querySelector('strong').innerText,...Array.from(el.querySelectorAll('.odds b'),b=>b.textContent)]])));
  for(const f of next) {
    const prediction=rows('match_forecasts').find(r=>r.fixture_id===f.fixture_id);
    assert.deepEqual(rendered[f.fixture_id],[f.confirmed_kickoff_at_utc.slice(11,16),
      ...[prediction.p_home,prediction.p_draw,prediction.p_away].map(x=>pct(Number(x),1))]);
  }
  await go(p,'predictions');
  const data=await p.locator(view+' [data-team]').evaluateAll(nodes=>Object.fromEntries(nodes.map(el=>[el.dataset.team,
    Object.fromEntries([...el.querySelectorAll('[data-route]')].map(cell=>[cell.dataset.route,cell.textContent]))])));
  for(const row of rows('progression_probabilities'))
    assert.equal(data[row.team_id][row.path_id],pct(Number(row.probability),2));
  for (const id of ids) {
    await go(p,'teams/'+id);
    const chances=await p.locator(view+' .chance b').allTextContents();
    const ranks=rows('projected_outcomes').filter(x=>x.team_id===id).sort((a,b)=>a.rank-b.rank);
    assert.deepEqual(chances.slice(6),ranks.map(r=>pct(Number(r.probability),2)));
    assert.equal(await p.locator(view+' .match').count(),2*(ranks.length-1));
  }
  await p.close();
  console.log('Verified every 90-minute probability, team route and group position');
}
async function unavailable() {
  for (const change of [x=>x.metadata.production_eligible=false,x=>x.metadata.forecast_status='suppressed',
    x=>x.metadata.simulation_count=100,x=>x.sections.progression_probabilities.rows.pop(),
    x=>x.sections.match_forecasts.rows[0].parent_state_manifest_sha256='bad',
    x=>x.sections.match_forecasts.rows.push(x.sections.match_forecasts.rows[0]),
    x=>x.sections.projected_outcomes.rows[0].probability='',
    x=>x.metadata.last_refresh_at_utc=new Date(last-49*3600000).toISOString()]) {
    const p=await open(390,change);
    assert.equal(await p.locator(root+' .status').textContent(),'Forecasts off');
    for (const hash of ['overview','groups','fixtures','predictions','teams/team_ned']) {
      await go(p,hash);
      assert.equal(await p.locator(view+' .odds,'+view+' .heat,'+view+' .chance').count(),0);
    }
    await p.close();
  }
  if(next.length) {
    const p=await open(390,x=>{
      const row=x.sections.fixtures.rows.find(f=>f.source_status==='UPCOMING');
      row.scheduled_at_utc=row.confirmed_kickoff_at_utc=new Date(last+1000).toISOString();
    });
    await p.clock.setFixedTime(new Date(last+1001));
    await p.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
    assert.equal(await p.locator(root+' .status').textContent(),'Forecasts off');
    assert.equal(await p.locator(view+' .heat').count(),0);
    await p.close();
  }
  const fallback=await open(390,null,false);
  assert.equal(await fallback.locator('#fixtures li').count(),192);
  assert.equal(await fallback.locator('.odds,.heat').count(),0);
  await fallback.close();
  console.log('Stale, corrupt, partial, suppressed, kickoff and no-script tests passed');
}
(async()=>{
  assert.equal(source.metadata.production_eligible,true,'Pass the verified test route, not a pending public schedule');
  browser=await playwright[engine].launch(engine==='chromium'?{executablePath:process.env.CHROMIUM_PATH||process.env.CHROMIUM}:{});
  try {
    for(const width of [1440,768,390,320]) await layout(width);
    await values();
    await unavailable();
    assert.deepEqual(errors,[]);
  } finally {await browser.close();}
})().catch(err=>{console.error(err);process.exitCode=1;});
