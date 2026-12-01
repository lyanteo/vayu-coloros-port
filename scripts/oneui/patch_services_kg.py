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
# LockSettingsService.setKnoxGuard(I,RemoteLockInfo)Z -> return true tanpa mengunci
SK=0x894f80
a=base+SK+16
if jar[a:a+6].hex()!='6e1012e50000': sys.exit("setKnoxGuard beda versi")
jar[a:a+6]=bytes.fromhex('12100f000000')   # const/4 v0,1 ; return v0 ; nop
# LockSettingsService.setRemoteLock(I,RemoteLockInfo)V: abaikan lockType 3 (KnoxGuard), sisanya tetap.
SR=0x89d284; c=base+SR
if jar[c:c+16+34].hex()!='03000300030001'+'00'+'374d8b0011000000'+'6e1012e500006e3002e510020e001b00061701001b01b1d7010071209c3a10000e00':
    sys.exit("setRemoteLock beda versi")
struct.pack_into('<H',jar,c,4)               # registers_size 3 -> 4 (param jadi v1..v3)
jar[c+16:c+16+34]=bytes.fromhex(
  '6e1012e50100'   # invoke-virtual {v1}, checkWritePermission
  '5230a429'       # iget v0, v3, RemoteLockInfo.lockType
  'd80000fd'       # add-int/lit8 v0, v0, -3
  '38000600'       # if-eqz v0, +6 -> u13 (return)
  '6e3002e52103'   # invoke-virtual {v1,v2,v3}, applyRemoteLock
  '0e00' '0e00'    # return-void ; return-void
  '000000000000')  # nop x3
t=c+16+34+2                                  # try_item (insns ganjil -> padding 2 byte)
if jar[t:t+8].hex()!='0300000003000100': sys.exit("try setRemoteLock beda")
jar[t:t+8]=bytes.fromhex('0900000003000100')  # try mencakup invoke applyRemoteLock (u9..u11)
h=t+8
if jar[h:h+5].hex()!='0101ef1407': sys.exit("handler setRemoteLock beda")
jar[h+4]=0x0d                                 # handler RemoteException -> u13 (return-void)
# DisplayManagerService lambda handleBrightnessAnimation: jangan buat token refresh rate "BrightnessAnim"
# (passive mode / min limit). Panel vayu berkedip tiap ganti mode refresh rate saat slider kecerahan digeser.
# sget-boolean v3, CoreRune.FW_VRR_REFRESH_RATE_TOKEN -> const/4 v3,0 ; nop
BA=base+0x5f83e0+16+0x278
if jar[BA:BA+8].hex()!='630381ab38036c00': sys.exit("handleBrightnessAnimation beda versi")
jar[BA:BA+4]=bytes.fromhex('12030000')
# LocalDisplayAdapter$BacklightAdapter.setBacklight: Samsung mengirim nilai >255 (backlight sampai 1.9 = HBM) langsung
# sebagai "color" ke HAL lampu. HAL lampu MIUI membaca warna RGB -> nilai >255 jadi hampir gelap -> kedip/tetap redup.
# Ganti: if (v>255) lewati -> if (v<=255) lanjut, selain itu v=255 (clamp) lalu susun warna seperti biasa.
BL=base+0x618f9c+16
if jar[BL+0x5a:BL+0x66].hex()!='1305ff0036540d00d544ff00': sys.exit("setBacklight beda versi")
jar[BL+0x5e:BL+0x66]=bytes.fromhex('3754030001540000')   # if-le v4,v5,+3 ; move v4,v5 ; nop
# Jalur HAL lampu MIUI memotong nilai jadi 8-bit (gigi gergaji, terang-redup tiap geser). Lewati HAL:
# tulis nilai 12-bit (v<<4) ke properti debug.tracing.screen_brightness; init (vayu_bl.rc) menuliskannya
# langsung ke /sys/class/backlight/panel0-backlight/brightness.
if jar[BL+0x66:BL+0x82].hex()!='e0050410150600ffb665e0060408b665b65412056e55b2db43551e03': sys.exit("setBacklight(2) beda versi")
jar[BL+0x66:BL+0x80]=bytes.fromhex(
    'e0040404'          # shl-int/lit8 v4, v4, 4
    '71109df40400'      # invoke-static {v4}, Integer.toString(I)
    '0c04'              # move-result-object v4
    '1b05b3c10100'      # const-string/jumbo v5, "debug.tracing.screen_brightness"
    '71208b334500'      # invoke-static {v5, v4}, SystemProperties.set
    '0000')             # nop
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
