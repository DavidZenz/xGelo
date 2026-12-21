// Run after staging. An optional URL exercises the deployment with the same checks.
const assert = require("node:assert/strict");
const path = require("node:path");
const {pathToFileURL} = require("node:url");
const {chromium} = require("playwright");
const url = process.argv[2] || pathToFileURL(path.resolve(__dirname, "../../docs/competitions/euro-qualifying/index.html")).href;
const snapshot = require("./fixtures.json");

(async () => {
  const browser = await chromium.launch({executablePath: process.env.CHROMIUM || "/usr/bin/chromium"});
  try {
    for (const width of [320, 390, 768, 1280]) {
      const page = await browser.newPage({viewport: {width, height: 900}});
      const errors = [];
      page.on("pageerror", e => errors.push(String(e)));
      await page.goto(url, {waitUntil: "domcontentloaded"});
      const data = JSON.parse(await page.locator("#dashboard-data").textContent());
      assert.deepEqual(data.schedule_preview, snapshot);
      assert.equal(data.metadata.simulation_count, 0);
      assert.equal(data.metadata.forecast_status, "pre_draw");
      for (const name of ["structure","fixtures","match_forecasts","projected_outcomes"])
        assert.equal(data.sections[name].rows.length, 0);
      assert.equal(await page.locator("#dashboard-status").textContent(), "Forecasts off");
      assert.doesNotMatch(await page.locator("body").innerText(), /Awaiting draw|Awaiting official schedule|Live forecast/);
      const group = page.getByRole("combobox", {name:"Group",exact:true});
      const team = page.getByRole("combobox", {name:"Team",exact:true});
      const visible = page.locator("#games .game:visible");
      assert.equal(await group.inputValue(), "L");
      await team.selectOption("Austria");
      assert.equal(await visible.count(), 8);
      assert.equal(await visible.filter({hasText:"Austria vs Moldova"}).locator(".clock").innerText(), "18:00");
      await group.focus();
      await page.keyboard.type("Group A");
      assert.equal(await group.inputValue(), "A");
      assert.equal(await team.inputValue(), "");
      for (const g of Object.keys(snapshot.groups)) {
        await group.selectOption(g);
        assert.equal(await visible.count(), g <= "F" ? 12 : 20);
        assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth), g+" overflow at "+width);
      }
      await group.selectOption("");
      assert.equal(await visible.count(), 192);
      assert.equal(await visible.filter({hasText:"Conditional kickoff"}).count(), 6);
      assert.equal(await visible.filter({hasText:"simultaneously"}).count(), 2);
      await team.selectOption("Romania");
      assert.equal(await visible.count(), 6);
      assert.deepEqual(errors, []);
      console.log(width+"px groups, team filters, kickoffs, disabled forecasts and layout passed");
      await page.close();
    }
    const page = await browser.newPage({javaScriptEnabled:false});
    await page.goto(url, {waitUntil:"domcontentloaded"});
    assert.equal(await page.locator(".game:visible").count(), 192);
    console.log("192 fixtures visible without JavaScript");
  } finally { await browser.close(); }
})().catch(err => {console.error(err); process.exitCode = 1;});
