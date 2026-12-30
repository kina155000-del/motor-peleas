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
// Read the actual rendered canvas; Godot controls have no DOM/ARIA nodes.
// Find a filled gold primary-action plate, not a thin gold focus ring or a guessed
// coordinate. This remains valid with stage previews, font/layout changes.
async function goldAction(page,region,minWidth,minHeight){
  const data=(await page.screenshot()).toString('base64');
  return page.evaluate(async ({data,region,minWidth,minHeight})=>{
    const bytes=Uint8Array.from(atob(data),c=>c.charCodeAt(0));
    const bitmap=await createImageBitmap(new Blob([bytes],{type:'image/png'}));
    const canvas=document.createElement('canvas');
    canvas.width=bitmap.width;canvas.height=bitmap.height;
    const ctx=canvas.getContext('2d',{willReadFrequently:true});
    ctx.drawImage(bitmap,0,0);bitmap.close();
    const w=canvas.width,h=canvas.height,p=ctx.getImageData(0,0,w,h).data;
    const [left,top,right,bottom]=region.map((v,i)=>Math.floor(v*(i%2?h:w)));
    const visited=new Uint8Array(w*h);
    const gold=i=>p[i*4]>=175&&p[i*4+1]>=125&&p[i*4+2]<=150&&
      p[i*4]>=p[i*4+1]*1.04&&p[i*4+1]>=p[i*4+2]*1.2;
    let best=null;
    for(let y=top;y<bottom;y++)for(let x=left;x<right;x++){
      const start=y*w+x;if(visited[start]||!gold(start))continue;
      let minX=x,maxX=x,minY=y,maxY=y;
      const queue=[start];visited[start]=1;
      for(let q=0;q<queue.length;q++){
        const i=queue[q],cx=i%w,cy=Math.floor(i/w);
        minX=Math.min(minX,cx);maxX=Math.max(maxX,cx);
        minY=Math.min(minY,cy);maxY=Math.max(maxY,cy);
        for(const n of [i-1,i+1,i-w,i+w]){
          const nx=n%w,ny=Math.floor(n/w);
          if(nx<left||nx>=right||ny<top||ny>=bottom||visited[n]||!gold(n))continue;
          visited[n]=1;queue.push(n);
        }
      }
      const bw=maxX-minX+1,bh=maxY-minY+1,area=queue.length;
      if(bw>=minWidth*w&&bh>=minHeight*h&&bh<=0.15*h&&
         bw/bh>=2&&area/(bw*bh)>=0.50&&(!best||area>best.area)){
        best={x:(minX+maxX+1)/2,y:(minY+maxY+1)/2,width:bw,height:bh,area,w,h};
      }
    }
    return best;
  },{data,region,minWidth,minHeight});
}
async function waitAction(page,region,minWidth,minHeight,message){
  let action,previous=null;
  await until(async()=>{
    action=await goldAction(page,region,minWidth,minHeight);
    const stable=action&&previous&&Math.abs(action.x-previous.x)<4&&Math.abs(action.y-previous.y)<4;
    previous=action;
    return !!stable;
  },message,20000);
  return action;
}
// Selector's explicit keyboard focus uses the pink/red outline (#ff596e).
// Find a pair of long horizontal border lines inside the central menu,
// rather than treating any changed screenshot or gold scene art as a menu.
// This also catches a changed item order before Enter can start a fight.
async function selectorFocusRow(page){
  const data=(await page.screenshot()).toString('base64');
  return page.evaluate(async data=>{
    const bytes=Uint8Array.from(atob(data),c=>c.charCodeAt(0));
    const bitmap=await createImageBitmap(new Blob([bytes],{type:'image/png'}));
    const canvas=document.createElement('canvas');
    canvas.width=bitmap.width;canvas.height=bitmap.height;
    const ctx=canvas.getContext('2d',{willReadFrequently:true});
    ctx.drawImage(bitmap,0,0);bitmap.close();
    const w=canvas.width,h=canvas.height,p=ctx.getImageData(0,0,w,h).data;
    const lines=[];
    for(let y=Math.floor(.19*h);y<Math.floor(.79*h);y++){
      let run=0,longest=0,from=0,bestFrom=0;
      for(let x=Math.floor(.76*w);x<Math.floor(.99*w);x++){
        const i=(y*w+x)*4,r=p[i],g=p[i+1],b=p[i+2];
        if(r>=220&&g>=55&&g<=112&&b>=80&&b<=140&&r>=1.8*g&&r>=1.6*b){
          if(!run)from=x;
          run++;
          if(run>longest){longest=run;bestFrom=from;}
        }else run=0;
      }
      if(longest>=.10*w)lines.push({y,width:longest,x:bestFrom});
    }
    let best=null;
    for(const a of lines)for(const b of lines){
      const height=b.y-a.y;
      if(height<.025*h||height>.085*h||Math.abs(a.x-b.x)>.025*w||
         Math.min(a.width,b.width)/Math.max(a.width,b.width)<.8)continue;
      const score=a.width+b.width;
      if(!best||score>best.score)best={y:(a.y+b.y)/2,h,w,score};
    }
    return best;
  },data);
}
async function waitSelectorFocus(page,previous,label){
  let row=null;
  await until(async()=>{
    row=await selectorFocusRow(page);
    return !!row&&(!previous||row.y>previous.y+.012*row.h);
  },'Selector focus did not reach '+label,12000);
  return row;
}
async function focusCanvas(page){
  const canvas=page.locator('canvas#canvas');
  await canvas.focus();
  if(!await page.evaluate(()=>document.activeElement===document.querySelector('canvas#canvas')))
    await canvas.click({position:{x:2,y:2}});
  assert(await page.evaluate(()=>document.activeElement===document.querySelector('canvas#canvas')),'Game canvas not focused');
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
    // The default versus selector now has a dedicated relay toggle.
    // Verify each visible focused row before confirming anything:
    // PELEAR → MODO → EQUIPOS 3 VS 3 → MAPA → CONFIGURACIÓN.
    await focusCanvas(page);
    await page.keyboard.press('Tab');
    const rows=[await waitSelectorFocus(page,null,'PELEAR')];
    assert(rows[0].y/rows[0].h>.20&&rows[0].y/rows[0].h<.34,
      'Tab did not focus the central PELEAR action');
    for(const label of ['MODO','EQUIPOS 3 VS 3','MAPA','CONFIGURACIÓN']){
      await page.keyboard.press('KeyS');
      rows.push(await waitSelectorFocus(page,rows.at(-1),label));
      if(label==='EQUIPOS 3 VS 3')await shot('01a-relay-selected');
      if(label==='MAPA')await shot('01a-map-selected');
    }
    // The preview occupies the larger vertical gap after the relay toggle,
    // before MAPA. This rules out the pre-relay three-step navigation.
    const gaps=rows.slice(1).map((r,i)=>r.y-rows[i].y);
    assert(gaps[2]>.10*rows[0].h&&gaps[2]>2*Math.max(gaps[0],gaps[1],gaps[3]),
      'Selector relay/map preview ordering changed: '+JSON.stringify(rows));
    const configFocus=rows.at(-1);
    assert(configFocus.y/configFocus.h>.63&&configFocus.y/configFocus.h<.70,
      'Selector expected CONFIGURACIÓN focus, not MAPA or PELEAR');
    report('Verified central focus rows (including relay): '+rows.map(r=>Math.round(r.y)).join(' → '));
    await shot('01a-config-selected');
    await page.keyboard.press('Enter');
    await page.waitForTimeout(1200);
    const config=await shot('01b-config');
    assert.notEqual(config,menu,'Configuration did not open');
    // Configuration focuses RONDAS on entry. Its explicit reverse focus
    // graph wraps to VOLVER → IA → ACTUALIZAR MOTOR → PERSONAJES .CHA.
    // Shift+Tab avoids changing sliders or depending on pixel coordinates.
    for(let i=0;i<4;i++){await page.keyboard.press('Shift+Tab');await wait(120);}
    await shot('01c-mods-selected');
    await page.keyboard.press('Enter');
    // The Mods screen has a large filled gold Catalog button in its upper
    // right; settings has only thin gold sliders. Validate the screen itself.
    let catalogButton;
    try{
      catalogButton=await waitAction(page,[0.65,0.03,0.995,0.32],0.09,0.035,'Mods did not open with its Catalog action');
    }catch(error){await shot('02-mods-navigation-failed');throw error;}
    const mods=await shot('02-mods');assert.notEqual(mods,menu);
    const viewport=page.viewportSize();
    await page.mouse.click(catalogButton.x*viewport.width/catalogButton.w,catalogButton.y*viewport.height/catalogButton.h);
    await until(()=>catalogHits>0,'Updater never requested the official catalog');
    // Automatic background checks alone do not prove that the catalog UI
    // opened: require its distinct large red Search button in the footer.
    try{
      await waitAction(page,[0.48,0.75,0.995,0.995],0.20,0.035,'Catalog screen never showed its ready Search action');
    }catch(error){await shot('02a-online-catalog-failed');throw error;}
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
    // Wait for the completed rejection, not merely the HTTP response.
    try {
      await waitAction(page,[0.48,0.75,0.995,0.995],0.20,0.035,'Corrupt download never returned to the ready Search action');
    }catch(error){await shot('02b-corrupt-rejection-failed');throw error;}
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
    // Wait for the real confirmation modal's primary action, which is
    // visibly separate from the Search footer behind it.
    try{
      await waitAction(page,[0.48,0.42,0.88,0.73],0.14,0.035,'Verified download never opened explicit confirmation');
    }catch(error){await shot('02b-online-confirm-failed');throw error;}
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
    await waitAction(page,[0.65,0.03,0.995,0.32],0.09,0.035,'Escape did not return to Mods');
    // Mods explicitly focuses Import on entry. Use its real accept action.
    await page.keyboard.press('Enter');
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
    // Start ordinary 2-player combat by the global PELEAR menu action.
    await focusCanvas(page);
    await page.keyboard.press('Tab');
    await page.keyboard.press('Enter');
    await page.waitForTimeout(12000);
    const battle=await shot('05-fight');assert.notEqual(battle,menu);
    await page.keyboard.down('KeyD');await page.waitForTimeout(900);await page.keyboard.up('KeyD');
    await page.keyboard.press('KeyJ');await page.waitForTimeout(600);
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
