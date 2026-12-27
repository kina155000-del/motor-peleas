/* Actual release HTML/WASM smoke in Chromium, using ordinary localhost HTTP
 * (no COOP/COEP). Clicks the canvas UI and the browser's native file chooser;
 * confirms installed .CHA in IndexedDB, then starts and plays a fight.
 */
const assert = require('node:assert/strict');
const { spawn, spawnSync } = require('node:child_process');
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
async function until(predicate,message,ms=20000) {
  const end=Date.now()+ms;
  while(Date.now()<end){ if(await predicate())return; await wait(250); }
  throw new Error(message);
}
function buildOnlineFixture(){
  // Use the existing harmless sample as a second ID; no third-party download.
  const dst=path.join(out,'online-fixture.cha');
  const code=`import json,sys,zipfile
with zipfile.ZipFile(sys.argv[1]) as src,zipfile.ZipFile(sys.argv[2],'w',zipfile.ZIP_DEFLATED) as dst:
    for item in src.infolist():
        data=src.read(item.filename)
        if item.filename=='manifest.json':
            manifest=json.loads(data);manifest.update(id='sombra_en_linea',name='Sombra en linea')
            data=json.dumps(manifest).encode()
        dst.writestr(item.filename,data)
`;
  const result=spawnSync('python3',['-c',code,fixture,dst],{encoding:'utf8'});
  assert.equal(result.status,0,result.stderr);
  return fs.readFileSync(dst);
}
async function storedHash(page,re){
  return page.evaluate(async pattern=>{
    const rx=new RegExp(pattern,'i');
    for (const meta of await indexedDB.databases()) {
      const db=await new Promise((resolve,reject)=>{
        const req=indexedDB.open(meta.name);
        req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error);
      });
      try{
        for(const name of db.objectStoreNames){
          const keys=await new Promise((resolve,reject)=>{
            const req=db.transaction(name,'readonly').objectStore(name).getAllKeys();
            req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error);
          });
          const key=keys.find(k=>rx.test(String(k)));
          if(!key)continue;
          const row=await new Promise((resolve,reject)=>{
            const req=db.transaction(name,'readonly').objectStore(name).get(key);
            req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error);
          });
          const bytes=row?.contents??row?.data??row;
          if(ArrayBuffer.isView(bytes)||bytes instanceof ArrayBuffer){
            return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)))
              .map(x=>x.toString(16).padStart(2,'0')).join('');
          }
        }
      }finally{db.close();}
    }
    return null;
  },re.source);
}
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
    const onlinePackage=buildOnlineFixture();
    const commit='a'.repeat(40);
    const catalogURL='https://kina155000-del.github.io/motor-peleas/catalog.json';
    const packageURL='https://raw.githubusercontent.com/kina155000-del/motor-peleas/'+commit+'/character-packs/sombra_en_linea.cha';
    let catalogHits=0,packageHits=0;
    // Route only the app's fixed trusted URLs. Godot still performs the real
    // HTTPRequest, streaming file write, size/SHA check and normal import.
    await context.route(url=>url.origin+url.pathname===catalogURL,async route=>{
      catalogHits++;
      await route.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({
        schema:1,api:1,repository:'kina155000-del/motor-peleas',source_commit:commit,characters:[{
          id:'sombra_en_linea',name:'Sombra en linea',version:'1.0.0',api:1,latest:true,
          file:'sombra_en_linea.cha',size:onlinePackage.length,sha256:hash(onlinePackage)
        }]
      })});
    });
    await context.route(packageURL,async route=>{
      packageHits++;
      // First selection receives a same-length corrupt response. The actual
      // Godot SHA verifier must reject it before any consent/install.
      const payload=Buffer.from(onlinePackage);
      if(packageHits===1)payload[payload.length-1]^=1;
      await route.fulfill({status:200,contentType:'application/octet-stream',headers:{'access-control-allow-origin':'*'},body:payload});
    });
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
    // New catalog button (actual 1280×720 Godot layout). Search is asynchronous;
    // the app must not download or install any package until explicitly chosen.
    // Real Chromium layout (with imported fonts): catalog action occupies
    // x1069–1262/y96–140. Native headless fallback fonts produce a taller row.
    await page.mouse.click(1165,118);
    await until(()=>catalogHits>0,'Updater never requested the official catalog');
    await page.waitForTimeout(1600);
    const catalogScreen=await shot('02a-online-catalog');
    assert.notEqual(catalogScreen,mods,'Catalog action did not open catalog screen');
    assert.equal(packageHits,0,'Online package downloaded automatically');
    assert(!(await databases(page)).some(k=>/\/characters\/sombra_en_linea[.]cha$/i.test(k)));
    // The screen focuses Buscar novedades. With one catalog result, Up
    // reaches its individual install action; use the actual focus graph
    // instead of fragile coordinates derived from a headless viewport.
    await page.keyboard.press('ArrowUp');
    await page.waitForTimeout(200);
    await shot('02a-online-selected');
    await page.keyboard.press('Enter');
    try {
      await until(()=>packageHits===1,'Updater did not request the individually selected package');
    } catch(error) {
      await shot('02a-online-action-failed');
      throw error;
    }
    await page.waitForTimeout(1800);
    await shot('02b-online-rejected-corrupt');
    const onlineKey=/\/characters\/sombra_en_linea[.]cha$/i;
    assert(!(await databases(page)).some(k=>onlineKey.test(k)),'Corrupt package installed');
    assert.equal(packageHits,1,'Corrupt package retried without user choice');
    // Error re-focuses Search, Up selects the same individual row again.
    await page.keyboard.press('ArrowUp');
    await page.keyboard.press('Enter');
    try {
      await until(()=>packageHits===2,'Retry did not request the selected character after a corrupt response');
    } catch(error) {
      await shot('02b-online-retry-failed');
      throw error;
    }
    await page.waitForTimeout(1800);
    await shot('02b-online-confirm');
    assert(!(await databases(page)).some(k=>/\/characters\/sombra_en_linea[.]cha$/i.test(k)),
      'Online package installed before confirmation');
    // Safe Cancel is initially focused; the actual right/accept actions
    // exercise the same TV/controller-friendly confirmation focus graph.
    await page.keyboard.press('ArrowRight');
    await page.keyboard.press('Enter');
    await until(async()=> (await databases(page)).some(k=>onlineKey.test(k)),
      'Online package not installed in IndexedDB after confirmation',30000);
    assert.equal(await storedHash(page,onlineKey),hash(onlinePackage),'Online package bytes changed');
    await shot('02c-online-installed');
    report('Official catalog → selected HTTPS package → SHA verification → explicit consent → identical IndexedDB file');
    await page.keyboard.press('Escape');
    await page.waitForTimeout(900);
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
    assert.equal(await storedHash(page,onlineKey),hash(onlinePackage),'Online install missing or changed after reload');
    assert.equal(packageHits,2,'Reload must not redownload or reinstall a character');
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
    report('WEB SMOKE OK: browser menu, online catalog, explicit install and persistence, local import, fight and input');
  }finally{
    if(browser)await browser.close();
    server.kill();
    fs.writeFileSync(path.join(out,'browser.log'),log.join('\n')+'\n');
  }
}
main().catch(e=>{report(String(e.stack||e));fs.appendFileSync(path.join(out,'browser.log'),String(e.stack||e)+'\n');process.exit(1);});
