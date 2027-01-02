from pathlib import Path
import json, hashlib, zipfile, io, struct, sys
stage=Path(__file__).resolve().parent
root=Path(sys.argv[1]).resolve()
db=json.loads((stage/'metadata.json').read_text())
def sha(b): return hashlib.sha256(b).hexdigest()
def raw(z,b,f):
 i=z.getinfo(f); a,c=struct.unpack_from('<HH',b,i.header_offset+26); p=i.header_offset+30+a+c
 return b[p:p+i.compress_size]
for name,m in db.items():
 p=root/'character-packs'/name
 original=p.read_bytes()
 literal=(stage/(name+'.literal')).read_bytes()
 assert sha(original)==m['source_sha256'],name
 assert sha(literal)==m['literal_sha256'],name
 target=b''.join((original if op=='original' else literal)[a:b] for op,a,b in m['ops'])
 assert len(target)==m['target_size'] and len(target)<100_000_000
 assert sha(target)==m['target_sha256']
 with zipfile.ZipFile(io.BytesIO(original)) as z1, zipfile.ZipFile(io.BytesIO(target)) as z2:
  assert z2.testzip() is None and set(z1.namelist())==set(z2.namelist())
  changed={f for f in z1.namelist() if z1.read(f)!=z2.read(f)}
  path=json.loads(z1.read('character.json'))['portrait']
  assert changed=={path,'manifest.json'},changed
  old=json.loads(z1.read('manifest.json')); new=json.loads(z2.read('manifest.json'))
  assert old['version']!=new['version']
  old['version']=new['version']
  assert old==new
  for f in z1.namelist():
   if f not in changed: assert raw(z1,original,f)==raw(z2,target,f),f
  print(name,new['version'],sha(target),len(z1.namelist())-2,'raw ZIP entries identical',flush=True)
 p.write_bytes(target)
p=root/'characters/tutorial_dummy/assets/colors/yellow.webp'
original=p.read_bytes()
assert hashlib.sha1(('blob %d\0'%len(original)).encode()+original).hexdigest()=='4b1975996b6477e380465ecdc159ff809a9db7fc'
b=(stage/'yellow.webp').read_bytes()
assert sha(b)=='72835c42a7e5ca2db0505661cfbbb715483a966a1befad9b49e4de9ec8eef603'
p.write_bytes(b)
