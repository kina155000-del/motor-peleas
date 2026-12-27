/* Game runtime assets are only staged after Godot checks the official ZIP SHA.
 * This script never fetches or installs third-party executable code on its own. */
(() => {
  const scope = new URL('./',window.location.href).href;
  const prefix = 'fightclash-engine:' + scope + ':';
  const meta = prefix + 'active';
  const marker = new URL('__fc_engine_active__',scope).href;
  const types = {
    'index.html':'text/html; charset=utf-8','index.js':'application/javascript',
    'index.wasm':'application/wasm','index.pck':'application/octet-stream',
    'index.png':'image/png','index.icon.png':'image/png','index.apple-touch-icon.png':'image/png',
    'index.audio.worklet.js':'application/javascript','index.audio.position.worklet.js':'application/javascript',
    'fc-engine-web.js':'application/javascript'
  };
  let key, cache, pieces = [], current = '', committing=false, committed=false;
  let registration = null;
  if ('serviceWorker' in navigator && 'caches' in window && window.isSecureContext) {
    registration = navigator.serviceWorker.register(new URL('fc-engine-sw.js',scope),{scope}).catch(() => null);
  }
  window.fcEngineCanApply = () => !!registration;
  window.fcEngineLink = url => {
    if (!/^https:\/\/github\.com\/kina155000-del\/motor-peleas\/releases\/download\/release-[1-9][0-9]*\/FightCha-web\.zip$/.test(url)) return false;
    const overlay=document.createElement('div');
    overlay.style.cssText='position:fixed;inset:0;background:#080d19e8;color:white;display:grid;place-items:center;z-index:2147483647;font:20px system-ui';
    const box=document.createElement('div');box.style.cssText='max-width:80vw;padding:25px;background:#1b2940;border-radius:12px;text-align:center';
    const title=document.createElement('p');title.textContent='Descarga oficial del motor. Luego selecciona el ZIP dentro del juego.';
    const link=document.createElement('a');link.href=url;link.target='_blank';link.rel='noopener noreferrer';link.textContent='Descargar ZIP';link.style.cssText='color:#8bf7e3;margin:12px;display:inline-block';
    const close=document.createElement('button');close.textContent='Volver al juego';close.style.cssText='padding:12px;font:inherit';
    const finish=()=>{overlay.remove();document.querySelector('canvas')?.focus();};
    close.addEventListener('click',finish);link.addEventListener('click',()=>setTimeout(finish,100));
    overlay.addEventListener('keydown',e=>{if(e.key==='Escape')finish();});
    box.append(title,link,close);overlay.append(box);document.body.append(overlay);link.focus();
    return true;
  };
  window.fcEngineBegin = async (tag,cb) => {
    try {
      if (!/^release-[1-9][0-9]{0,9}$/.test(tag) || !registration || !(await registration)) throw Error('Almacenamiento web no disponible');
      await navigator.serviceWorker.ready;
      key = prefix+'version-'+tag+'-'+Date.now();
      committing=false;committed=false;
      cache = await caches.open(key);
      cb(true,'');
    } catch(e) { cb(false,String(e)); }
  };
  window.fcEngineAppend = (name,b64) => {
    try {
      if (!cache || !Object.hasOwn(types,name) || (current && current!==name)) return false;
      current = name;
      const decoded = atob(b64);
      const bytes = new Uint8Array(decoded.length);
      for(let i=0;i<decoded.length;i++) bytes[i]=decoded.charCodeAt(i);
      pieces.push(bytes);
      return true;
    } catch(_) { return false; }
  };
  window.fcEngineFinishFile = async (name,cb) => {
    try {
      if (!cache || current!==name || !pieces.length) throw Error('Archivo incompleto');
      await cache.put(new URL(name,scope),new Response(new Blob(pieces,{type:types[name]}),{headers:{'Content-Type':types[name]}}));
      pieces=[];current='';
      cb(true,'');
    } catch(e) { cb(false,String(e)); }
  };
  window.fcEngineCommit = async (cb) => {
    try {
      if (!cache || !key || committing || committed) throw Error('Sin caché de actualización');
      committing=true;
      for (const name of ['index.html','index.js','index.wasm','index.pck','index.audio.worklet.js','index.audio.position.worklet.js','fc-engine-web.js'])
        if (!(await cache.match(new URL(name,scope)))) throw Error('Falta '+name);
      const previous = await caches.open(meta);
      const oldResponse = await previous.match(marker);
      const old = oldResponse ? await oldResponse.text() : '';
      await previous.put(marker,new Response(key));
      committed=true;committing=false;
      cb(true,'');
      // Housekeeping is best-effort after the atomic pointer is committed.
      // A cleanup error must never turn an installed release into a failure.
      try {
        for (const name of await caches.keys())
          if (name.startsWith(prefix+'version-') && name!==key && name!==old) await caches.delete(name);
      } catch (_) {}
    } catch(e) { committing=false;cb(false,String(e)); }
  };
  window.fcEngineAbort = () => {
    // An in-flight pointer write may already have succeeded. Never delete
    // that cache merely because the caller timed out or navigated away.
    if(committing || committed) return;
    if(key) caches.delete(key);
    key=null;cache=null;pieces=[];current='';
  };
})();
