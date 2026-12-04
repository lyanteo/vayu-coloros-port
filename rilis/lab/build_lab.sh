#!/bin/bash
# vayu Lab 6.76: framework.jar (spoof per aplikasi) + services.jar (downgrade) + SecSettings (menu vayu Lab + banner 6.75).
# Butuh di $W: framework_stok.jar, SecSettings.apk, ss675_ekor.bin.  Hasil: $OUT/*.zip
set -euo pipefail
R=$(cd "$(dirname "$0")/.." && pwd); L=$R/lab; A=$R/about; W=${W:-/tmp/lab}; OUT=${OUT:-/tmp/lab_out}
SDK=${ANDROID_HOME:-/usr/local/lib/android/sdk}; AJ=$SDK/platforms/android-35/android.jar
D8=$(ls -d $SDK/build-tools/*/ | sort -V | tail -1)d8
export JAVA_TOOL_OPTIONS="-Xmx6g"
mkdir -p $W $OUT; cd $W

########## 1) framework.jar ##########
FT=$L/fw_tail_f03fe4b8.bin
python3 - $FT framework_stok.jar > fw_cek.txt <<'PY'
import struct,sys,zipfile,zlib
t=open(sys.argv[1],'rb').read(); e=t.rfind(b'PK\x05\x06'); n,cs,co=struct.unpack('<HII',t[e+10:e+20]); cd=t[e-cs:e]; p=0; u={}
while p<len(cd):
    fl,xl,cl=struct.unpack('<HHH',cd[p+28:p+34]); u[cd[p+46:p+46+fl].decode()]=struct.unpack('<I',cd[p+16:p+20])[0]; p+=46+fl+xl+cl
z=zipfile.ZipFile(sys.argv[2])
for i in z.infolist():
    if i.filename.endswith('.dex'): print(i.filename, 'SAMA' if u.get(i.filename)==i.CRC else 'BEDA')
PY
cat fw_cek.txt
python3 -c "import zipfile,sys
for j in sys.argv[1:]:
  z=zipfile.ZipFile(j)
  for i in z.infolist():
    if i.filename.endswith('.dex'): d=z.open(i).read(112); print(j,i.filename,d[:8],int.from_bytes(d[32:36],'little'),i.file_size)" framework_stok.jar
AT="java -Xmx6g -jar ${APKTOOL_JAR:-$HOME/bin/apktool.jar}"
rm -rf fwa; $AT d -r -f -o fwa framework_stok.jar >/dev/null
ls -d fwa/smali*
IS=$(find fwa -path '*/android/app/Instrumentation.smali' | head -1); [ -n "$IS" ] || { echo "Instrumentation tidak ketemu"; exit 1; }
SD=$(echo "$IS" | sed 's#^fwa/##; s#/.*##'); [ "$SD" = smali ] && DX=classes.dex || DX=${SD#smali_}.dex
echo "Instrumentation di $DX ($SD)"; grep -qx "$DX SAMA" fw_cek.txt || { echo "::error::$DX di HP beda dari firmware stok"; exit 1; }
python3 - "$IS" <<'PY'
import sys,re
p=sys.argv[1]; s=open(p).read()
mm=re.search(r'\n\.method [^\n]*newApplication\(Ljava/lang/ClassLoader;Ljava/lang/String;Landroid/content/Context;\)Landroid/app/Application;\n',s)
if not mm: print([l for l in s.split('\n') if 'newApplication' in l]); sys.exit(1)
print(mm.group(0).strip()); a=mm.start()+1; b=s.index('.end method',a); m=s[a:b]
lines=m.split('\n'); 
for i,l in enumerate(lines):
    if re.match(r'^    [a-z]',l) and not l.strip().startswith('.'): break
lines.insert(i,'    invoke-static/range {p3 .. p3}, Lcom/android/internal/vayu/VayuSpoof;->apply(Landroid/content/Context;)V\n')
open(p,'w').write(s[:a]+'\n'.join(lines)+s[b:]); print('hook Instrumentation ok')
PY
$AT b -f -o fw_build.jar fwa >/dev/null
cp fwa/build/apk/$DX fw_new.dex; ls -l fw_new.dex
NDEX=$(unzip -Z1 framework_stok.jar | grep -c '^classes[0-9]*\.dex$')
rm -rf fwa fwc fwd7 stubcls; mkdir -p fwc fwd7 stubcls
javac -source 8 -target 8 -nowarn -bootclasspath $AJ -d stubcls $L/stub/android/os/SystemProperties.java
javac -source 8 -target 8 -nowarn -bootclasspath $AJ -cp stubcls -d fwc $L/fw/com/android/internal/vayu/VayuSpoof.java
$D8 --min-api 30 --lib $AJ --output fwd7 fwc/com/android/internal/vayu/*.class
N7=classes$(( NDEX + 1 )).dex; echo "dex baru: $N7"
read FW_NCUT FW_TAILMD5 _ < <(python3 $L/jartail.py $FT fw_ekor_baru.bin $DX=fw_new.dex $N7=fwd7/classes.dex)
python3 -c "import struct,sys;t=open(sys.argv[1],'rb').read();e=t.rfind(b'PK\x05\x06');cs=struct.unpack('<I',t[e+12:e+16])[0];open('fw_ekor_asli.bin','wb').write(t[e-cs:])" $FT
echo "FW NCUT=$FW_NCUT ekor=$FW_TAILMD5"

########## 2) services.jar (downgrade) ##########
gunzip -c $L/bahan/services_asli.jar.gz > services_asli.jar
python3 - <<'PY'
d=bytearray(open('services_asli.jar','rb').read())
for off,b in [(14,b'\x81\x85\x48\xfe'),(9874964,b'\x89\x88\xc8\xdc'),(13956040,b'\x12'),(13978900,b'\x12'),(25376026,b'\x81\x85\x48\xfe')]: d[off:off+len(b)]=b
open('services670.jar','wb').write(d)
PY
[ "$(md5sum < services670.jar | cut -c1-32)" = 63bfaf7c6cfce63957f8faf4c18417e6 ] || { echo "rakit 6.70 gagal"; exit 1; }
rm -rf ssm; $AT d -r -f -o ssm services670.jar >/dev/null
python3 - ssm <<'PY'
import sys,os,re
n=0
for root,_,fs in os.walk(sys.argv[1]):
    for f in fs:
        p=os.path.join(root,f); s=open(p).read()
        if '.method' not in s or ' checkDowngrade(' not in s: continue
        out=[]; i=0; ch=False
        for m in re.finditer(r'\.method [^\n]* checkDowngrade\([^\n]*\)V\n(.*?)\.end method', s, re.S):
            body=m.group(0)
            lm=re.search(r'\n    \.locals (\d+)\n', body)
            if not lm: print('lewat (registers):',p); continue
            loc=max(2,int(lm.group(1)))
            body=body.replace(lm.group(0), '\n    .locals %d\n'%loc,1)
            ls=body.split('\n')
            for k,l in enumerate(ls):
                if re.match(r'^    [a-z]',l) or re.match(r'^    :',l): break
            ins=['    const-string v0, "persist.sys.vayu.downgrade"','    const/4 v1, 0x0',
                 '    invoke-static {v0, v1}, Landroid/os/SystemProperties;->getBoolean(Ljava/lang/String;Z)Z',
                 '    move-result v0','    if-eqz v0, :vayu_dg_lanjut','    return-void','    :vayu_dg_lanjut','']
            ls[k:k]=ins; nb='\n'.join(ls)
            s=s.replace(m.group(0),nb,1); ch=True; n+=1; print('patch:',p,m.group(0).split('\n')[0])
        if ch: open(p,'w').write(s)
print('total',n); assert n>0
PY
$AT b -f -o sv_build.jar ssm >/dev/null
ls -l ssm/build/apk/*.dex; SVREP=""; for d in ssm/build/apk/classes*.dex; do SVREP="$SVREP $(basename $d)=$d"; done
read SV_NCUT SV_TAILMD5 _ < <(python3 $L/jartail.py services670.jar sv_ekor_baru.bin $SVREP)
tail -c +$((SV_NCUT+1)) services670.jar > sv_ekor_asli.bin
SV_BARU=$( { head -c $SV_NCUT services670.jar; cat sv_ekor_baru.bin; } | md5sum | cut -c1-32)
{ head -c $SV_NCUT services670.jar; cat sv_ekor_baru.bin; } > sv676.jar
python3 -c "import zipfile;z=zipfile.ZipFile('sv676.jar');assert z.testzip() is None;print('services ok')"
echo "SV NCUT=$SV_NCUT baru=$SV_BARU"

########## 3) SecSettings (banner + vayu Lab) ##########
unzip -o -q SecSettings.apk classes4.dex AndroidManifest.xml res/xml/sec_top_level_settings.xml
rm -rf sm4; baksmali d classes4.dex -o sm4
F=sm4/com/samsung/android/settings/deviceinfo/aboutphone/DeviceInfoHeaderPreferenceController.smali
python3 - "$F" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
a=s.index('.method public final displayPreference('); b=s.index('.end method',a); m=s[a:b]
key='    new-instance v2, Lcom/android/settingslib/widget/LayoutPreference;'
assert m.count(key)==1
m=m.replace(key,'    invoke-static {v1}, Lcom/vayu/about/ColorAbout;->apply(Landroid/view/View;)V\n\n'+key)
open(p,'w').write(s[:a]+m+s[b:]); print('hook about ok')
PY
smali a sm4 -o classes4.new.dex --api 34
rm -rf cls d5; mkdir -p cls d5
javac -source 8 -target 8 -nowarn -bootclasspath $AJ -d cls $(find $R/../scripts/oneui/about/com -name '*.java')
$D8 --min-api 30 --lib $AJ --output d5 $(find cls -name '*.class')
mv d5/classes.dex classes5.dex
python3 $L/mk_manifest2.py AndroidManifest.xml AM.new.xml com.vayu.about.BannerEditor com.vayu.lab.LabActivity
python3 $L/mk_toplevel.py res/xml/sec_top_level_settings.xml tl.new.xml
python3 $A/rebuild2.py SecSettings.apk ss676.apk classes4.dex=classes4.new.dex classes5.dex=classes5.dex AndroidManifest.xml=AM.new.xml res/layout/sec_homepage_preference.xml=$R/row671.xml res/xml/sec_top_level_settings.xml=tl.new.xml
python3 -c "import zipfile;z=zipfile.ZipFile('ss676.apk');assert z.testzip() is None;print('apk ok')"
SS_NCUT=114098176
python3 -c "import sys;a=open('SecSettings.apk','rb').read(int(sys.argv[1]));b=open('ss676.apk','rb').read(int(sys.argv[1]));assert a==b" $SS_NCUT
tail -c +$((SS_NCUT+1)) ss676.apk > ss_ekor_baru.bin
SS_BARU=$(md5sum < ss676.apk | cut -c1-32)
SS_675=$( { head -c $SS_NCUT SecSettings.apk; cat ss675_ekor.bin; } | md5sum | cut -c1-32)
[ "$SS_675" = 6b68724110eaf3fe344c6dfd1e748229 ] || { echo "ekor 6.75 tidak cocok: $SS_675"; md5sum SecSettings.apk ss675_ekor.bin; ls -l SecSettings.apk ss675_ekor.bin; exit 1; }
echo "SS baru=$SS_BARU"

########## 4) zip OrangeFox ##########
for m in pasang batal; do
  Z=$W/z_$m; rm -rf $Z; mkdir -p $Z/META-INF/com/google/android $Z/vayu
  { echo '#!/sbin/sh'; echo "MODE=$m"; cat $R/ub/common.sh $R/ub/u676.sh; } | sed \
   -e "s/@FW_NCUT@/$FW_NCUT/; s/@FW_TAIL@/$FW_TAILMD5/; s/@SV_NCUT@/$SV_NCUT/; s/@SV_BARU@/$SV_BARU/; s/@SS_BARU@/$SS_BARU/; s/@FW_N7@/$N7/" \
   > $Z/META-INF/com/google/android/update-binary
  echo '#MAGISK' > $Z/META-INF/com/google/android/updater-script
  cp fw_ekor_baru.bin fw_ekor_asli.bin sv_ekor_baru.bin sv_ekor_asli.bin ss_ekor_baru.bin $Z/vayu/
  cp ss675_ekor.bin $Z/vayu/ss_ekor_675.bin
  n=OneUI8_vayu_patch6.76_vayulab.zip; [ $m = batal ] && n=pembatal_6.76_vayulab.zip
  (cd $Z && zip -q -r -9 $OUT/$n .)
done
ls -l $OUT; md5sum $OUT/*.zip
