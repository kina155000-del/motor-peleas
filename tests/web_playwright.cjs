/* Actual release HTML/WASM smoke in Chromium, using ordinary localhost HTTP
 * (no COOP/COEP). Clicks the canvas UI and the browser's native file chooser;
 * confirms installed .CHA in IndexedDB, then starts and plays a fight.
 */
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const net = require('node:net');
const crypto = require('node:crypto');
const { chromium } = require('playwright');

const [siteArg, fixtureArg, outputArg] = process.argv.slice(2);
if (!siteArg || !fixtureArg || !outputArg) throw new Error('usage: web_playwright.cjs SITE fixture.CHA OUTPUT');
const site = path.resolve(siteArg), fixture = path.resolve(fixtureArg), out = path.resolve(outputArg);
fs.mkdirSync(out, {recursive:true});
const log = [];
const report = s => { console.log(s); log.push(s); };
const hash = b => crypto.createHash('sha256').update(b).digest('hex');
const wait = ms => new Promise(r=>setTimeout(r,ms));
async function port() {
  const server = net.createServer();
  await new Promise((res,rej)=>server.listen(0,'127.0.0.1',res).on('error',rej));
  const p = server.address().port;
  await new Promise(res=>server.close(res)); return p;
}
async function databases(page) {
  return page.evaluate(async () => {
    const found=[];
    for (const meta of await indexedDB.databases()) {
      const db = await new Promise((resolve,reject)=> {
        const request=indexedDB.open(meta.name);
        request.onsuccess=()=>resolve(request.result);request.onerror=()=>reject(request.error);
      });
      try {
        for (const store of db.objectStoreNames) {
          const rows=await new Promise((resolve,reject)=>{
            const req=db.transaction(store,'readonly').objectStore(store).getAllKeys();
            req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error);
          });
          found.push(...rows.map(String));
        }
      } finally {db.close();}
    }
    return found;
  });
}
async function main() {
  assert(fs.existsSync(path.join(site,'index.wasm')));
  assert(fs.existsSync(fixture));
  const p=await port();
  const server=spawn('python3',['-m','http.server',String(p),'--bind','127.0.0.1','--directory',site],{stdio:'ignore'});
  let browser;
  try{
    const url='http://127.0.0.1:'+p+'/';
    for(let i=0;i<60;i++){try{if((await fetch(url)).ok)break;}catch{}await wait(100);}
    browser=await chromium.launch({
      headless:true,
      ...(process.env.WEB_CHROMIUM?{executablePath:process.env.WEB_CHROMIUM}:{}),
      args:['--no-sandbox','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--disable-dev-shm-usage'],
    });
    const context=await browser.newContext({viewport:{width:1280,height:720},acceptDownloads:true});
    const page=await context.newPage(), errors=[];
    page.on('console',m=>{
      const t=m.text(); if(m.type()==='error'||/SCRIPT ERROR|Parse Error/.test(t))errors.push(t);
      if(m.type()==='error'||m.type()==='warning'||/Godot Engine|OpenGL API/.test(t))report('browser '+m.type()+': '+t);
    });
    page.on('pageerror',e=>{errors.push(e.message);report('PAGE ERROR '+e.message);});
    page.on('requestfailed',r=>{errors.push(r.url()+': '+r.failure()?.errorText);});
    const started=page.waitForEvent('console',{predicate:m=>m.text().includes('OpenGL API'),timeout:120000});
    await page.goto(url,{waitUntil:'load'});
    await started;
    await page.locator('#status').waitFor({state:'hidden',timeout:120000});
    await page.waitForTimeout(3500);
    assert.equal(await page.evaluate(()=>crossOriginIsolated),false,'unexpected COOP/COEP');
    assert.equal(await page.evaluate(()=>GODOT_THREADS_ENABLED),false,'threaded export');
    const shot=async(name)=>{const b=await page.screenshot({path:path.join(out,name+'.png')});assert(b.length>20000,'blank screenshot: '+name);return hash(b);};
    const menu=await shot('01-menu');
    report('WEBGL2 menu rendered without cross-origin isolation');
    // Main menu 1280x720: PERSONAJES .CHA
    await page.mouse.click(640,437);
    await page.waitForTimeout(1000);
    const mods=await shot('02-mods');assert.notEqual(mods,menu);
    await page.mouse.click(500,670);
    await page.locator('#fight-clash-file-select').waitFor({state:'visible',timeout:20000});
    const chooser=page.waitForEvent('filechooser',{timeout:20000});
    await page.locator('#fight-clash-file-select').click();
    const files=await chooser;assert(files.isMultiple(),'batch chooser');
    await files.setFiles(fixture);
    await page.locator('#fight-clash-file-dialog').waitFor({state:'detached',timeout:120000});
    let keys=[];
    for(let i=0;i<40;i++){
      keys=await databases(page);
      if(keys.some(k=>/\/characters\/sombra[.]cha$/i.test(k))) break;
      await wait(500);
    }
    assert(keys.some(k=>/\/characters\/sombra[.]cha$/i.test(k)), 'No installed sample in IndexedDB: '+JSON.stringify(keys));
    await shot('03-imported');
    report('Real browser .CHA picker → validated package → IndexedDB installed sample');
    // Return and make sure the imported character survives a reload.
    await page.keyboard.press('Escape');
    await page.waitForTimeout(1000);
    const restart=page.waitForEvent('console',{predicate:m=>m.text().includes('OpenGL API'),timeout:120000});
    await page.reload({waitUntil:'load'});await restart;
    await page.locator('#status').waitFor({state:'hidden',timeout:120000});await page.waitForTimeout(2500);
    assert((await databases(page)).some(k=>/\/characters\/sombra[.]cha$/i.test(k)));
    await shot('04-reload');
    report('Browser storage persists the .CHA after reload');
    // Start ordinary 2-player combat. User clicks canvas; no pad required.
    await page.mouse.click(640,114);
    await page.waitForTimeout(12000);
    const battle=await shot('05-fight');assert.notEqual(battle,menu);
    await page.keyboard.down('KeyD');await page.waitForTimeout(900);await page.keyboard.up('KeyD');
    await page.keyboard.press('KeyF');await page.waitForTimeout(600);
    const after=await shot('06-fight-input');assert.notEqual(after,battle,'fight did not react/change');
    assert(!errors.some(x=>/SCRIPT ERROR|Parse Error|Failed to load|Uncaught|RuntimeError|abort\(/i.test(x)), JSON.stringify(errors));
    report('WEB SMOKE OK: browser menu, import persistence, fight and input');
  }finally{
    if(browser)await browser.close();
    server.kill();
    fs.writeFileSync(path.join(out,'browser.log'),log.join('\n')+'\n');
  }
}
main().catch(e=>{report(String(e.stack||e));fs.appendFileSync(path.join(out,'browser.log'),String(e.stack||e)+'\n');process.exit(1);});
