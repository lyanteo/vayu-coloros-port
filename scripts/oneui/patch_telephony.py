#!/usr/bin/env python3
# telephony-common.jar G990BXXSLIZH2: RIL.getModemService() "default" -> "qcom".
# Samsung memakai "default" sebagai tanda modem asli -> UiccController memanggil HAL radio Samsung (SEH) yang
# tidak ada di vayu -> SIM tidak terbaca. Dengan nilai lain dipakai jalur AOSP IRadio (qcrild vayu).
# Ditulis langsung di dalam jar (classes.dex tersimpan tanpa kompresi), CRC zip + checksum dex diperbarui.
import struct,zlib,hashlib,zipfile,sys
src,dst=sys.argv[1],sys.argv[2]
jar=bytearray(open(src,'rb').read()); info=zipfile.ZipFile(src).getinfo('classes.dex')
lh=info.header_offset; n,m=struct.unpack('<HH',jar[lh+26:lh+30]); data=lh+30+n+m
dex=bytearray(jar[data:data+info.file_size])
A=0x16d4b4+0x12  # RIL.getModemService: const-string v0, "default"
if dex[A:A+4]!=bytes.fromhex('1a00677b'): sys.exit("telephony-common beda versi")
dex[A+2:A+4]=struct.pack('<H',0xbf6c)  # string "qcom"
# ServiceStateTracker.pollStateInternal: lewati polling registrasi transport WLAN (IWLAN). Layanan
# vendor.qti.iwlan di vendor MIUI terhubung tapi tidak pernah menjawab (HAL IIWlan tidak ada) ->
# "Poll ServiceState done" tidak pernah terjadi -> sinyal tidak muncul. if-eqz v6 -> goto.
B=0x1d3c44+16+0x152
if dex[B:B+4]!=bytes.fromhex('38061b00'): sys.exit("pollStateInternal beda versi")
dex[B:B+4]=bytes.fromhex('29001b00')
# GsmCdmaPhone.isUiccApplicationsEnabled(): HAL radio 1.4 vayu tidak mendukung areUiccApplicationsEnabled
# (butuh 1.5) -> nilai null -> false -> SubscriptionManagerService.isSubscriptionEnabled false ->
# PhoneSwitcher "active but not enabled subscription" -> data seluler tidak pernah dinyalakan. null -> true.
C=0x112030+16+0x8
if dex[C:C+2]!=bytes.fromhex('1200'): sys.exit("isUiccApplicationsEnabled beda versi")
dex[C:C+2]=bytes.fromhex('1210')
# RILUtils.convertToHalDataProfileWithCid14: Samsung menyandikan cid ke profileId (cid<<11, mis. 12288)
# untuk RIL Samsung. qcrild vayu membacanya sebagai profil modem OEM -> "ProfileId based Bringup" dengan
# indeks profil sampah (228/433/24) -> INVALID_PROFILE_ID (235) -> data seluler tidak pernah tersambung.
# Kembalikan perilaku AOSP: persistent ? getProfileId() : -1 (qcrild mencari profil berdasar APN).
D=0x1629c8+16+0xe6
if dex[D:D+24]!=bytes.fromhex('6e10250d02000a016e101d0d02000a027120612b21000a02'): sys.exit("WithCid14 beda versi")
dex[D:D+24]=bytes.fromhex('55018101380107006e10250d02000a02280212f200000000')
dex[12:32]=hashlib.sha1(dex[32:]).digest(); dex[8:12]=struct.pack('<I',zlib.adler32(bytes(dex[12:]))&0xffffffff)
jar[data:data+len(dex)]=dex; crc=zlib.crc32(bytes(dex))&0xffffffff; jar[lh+14:lh+18]=struct.pack('<I',crc)
e=jar.rfind(b'PK\x05\x06'); p=struct.unpack('<I',jar[e+16:e+20])[0]
while jar[p:p+4]==b'PK\x01\x02':
    fl,xl,cl=struct.unpack('<HHH',jar[p+28:p+34])
    if jar[p+46:p+46+fl]==b'classes.dex': jar[p+16:p+20]=struct.pack('<I',crc)
    p+=46+fl+xl+cl
open(dst,'wb').write(jar)
