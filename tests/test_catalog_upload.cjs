const test=require('node:test');const assert=require('node:assert/strict');
const fs=require('node:fs');const path=require('node:path');const vm=require('node:vm');const crypto=require('node:crypto');
const html=fs.readFileSync(path.join(__dirname,'../catalog/index.html'),'utf8');
const script=html.match(/<script>([\s\S]*?)<\/script>/)[1];
const context={module:{exports:{}},TextDecoder,DataView,Uint8Array,Set,Map,Promise,Error,btoa,URL,fetch:()=>{throw Error('unexpected network')}};
vm.runInNewContext(script,context,{filename:'catalog-script.js'});
const {safeFilename,safeEntry,checkZip,uploadBatch,safeDownload}=context.module.exports;
function fixture(names=['manifest.json','character.json']){
 const local=Buffer.alloc(4);local.writeUInt32LE(0x04034b50);
 const rows=names.map(name=>{
  const bytes=Buffer.from(name);const b=Buffer.alloc(46+bytes.length);b.writeUInt32LE(0x02014b50,0);b.writeUInt16LE(bytes.length,28);bytes.copy(b,46);return b;
 });
 const dir=Buffer.concat(rows);const end=Buffer.alloc(22);end.writeUInt32LE(0x06054b50,0);end.writeUInt16LE(rows.length,8);end.writeUInt16LE(rows.length,10);end.writeUInt32LE(dir.length,12);end.writeUInt32LE(4,16);
 const buf=Buffer.concat([local,dir,end]);return buf.buffer.slice(buf.byteOffset,buf.byteOffset+buf.byteLength);
}
function file(name,names){const buf=fixture(names);return {name,size:buf.byteLength,arrayBuffer:async()=>buf}}
const token='github_pat_TEST_only_fake';
const SHA=n=>String(n).repeat(40).slice(0,40);
function mock(existing=[], conflict=false){
 const log=[];let blob=3;
 const fetcher=async (url,opts)=>{
  assert.ok(url.startsWith('https://api.github.com/repos/kina155000-del/motor-peleas/'));
  assert.equal(opts.headers.Authorization,'Bearer '+token);assert.equal(opts.credentials,'omit');
  let body=opts.body?JSON.parse(opts.body):null;log.push({url,method:opts.method,body});
  const p=url.split('/motor-peleas')[1];let rs;
  if(p==='/git/ref/heads/main')rs={object:{sha:SHA(1)}};
  else if(p==='/git/commits/'+SHA(1))rs={tree:{sha:SHA(2)}};
  else if(p==='/git/trees/'+SHA(2)+'?recursive=1')rs={truncated:false,tree:existing};
  else if(p==='/git/blobs'){assert.equal(body.encoding,'base64');assert.ok(body.content);rs={sha:SHA(blob++)};}
  else if(p==='/git/trees'){assert.equal(body.base_tree,SHA(2));rs={sha:SHA(7)};}
  else if(p==='/git/commits'){assert.deepEqual(body.parents,[SHA(1)]);rs={sha:SHA(8)};}
  else if(p==='/git/refs/heads/main'){assert.equal(body.force,false);if(conflict)return {ok:false,status:422};rs={object:{sha:SHA(8)}};}
  else throw Error(p);
  return {ok:true,status:200,json:async()=>rs};
 };
 return {log,fetcher};
}
test('CSP hash exactly covers inline script',()=>{
 const hash=crypto.createHash('sha256').update(script).digest('base64');assert.ok(html.includes("script-src 'sha256-"+hash+"'"));
 assert.ok(!html.includes('localStorage'));assert.ok(!html.includes('sessionStorage'));
});
test('filename and ZIP path checks',async()=>{
 assert.equal(safeFilename('Súkuna 1.4.cha'),'Sukuna_1.4.CHA');
 assert.throws(()=>safeFilename('bad.html'));
 for(const p of ['../x','/x','a/../../b','a\\b','C:x'])assert.equal(safeEntry(p),false);
 assert.equal(await checkZip(fixture()),true);
 assert.equal(await checkZip(fixture(['one/manifest.json','one/character.json'])),true);
 await assert.rejects(checkZip(fixture(['manifest.json','character.json','../evil'])));
 await assert.rejects(checkZip(fixture(['manifest.json'])));
});
test('two uploads create one atomic main commit and no force',async()=>{
 const m=mock();const r=await uploadBatch([file('Sukuna.CHA'),file('Saitama.zip')],token,false,()=>{},m.fetcher);
 assert.equal(r.commit,SHA(8));assert.deepEqual(Array.from(r.paths),['character-packs/Sukuna.CHA','character-packs/Saitama.zip']);
 assert.equal(m.log.filter(x=>x.method==='PATCH').length,1);assert.equal(m.log.filter(x=>x.url.endsWith('/git/blobs')).length,2);
});
test('same-name conflict aborts before blob creation',async()=>{
 const m=mock([{type:'blob',path:'character-packs/Sukuna.CHA'}]);
 await assert.rejects(uploadBatch([file('Sukuna.CHA')],token,false,()=>{},m.fetcher),/Ya existe/);
 assert.equal(m.log.filter(x=>x.method==='POST').length,0);
});
test('concurrent publication cannot force main or report success',async()=>{
 const m=mock([],true);await assert.rejects(uploadBatch([file('a.CHA')],token,false,()=>{},m.fetcher),/rama pudo cambiar/);
 assert.equal(m.log.filter(x=>x.method==='PATCH').length,1);
});
test('duplicate or unsafe files rejected before network',async()=>{
 const m=mock();await assert.rejects(uploadBatch([file('a.cha'),file('a.CHA')],token,false,()=>{},m.fetcher));
 assert.equal(m.log.length,0);
 await assert.rejects(uploadBatch([file('a.cha',['../a'])],token,false,()=>{},m.fetcher));
 assert.equal(m.log.length,0);
 assert.equal(safeDownload('https://evil.com/file'),null);
 assert.ok(safeDownload('https://github.com/kina155000-del/motor-peleas/releases/download/characters-1/a.cha'));
});
