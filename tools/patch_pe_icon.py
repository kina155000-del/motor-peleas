#!/usr/bin/env python3
"""Replace the Godot PE launcher icon in-place before optional code signing.

No Wine/rcedit, no section growth, no overlay rewrites. Validate every planned
write and retain the exact offsets of the embedded Godot PCK. Fail safely on
a signed executable or an incompatible template.
"""
from __future__ import annotations
import argparse
import hashlib
import mmap
from pathlib import Path
import struct


def u16(buf, off): return struct.unpack_from("<H",buf,off)[0]
def u32(buf, off): return struct.unpack_from("<I",buf,off)[0]


def read_ico(path):
    raw=Path(path).read_bytes()
    reserved,kind,count=struct.unpack_from("<HHH",raw)
    if reserved or kind!=1 or not 1<=count<=32 or len(raw)<6+16*count:
        raise ValueError("Invalid ICO directory")
    out={}
    for i in range(count):
        w,h,col,res,planes,bpp,n,off=struct.unpack_from("<BBBBHHII",raw,6+16*i)
        size=(w or 256,h or 256)
        if size in out or not n or off<6+16*count or off+n>len(raw):
            raise ValueError("Invalid ICO image")
        data=raw[off:off+n]
        # Generated assets are 32-bit DIB or PNG; validate real dimensions.
        if data.startswith(b"\x89PNG\r\n\x1a\n"):
            if len(data)<24 or struct.unpack_from(">II",data,16)!=size:
                raise ValueError("PNG dimensions mismatch")
        else:
            if len(data)<40 or (u32(data,0),u32(data,4),u32(data,8),u16(data,14))!=(40,size[0],size[1]*2,32):
                raise ValueError("DIB dimensions mismatch")
        out[size]=(planes,bpp,data)
    return out


class PE:
    def __init__(self,b):
        self.b=b
        if b[:2]!=b"MZ": raise ValueError("Not a Windows executable")
        pe=u32(b,0x3c)
        if b[pe:pe+4]!=b"PE\0\0": raise ValueError("Missing PE signature")
        nsec=u16(b,pe+6); opt_size=u16(b,pe+20); opt=pe+24
        magic=u16(b,opt)
        dirs=opt+(112 if magic==0x20b else 96 if magic==0x10b else 0)
        if dirs==opt or dirs+8*5>opt+opt_size: raise ValueError("Unsupported PE header")
        self.security=struct.unpack_from("<II",b,dirs+8*4)
        rva,n=struct.unpack_from("<II",b,dirs+8*2)
        if not rva or n<16: raise ValueError("Missing icon resource directory")
        self.sections=[]
        for i in range(nsec):
            off=opt+opt_size+40*i
            name=b[off:off+8].rstrip(b"\0")
            virtual,va,raw_size,raw_off=struct.unpack_from("<IIII",b,off+8)
            self.sections.append((name,va,max(virtual,raw_size),raw_off,raw_size))
        self.base=self.map(rva,n,True);self.end=self.base+n
        if self.end>len(b): raise ValueError("Resource directory outside executable")

    def map(self,rva,n,rsrc=False):
        for name,va,virt,raw,raw_size in self.sections:
            if rsrc and name!=b".rsrc": continue
            if va<=rva and rva-va+n<=min(virt,raw_size):
                return raw+rva-va
        raise ValueError("Unmapped PE resource")

    def at(self,rel,n):
        off=self.base+rel
        if rel<0 or off+n>self.end: raise ValueError("Bad resource directory offset")
        return off

    def entries(self,rel):
        b=self.b; off=self.at(rel,16)
        count=u16(b,off+12)+u16(b,off+14)
        if count>4096: raise ValueError("Too many entries")
        self.at(rel,16+8*count)
        for i in range(count):
            name,target=struct.unpack_from("<II",b,off+16+i*8)
            if name&0x80000000:
                k=name&0x7fffffff; pos=self.at(k,2); count2=u16(b,pos)
                name=bytes(b[self.at(k+2,count2*2):self.at(k+2,count2*2)+count2*2]).decode("utf-16-le")
            yield name,target&0x7fffffff,bool(target&0x80000000)

    def leaves(self,kind):
        out=[]
        for typ,t,sub in self.entries(0):
            if typ!=kind: continue
            if not sub: raise ValueError("Expected type table")
            for rid,r,sub2 in self.entries(t):
                if not sub2: raise ValueError("Expected name table")
                for lang,k,sub3 in self.entries(r):
                    if sub3: raise ValueError("Expected language leaf")
                    ent=self.at(k,16)
                    rva,n,code,res=struct.unpack_from("<IIII",self.b,ent)
                    off=self.map(rva,n,True)
                    if off<self.base or off+n>self.end: raise ValueError("Icon outside resource range")
                    out.append((rid,lang,ent,off,n))
        return out


def plan(b,ico,verify=False):
    p=PE(b)
    if not verify and p.security[1]: raise ValueError("Refusing to alter a signed executable")
    icons={(rid,lang):(ent,off,n) for rid,lang,ent,off,n in p.leaves(3)}
    groups=p.leaves(14)
    if not groups: raise ValueError("No RT_GROUP_ICON in template")
    writes={}; referenced=set()
    for _,lang,_,go,gn in groups:
        res,kind,count=struct.unpack_from("<HHH",b,go)
        if res or kind!=1 or not count or gn!=6+14*count: raise ValueError("Unexpected group icon layout")
        for i in range(count):
            pos=go+6+14*i
            w,h,colors,rsv,planes,depth,old_n,rid=struct.unpack_from("<BBBBHHIH",b,pos)
            size=(w or 256,h or 256); key=(rid,lang)
            if key not in icons or size not in ico: raise ValueError(f"Unsupported icon slot {size}")
            ent,off,capacity=icons[key]
            new_planes,new_depth,data=ico[size]
            if old_n!=capacity: raise ValueError("Group icon size differs from resource declaration")
            if verify:
                if old_n!=len(data) or bytes(b[off:off+old_n])!=data or planes!=new_planes or depth!=new_depth:
                    raise ValueError(f"Wrong embedded icon {size}")
            else:
                if len(data)>capacity: raise ValueError(f"Icon {size} exceeds existing slot {capacity}")
                writes[(off,capacity)]=data+b"\0"*(capacity-len(data))
                writes[(ent+4,4)]=struct.pack("<I",len(data))
                writes[(pos+4,8)]=struct.pack("<HHI",new_planes,new_depth,len(data))
            referenced.add(key)
    if referenced!=set(icons): raise ValueError("Unreferenced icon resources")
    ordered=sorted(writes.items())
    for ((off,n),data) in ordered:
        if len(data)!=n or not(p.base<=off<=p.end-n):raise ValueError("Unsafe write")
    for ((off,n),_),((nxt,_),_) in zip(ordered,ordered[1:]):
        if off+n>nxt:raise ValueError("Overlapping icon writes")
    return p,ordered,len(referenced)


def non_resource_digest(b,p):
    h=hashlib.sha256()
    with memoryview(b) as view:
        h.update(view[:p.base]);h.update(view[p.end:])
    return h.digest()

def apply(exe,icon,verify=False):
    images=read_ico(icon)
    with Path(exe).open("rb" if verify else "r+b") as f:
        with mmap.mmap(f.fileno(),0,access=mmap.ACCESS_READ if verify else mmap.ACCESS_WRITE) as b:
            p,writes,count=plan(b,images,verify)
            if not verify:
                # For additional assurance, everything outside .rsrc (including
                # Godot's embedded PCK) is bit-for-bit unchanged.
                before=non_resource_digest(b,p)
                for ((off,n),data) in writes:b[off:off+n]=data
                if before!=non_resource_digest(b,p):raise ValueError("Non-icon data changed")
                plan(b,images,True);b.flush()
    print(f"PE ICON {'VERIFIED' if verify else 'PATCHED'}: {exe}, {count} resource sizes")


if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("exe",type=Path);ap.add_argument("ico",type=Path);ap.add_argument("--verify",action="store_true")
    a=ap.parse_args();apply(a.exe,a.ico,a.verify)
