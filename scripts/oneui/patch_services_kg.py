#!/usr/bin/env python3
# services.jar G990BXXSLIZH2 (dex 041 container): KnoxGuardSeService tidak pernah mengunci layar.
# Di vayu status KG "Error" (tidak ada TA Samsung) -> layar KNOXGUARD. Metode pengunci dibuat langsung kembali.
import struct,zlib,zipfile,sys
src,dst=sys.argv[1],sys.argv[2]
jar=bytearray(open(src,'rb').read()); info=zipfile.ZipFile(src).getinfo('classes.dex')
assert info.compress_type==0
lh=info.header_offset; n,m=struct.unpack('<HH',jar[lh+26:lh+30]); base=lh+30+n+m
RV2=bytes.fromhex('0e000000')        # return-void ; nop   (ganti instruksi 2 unit)
RV3=bytes.fromhex('0e0000000000')    # return-void ; nop ; nop (ganti const-string/jumbo 3 unit)
R0=bytes.fromhex('12000f00')        # const/4 v0,0 ; return v0
P={0x10b7f20:RV2,   # bindAndSetToLockScreen()V
   0x10b85fc:RV3,   # setRemoteLockToLockscreen(Z)V
   0x10b8870:RV2,   # setRemoteLockToLockscreen(...)V
   0x10b88dc:RV2,   # setRemoteLockToLockscreenWithSkipSupport(...)V
   0x10b7198:R0,   # lockScreen(...)I -> 0
   0x10b6cc8:R0}   # shouldBlockCustomRom()Z -> false
EXP={0x10b7f20:'6200',0x10b85fc:'1b00',0x10b8870:'6200',0x10b88dc:'6200',0x10b7198:'6201',0x10b6cc8:'6200'}
for co,new in P.items():
    a=base+co+16
    if jar[a:a+2].hex()!=EXP[co]: sys.exit(f"services.jar beda versi di {co:#x}: {jar[a:a+2].hex()}")
    jar[a:a+len(new)]=new
# checksum section dex yang berisi kode (section ke-2, offset 9874912)
for off in (0,9874912):
    s=base+off; fs=struct.unpack('<I',jar[s+32:s+36])[0]
    struct.pack_into('<I',jar,s+8,zlib.adler32(bytes(jar[s+12:s+fs]))&0xffffffff)
crc=zlib.crc32(bytes(jar[base:base+info.file_size]))&0xffffffff
jar[lh+14:lh+18]=struct.pack('<I',crc)
e=jar.rfind(b'PK\x05\x06'); p=struct.unpack('<I',jar[e+16:e+20])[0]
while jar[p:p+4]==b'PK\x01\x02':
    fl,xl,cl=struct.unpack('<HHH',jar[p+28:p+34])
    if jar[p+46:p+46+fl]==b'classes.dex': jar[p+16:p+20]=struct.pack('<I',crc)
    p+=46+fl+xl+cl
open(dst,'wb').write(jar)
