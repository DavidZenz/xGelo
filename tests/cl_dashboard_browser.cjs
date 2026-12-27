// Run with Node and Playwright against a released league-phase dashboard.
const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const source = fs.readFileSync(process.argv[2] || 'docs/competitions/champions-league/index.html', 'utf8');
const pattern = /(<script type="application\/json" id="dashboard-payload">)(.*?)(<\/script>)/s;
const p = JSON.parse(source.match(pattern)[2]);
const catalog = JSON.parse(source.match(/<script type="application\/json" id="cl-catalog">(.*?)<\/script>/s)[1]);
const withCrests = Object.values(catalog.clubs).filter(club=>club.crest).length;
const sections = p.sections;
const generated = Date.parse(p.metadata.generated_at_utc);
const clubs = sections.standings.rows;
const forecast = sections.progression_probabilities.rows;
const errors = [];
assert.equal(clubs.length, 36);
assert.equal(forecast.length, 288);
assert.ok(sections.match_forecasts.rows.length > 0);

async function run(browser) {
  async function open(width, pageData=p, now=generated, js=true) {
    const page = await browser.newPage({ viewport: {width, height:840}, javaScriptEnabled:js });
    page.on('pageerror', e => errors.push(e.message));
    page.setDefaultTimeout(5000);
    await page.route('**/*', route => route.request().resourceType() === 'document'
      ? route.fulfill({ contentType:'text/html', body:source.replace(pattern,
          (_,start,original,end)=>start+JSON.stringify(pageData).replaceAll('<','\\u003c')+end) })
      : route.abort());
    await page.clock.setFixedTime(new Date(now));
    await page.goto('http://localhost/competitions/champions-league/');
    if (js) await page.locator('#cl-app').waitFor();
    return page;
  }
  for (const width of [1440,768,390,320]) {
    const page = await open(width);
    const root = page.locator('#cl-app');
    const view = root.locator('main');
    const exact = name=>({name,exact:true});
    const tab = async (label, selector) => {
      await root.getByRole('link',exact(label)).click();
      await view.locator(selector).first().waitFor();
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth), true, label);
    };
    assert.equal(await view.locator('.runner').count(),8);
    const fav = await view.locator('.runner').first().innerText();
    const best = Math.max(...sections.projected_outcomes.rows.map(r=>parseFloat(r.Chance)));
    assert.ok(fav.includes(best+'%'));
    if (sections.fixtures.rows.length>3) {
      const first=await view.locator('.pair').first().innerText();
      await view.locator('[data-page=right]').click();
      assert.notEqual(await view.locator('.pair').first().innerText(),first);
    }
    await tab('Standings','.standings');
    assert.equal(await view.locator('.cut').count(),2);
    assert.equal(await view.locator('tbody tr').count(),36);
    await view.getByRole('button',exact('Avg. finish')).click();
    const means = (await view.locator('tbody td:nth-child(12)').allTextContents()).map(Number);
    assert.equal(means.length,36);
    assert.ok(means.every((n,i)=>n>=1 && n<=36 && (!i || n>=means[i-1])));
    await tab('Fixtures','.games');
    assert.equal(await view.locator('.odds').count(),sections.match_forecasts.rows.length);
    await view.getByRole('button',exact('Results')).click();
    assert.equal(await view.locator('.match').count(),sections.results.rows.length);
    const md=sections.results.rows[0].Matchday;
    await view.locator('#md').selectOption(String(md));
    assert.equal(await view.locator('.match').count(),sections.results.rows.filter(r=>r.Matchday===md).length);
    await tab('Predictions','table.predictions');
    const cells = await view.locator('.heat').evaluateAll(nodes=>nodes.map(node=>node.getAttribute('aria-label')));
    assert.equal(cells.length,288);
    for(const r of forecast) assert.ok(cells.includes(r.Club+' · '+r.Outcome+' '+r.Chance+' · 95% sampling interval '+r['95% sampling interval']));
    await view.locator('.heat').first().click();
    assert.equal(await view.locator('.ci').innerText(), cells[0]);
    await view.getByRole('button',exact('Top 8')).click();
    assert.equal(await view.locator('th[aria-sort]').getAttribute('aria-sort'),'descending');
    await tab('Knockout','.bracket');
    assert.equal(await view.locator('.tie').count(),23);
    const finalist=sections.knockout_paths.rows.find(r=>r.Round==='Final')['Club A'];
    await view.locator('#path-filter').selectOption(finalist);
    assert.equal(await view.locator('.highlight').count(),sections.knockout_paths.rows.filter(r=>[r['Club A'],r['Club B']].includes(finalist)).length);
    await tab('Clubs','.club-grid');
    assert.equal(await view.locator('.club').count(),36);
    assert.equal(await view.locator('.club > img.crest').count(),withCrests);
    assert.equal(await view.locator('.club > svg.ico[aria-hidden="true"]').count(),36-withCrests);
    assert.equal(await view.locator('img').evaluateAll(nodes=>nodes.filter(n=>!n.naturalWidth).length),0);
    await page.keyboard.press('/');
    await page.getByRole('searchbox').fill(finalist);
    await root.getByRole('dialog').getByRole('link',exact(finalist)).click();
    await view.locator('.profile').waitFor();
    assert.ok((await view.locator('.profile').innerText()).includes(finalist));
    await view.locator('[data-rank]').first().click();
    assert.match(await view.locator('#rank-label').innerText(),/Position 1/);
    if(width===1440) {
      for (const {Club} of clubs) {
        await page.goto('http://localhost/competitions/champions-league/#clubs/'+encodeURIComponent(Club));
        await view.locator('.profile h2').getByText(Club,{exact:true}).or(view.getByRole('heading',exact(Club))).first().waitFor();
        const ranks=await view.locator('[data-rank]').evaluateAll(nodes=>nodes.map(n=>n.getAttribute('aria-label')));
        assert.equal(ranks.length,36);
        for (const row of sections.rank_distributions.rows.filter(r=>r.Club===Club))
          assert.equal(ranks[row.Position-1],'Position '+row.Position+' · '+row.Chance);
        assert.equal(await view.locator('.breakdown p').count(),8);
        assert.match(await view.locator('.profile').innerText(),/Elo at/);
      }
    }
    await tab('Methodology','.prose');
    assert.equal((await view.innerText()).includes('Club crests from football-data.org.'),withCrests>0);
    assert.ok((await view.textContent()).includes(p.metadata.model_release_id));
    await page.close();
    console.log('Passed navigation, charts and data checks at '+width+'px');
  }
  const disabled = structuredClone(p);
  disabled.metadata.production_eligible=false;
  disabled.metadata.tournament_status='unavailable';
  disabled.metadata.forecast_status='unavailable';
  const off = await open(390,disabled);
  assert.equal(await off.locator('#cl-app .runner, #cl-app .odds, #cl-app .heat').count(),0);
  assert.match(await off.locator('#cl-app .status').innerText(),/results only/i);
  await off.close();
  const stale = await open(390,p,generated+72*3600000);
  assert.match(await stale.locator('#cl-app .status').innerText(),/stale/i);
  await stale.locator('#current-freshness-notice').waitFor();
  await stale.close();
  const atKickoff=Date.parse(sections.fixtures.rows[0]['Kickoff (UTC)']);
  const kicked = await open(390,p,atKickoff);
  await kicked.locator('#cl-app').getByRole('link', {name:'Fixtures',exact:true}).click();
  await kicked.locator('#md').waitFor();
  assert.equal(await kicked.locator('#cl-app .odds').count(), sections.match_forecasts.rows.filter(f=>Date.parse(f['Kickoff (UTC)'])>atKickoff).length);
  await kicked.locator('#cl-app [data-games="1"]').click();
  assert.ok(await kicked.locator('#cl-app .past-kickoff-archive').count());
  await kicked.close();
  const basic = await open(390,p,generated,false);
  assert.equal(await basic.locator('#projected_outcomes tbody tr').count(),36);
  await basic.close();
  assert.deepEqual(errors,[]);
  console.log('Passed disabled, stale, kickoff, and non-JavaScript checks');
}
(async()=>{
  const browser = await chromium.launch({executablePath:process.env.CHROMIUM_PATH});
  try { await run(browser); } finally { await browser.close(); }
})().catch(err=>{console.error(err);process.exitCode=1;});
