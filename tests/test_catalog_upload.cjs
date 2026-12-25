const test=require('node:test');const assert=require('node:assert/strict');
const fs=require('node:fs');const path=require('node:path');const vm=require('node:vm');const crypto=require('node:crypto');
const html=fs.readFileSync(path.join(__dirname,'../index.html'),'utf8');
const script=html.match(/<script>([\s\S]*?)<\/script>/)[1];
const context={module:{exports:{}},TextDecoder,TextEncoder,DataView,Uint8Array,Set,Map,Promise,Error,btoa,atob,URL,crypto:crypto.webcrypto,fetch:()=>{throw Error('unexpected network')}};
vm.runInNewContext(script,context,{filename:'catalog-script.js'});
const {safeFilename,safeEntry,checkZip,uploadBatch,safeDownload,packagePath,listPackages,deleteBatch,encryptVault,decryptVault,validToken,verifyAccess}=context.module.exports;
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
 assert.ok(!html.includes('sessionStorage'));assert.ok(!html.includes('id="reset"'));assert.deepEqual([...script.matchAll(/localStorage\.setItem\(([^)]*)\)/g)].map(x=>x[1]),['VAULT_KEY,encrypted']);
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

function entry(path,sha=SHA(3),mode='100644'){return {path,type:'blob',mode,sha,size:113};}
test('owner inventory includes exact packages and nested versions only',async()=>{
 const m=mock([entry('character-packs/one.CHA'),entry('character-packs/older/two.zip',SHA(4)),entry('characters/unsafe.CHA'),entry('character-packs/readme.md'),entry('character-packs/link.CHA',SHA(3),'120000'),entry('character-packs/../escape.CHA')]);
 const rows=await listPackages(token,m.fetcher);
 assert.deepEqual(Array.from(rows,x=>x.path),['character-packs/older/two.zip','character-packs/one.CHA']);
 assert.equal(m.log.filter(x=>x.method!=='GET').length,0);
 for(const path of ['characters/a.CHA','character-packs/../a.CHA','character-packs/a.html','character-packs/aXCHA','character-packs/a.CHA/','character-packs/a\\b.CHA'])assert.equal(packagePath(path),false);
});
test('deletes exact selected package SHAs atomically without touching other files',async()=>{
 const x=entry('character-packs/one.CHA'),y=entry('character-packs/older/two.zip',SHA(4));
 const m=mock([x,y,entry('character-packs/not-selected.zip'),entry('characters/built-in.CHA')]);
 const rs=await deleteBatch([x,y],token,()=>{},m.fetcher);
 assert.equal(rs.commit,SHA(8));assert.deepEqual(Array.from(rs.paths),[x.path,y.path]);
 const tree=m.log.find(x=>x.method==='POST'&&x.url.endsWith('/git/trees')).body;
 assert.deepEqual(tree.tree,[{path:x.path,mode:'100644',type:'blob',sha:null},{path:y.path,mode:'100644',type:'blob',sha:null}]);
 assert.equal(m.log.filter(x=>x.method==='PATCH').length,1);
 assert.equal(m.log.filter(x=>x.url.endsWith('/git/blobs')).length,0);
});
test('changed or removed package refuses entire deletion batch before POST',async()=>{
 const x=entry('character-packs/x.CHA'),y=entry('character-packs/y.CHA',SHA(4));
 for(const existing of [[entry(x.path,SHA(6)),y],[y]]){
  const m=mock(existing);await assert.rejects(deleteBatch([x,y],token,()=>{},m.fetcher),/cambió o ya no existe/);
  assert.equal(m.log.filter(x=>x.method!=='GET').length,0);
 }
});
test('unsafe package path, invalid SHA, duplicate and empty selection refuse before network',async()=>{
 const good=entry('character-packs/ok.CHA');
 for(const files of [[],[good,good],[entry('characters/outside.CHA')],[entry('character-packs/../outside.CHA')],[entry('character-packs/readme.txt')],[entry('character-packs/ok.CHA','not-sha')]]){
  const m=mock([good]);await assert.rejects(deleteBatch(files,token,()=>{},m.fetcher));assert.equal(m.log.length,0);
 }
});
test('concurrent main change never forces or falsely confirms deletion',async()=>{
 const good=entry('character-packs/ok.CHA');const m=mock([good],true);
 await assert.rejects(deleteBatch([good],token,()=>{},m.fetcher),/rama pudo cambiar/);
 assert.equal(m.log.filter(x=>x.method==='PATCH').length,1);
});
test('vault encrypts token with unique salt and IV, unlocks with correct secret only',async()=>{
 const pw='test only - long passphrase';
 const a=await encryptVault(token,pw), b=await encryptVault(token,pw);
 assert.ok(!a.includes(token));assert.ok(!a.includes(pw));assert.notEqual(a,b);
 assert.notEqual(JSON.parse(a).salt,JSON.parse(b).salt);assert.notEqual(JSON.parse(a).iv,JSON.parse(b).iv);
 assert.equal(await decryptVault(a,pw),token);
 await assert.rejects(decryptVault(a,'incorrect long password'),/No se pudo/);
 const modified=JSON.parse(a);modified.data=(modified.data[0]==='A'?'B':'A')+modified.data.slice(1);
 await assert.rejects(decryptVault(JSON.stringify(modified),pw),/No se pudo/);
 await assert.rejects(encryptVault(token,'123456'),/12 a 512/);
 await assert.rejects(encryptVault(token,'123456789012'),/12 a 512/);
 await assert.rejects(encryptVault(token,pw,{}),/HTTPS/);
 modified.iterations=999999999;await assert.rejects(decryptVault(JSON.stringify(modified),pw),/No se pudo/);
});

test('malformed token rejected without making API requests',async()=>{const m=mock();await assert.rejects(listPackages('not-a-token',m.fetcher),/token granular/);await assert.rejects(deleteBatch([entry('character-packs/a.CHA')],'not-a-token',()=>{},m.fetcher),/token granular/);assert.equal(m.log.length,0);});

function accessMock(status=201,auth=200,pat=token,blobSHA=SHA(9)){
 const calls=[];
 const fetcher=async(url,opts)=>{
  assert.equal(opts.headers.Authorization,'Bearer '+pat);
  assert.equal(opts.redirect,'error');
  assert.equal(opts.credentials,'omit');
  calls.push({url,method:opts.method,body:opts.body});
  const ok=json=>({ok:true,status:200,json:async()=>json});
  if(url==='https://api.github.com/user'){
   if(auth!==200)return {ok:false,status:auth};
   return ok({login:'test-owner'});
  }
  const p=url.split('/motor-peleas')[1];
  if(p==='/git/ref/heads/main')return ok({object:{sha:SHA(1)}});
  if(p==='/git/commits/'+SHA(1))return ok({tree:{sha:SHA(2)}});
  if(p==='/git/trees/'+SHA(2)+'?recursive=1')return ok({truncated:false,tree:[entry('character-packs/README.md',SHA(9)),entry('character-packs/Test.CHA',SHA(3))]});
  if(p==='/git/blobs/'+SHA(9))return ok({sha:SHA(9),encoding:'base64',content:'dGVz\ndA=='});
  if(p==='/git/blobs'){
   assert.deepEqual(JSON.parse(opts.body),{content:'dGVzdA==',encoding:'base64'});
   if(status!==201)return {ok:false,status};
   return ok({sha:blobSHA});
  }
  throw Error('Unexpected request '+url);
 };
 return {calls,fetcher};
}
test('token parser recognizes both personal token types and whitespace from paste',()=>{
 assert.equal(validToken(' Bearer '+token+'\n'),token);
 assert.equal(validToken('ghp_TESTClassic123'),'ghp_TESTClassic123');
 assert.throws(()=>validToken('https://github.com/settings/tokens'),/no reconocido/);
});
test('access verifies identity, main and a real write permission without changing refs',async()=>{
 const m=accessMock(),phases=[];
 const a=await verifyAccess(' Bearer '+token+'\n',x=>phases.push(x),m.fetcher);
 assert.equal(a.login,'test-owner');assert.equal(a.packages.length,1);assert.equal(a.token,token);
 assert.equal(phases.length,3);
 assert.deepEqual(m.calls.filter(x=>x.method!=='GET').map(x=>x.url),['https://api.github.com/repos/kina155000-del/motor-peleas/git/blobs']);
});
test('public read alone is not considered successful authentication: write denial or wrong SHA',async()=>{
 for(const status of [403,404,429]){
  const m=accessMock(status);
  await assert.rejects(verifyAccess(token,()=>{},m.fetcher),new RegExp('GitHub respondió '+status));
  assert.equal(m.calls.some(x=>x.method==='PATCH'),false);
 }
 const m=accessMock(201,200,token,SHA(7));
 await assert.rejects(verifyAccess(token,()=>{},m.fetcher),/confirmar el permiso/);
});
test('expired token fails at identity with useful diagnostic',async()=>{
 const m=accessMock(201,401);
 await assert.rejects(verifyAccess(token,()=>{},m.fetcher),/inválido, caducado o revocado/);
 assert.equal(m.calls.length,1);
});
test('classic PAT follows same verification and encrypt/decrypt flow',async()=>{
 const classic='ghp_TESTClassic123',m=accessMock(201,200,classic);
 assert.equal((await verifyAccess(classic,()=>{},m.fetcher)).login,'test-owner');
 const v=await encryptVault(classic,'mock long password');
 assert.equal(await decryptVault(v,'mock long password'),classic);
 assert.ok(!v.includes(classic));
});
test('network errors never display the token or send to another host',async()=>{
 await assert.rejects(verifyAccess(token,()=>{},async()=>{throw Error(token);}),e=>/No se pudo conectar/.test(e.message)&&!e.message.includes(token));
});
