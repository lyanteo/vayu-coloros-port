#!/usr/bin/env python3
# framework.jar G990BXXSLIZH2: SignalStrength.getVendorLevel() -> getLevel().
# Samsung menghitung bar sinyal dari SignalBarInfo + mPrimaryRadioTechnology yang diisi RIL Samsung (SEH);
# di vayu (RIL Qualcomm AOSP) keduanya kosong -> "getVendorLevel - Invalid radio technology: 0" -> bar 0.
# Level AOSP (dari RSRP/RSSI) dipakai sebagai gantinya.
import struct,zlib,hashlib,zipfile,sys
src,dst=sys.argv[1],sys.argv[2]
jar=bytearray(open(src,'rb').read()); info=zipfile.ZipFile(src).getinfo('classes4.dex')
assert info.compress_type==0
lh=info.header_offset; n,m=struct.unpack('<HH',jar[lh+26:lh+30]); data=lh+30+n+m
dex=bytearray(jar[data:data+info.file_size])
A=0x1e231c+16
if dex[A:A+12].hex()!='54307a173800550052317917': sys.exit("framework.jar beda versi")
dex[A:A+12]=bytes.fromhex('6e10642003000a030f030000')  # invoke-virtual {v3} getLevel; move-result v3; return v3; nop
dex[12:32]=hashlib.sha1(dex[32:]).digest(); dex[8:12]=struct.pack('<I',zlib.adler32(bytes(dex[12:]))&0xffffffff)
jar[data:data+len(dex)]=dex; crc=zlib.crc32(bytes(dex))&0xffffffff; jar[lh+14:lh+18]=struct.pack('<I',crc)
e=jar.rfind(b'PK\x05\x06'); p=struct.unpack('<I',jar[e+16:e+20])[0]
while jar[p:p+4]==b'PK\x01\x02':
    fl,xl,cl=struct.unpack('<HHH',jar[p+28:p+34])
    if jar[p+46:p+46+fl]==b'classes4.dex': jar[p+16:p+20]=struct.pack('<I',crc)
    p+=46+fl+xl+cl
open(dst,'wb').write(jar)
