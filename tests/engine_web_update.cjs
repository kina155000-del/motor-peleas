// Browser regression for atomic cache switch. Uses only localhost and original
// dummy files; the actual game is exported and independently tested by web CI.
const {chromium}=require('playwright');
const http=require('node:http');
const fs=require('node:fs');
const path=require('node:path');
const assert=require('node:assert/strict');
const helper=fs.readFileSync(path.resolve(__dirname,'../tools/web_build/fc-engine-web.js'));
const worker=fs.readFileSync(path.resolve(__dirname,'../tools/web_build/fc-engine-sw.js'));
const files={
 '/game/index.html':['text/html','<h1 id="version">old</h1><script src="fc-engine-web.js"></script>'],
 '/game/':['text/html','<h1 id="version">old</h1><script src="fc-engine-web.js"></script>'],
 '/game/fc-engine-web.js':['application/javascript',helper],
 '/game/fc-engine-sw.js':['application/javascript',worker],
 '/game/index.js':['application/javascript','// old'],
 '/game/index.wasm':['application/wasm','old-wasm'],
 '/game/index.pck':['application/octet-stream','old-pck'],
 '/catalog.json':['application/json','{"external":true}']
};
const server=http.createServer((req,res)=>{
 const u=new URL(req.url,'http://localhost');
 const row=files[u.pathname];
 if(!row){res.writeHead(404);res.end();return;}
 res.setHeader('Content-Type',row[0]);res.end(row[1]);
});
(async()=>{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 const browser=await chromium.launch({headless:true,executablePath:process.env.WEB_CHROMIUM||undefined,args:['--no-sandbox']});
 try{
  const page=await browser.newPage();
  await page.goto('http://127.0.0.1:'+server.address().port+'/game/index.html');
  await page.waitForFunction(()=>navigator.serviceWorker.controller!==null,{timeout:10000});
  assert.equal(await page.locator('#version').innerText(),'old');
  await page.evaluate(()=>localStorage.setItem('fixture','preserved'));
  async function callback(name,...args){return page.evaluate(([n,a])=>new Promise(resolve=>window[n](...a,(ok,message)=>resolve({ok,message}))),[name,args]);}
  async function put(name,data){
   const base64=Buffer.from(data).toString('base64');
   assert.equal(await page.evaluate(([n,d])=>window.fcEngineAppend(n,d),[name,base64]),true);
   assert.equal((await callback('fcEngineFinishFile',name)).ok,true);
  }
  assert.equal((await callback('fcEngineBegin','release-880')).ok,true);
  await put('index.html','<h1 id="version">partial</h1>');
  assert.equal((await callback('fcEngineCommit')).ok,false);
  // No partial release can replace any response.
  assert.equal(await page.evaluate(()=>fetch('index.pck').then(r=>r.text())),'old-pck');
  await page.evaluate(()=>window.fcEngineAbort());
  assert.equal((await callback('fcEngineBegin','release-881')).ok,true);
  assert.equal(await page.evaluate(()=>window.fcEngineAppend('../catalog.json','Zg==')),false);
  await put('index.html','<h1 id="version">new</h1><script src="fc-engine-web.js"></script>');
  await put('index.js','// new');
  await put('index.wasm','new-wasm');
  await put('index.pck','new-pck');
  await put('index.audio.worklet.js','// new audio');
  await put('index.audio.position.worklet.js','// new audio positions');
  await put('fc-engine-web.js',helper);
  assert.equal((await callback('fcEngineCommit')).ok,true);
  await page.reload();
  assert.equal(await page.locator('#version').innerText(),'new');
  assert.equal(await page.evaluate(()=>localStorage.getItem('fixture')),'preserved');
  assert.equal(await page.evaluate(()=>fetch('index.pck').then(r=>r.text())),'new-pck');
  assert.deepEqual(await page.evaluate(()=>fetch('/catalog.json').then(r=>r.json())),{external:true});
  console.log('WEB ENGINE UPDATE OK: atomic commit, same origin storage, scope isolation, traversal rejected');
 } finally{await browser.close();server.close();}
})().catch(e=>{console.error(e);server.close();process.exitCode=1;});
