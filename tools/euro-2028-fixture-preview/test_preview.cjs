// Run with Node and Playwright installed; CHROMIUM can override the local executable.
const assert=require("node:assert/strict");
const path=require("node:path");
const {pathToFileURL}=require("node:url");
const {chromium}=require("playwright");
const url=pathToFileURL(path.join(__dirname,"preview.html")).href;
(async()=>{
 const browser=await chromium.launch({executablePath:process.env.CHROMIUM||"/usr/bin/chromium",args:["--no-sandbox"]});
 try {
  for(const width of [320,390,768,1280]){
   const page=await browser.newPage({viewport:{width,height:900},offline:true});
   const errors=[], external=[];
   page.on("pageerror",e=>errors.push(String(e)));
   page.on("request",r=>{if(r.url()!==url)external.push(r.url())});
   await page.goto(url);
   const count=()=>page.locator("#games .game").count();
   const fit=()=>page.evaluate(()=>document.documentElement.scrollWidth<=document.documentElement.clientWidth);
   assert.equal(await page.locator("#group").inputValue(),"L");
   assert.equal(await count(),20);
   assert.equal(await page.getByText("Forecasts off",{exact:true}).isVisible(),true);
   assert.equal(await page.getByLabel("Group",{exact:true}).count(),1);
   await page.getByLabel("Team",{exact:true}).selectOption("Austria");
   assert.equal(await count(),8);
   assert.match(await page.getByRole("status").textContent(),/8 fixtures · Austria/);
   assert.match(await page.getByText("Kosovo vs Austria").locator("..").innerText(),/2027-03-26.*\n.*Kosovo vs Austria.*\n.*20:45/);
   const m=await page.getByText("Austria vs Moldova").locator("..").innerText();
   for(const s of ["2027-03-29","20:45","18:00","UEFA approved"])assert.ok(m.includes(s));
   assert.ok(await fit(),"Group L overflows at "+width);
   await page.locator("#group").focus();
   await page.keyboard.type("Group A");
   assert.equal(await page.locator("#group").inputValue(),"A");
   assert.equal(await page.locator("#team").inputValue(),"");
   assert.equal(await count(),12);
   assert.match(await page.locator("#members").textContent(),/QF1-WIN ESP\/FRA/);
   let total=0;
   for(const g of "ABCDEFGHIJKL"){
    await page.locator("#group").selectOption(g);
    const n=await count();
    assert.equal(n,g<="F"?12:20,g);
    total+=n;
    assert.ok(await fit(),g+" overflows at "+width);
   }
   assert.equal(total,192);
   await page.locator("#group").selectOption("E");
   assert.match(await page.getByText("Romania vs Belarus",{exact:true}).locator("..").innerText(),/20:45\/18:00\*[\s\S]*Norway wins.*England wins.*simultaneously/);
   assert.deepEqual(external,[]);
   assert.deepEqual(errors,[]);
   if(process.env.PREVIEW_SCREENSHOTS){
    await page.locator("#group").selectOption("L");
    await page.locator("#team").selectOption("Austria");
    await page.screenshot({path:path.join(process.env.PREVIEW_SCREENSHOTS,"preview-"+width+".png")});
   }
   console.log(width+"px: all 12 groups, Austria, conditional kickoff, keyboard, offline and fit checks passed");
   await page.close();
  }
 }finally{await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1});
