#!/bin/bash
# Rakit SecSettings 6.73 (6.71 layout + About banner/editor) + zip OrangeFox. Butuh: $W/SecSettings.apk, android.jar, d8, smali/baksmali
set -euo pipefail
R=$(cd "$(dirname "$0")/.." && pwd); A=$R/about; W=${W:-/tmp/ab}; OUT=${OUT:-/tmp/ab_out}
SDK=${ANDROID_HOME:-/usr/local/lib/android/sdk}; AJ=$SDK/platforms/android-35/android.jar
D8=$(ls -d $SDK/build-tools/*/ | sort -V | tail -1)d8
mkdir -p $W $OUT; cd $W
unzip -o -q SecSettings.apk classes4.dex AndroidManifest.xml
# 1) hook ColorAbout.apply(header) di displayPreference
rm -rf sm4; baksmali d classes4.dex -o sm4
F=sm4/com/samsung/android/settings/deviceinfo/aboutphone/DeviceInfoHeaderPreferenceController.smali
python3 - "$F" <<'PY'
import sys,re
p=sys.argv[1]; s=open(p).read()
a=s.index('.method public final displayPreference('); b=s.index('.end method',a)
m=s[a:b]
key='    new-instance v2, Lcom/android/settingslib/widget/LayoutPreference;'
hdr='iget-object v1, v1, Lcom/samsung/android/settings/deviceinfo/aboutphone/DeviceInfoHeader;->mHeaderView:Landroid/view/View;'
assert m.count(key)==1 and hdr in m[:m.index(key)]
m=m.replace(key,'    invoke-static {v1}, Lcom/vayu/about/ColorAbout;->apply(Landroid/view/View;)V\n\n'+key)
open(p,'w').write(s[:a]+m+s[b:]); print('hook ok')
PY
smali a sm4 -o classes4.new.dex --api 34
# 2) kode baru -> classes5.dex
rm -rf cls d5; mkdir -p cls d5
javac -source 8 -target 8 -nowarn -bootclasspath $AJ -d cls $R/../scripts/oneui/about/com/vayu/about/*.java
$D8 --min-api 30 --lib $AJ --output d5 $(find cls -name '*.class')
mv d5/classes.dex classes5.dex
# 3) manifest + 4) rakit APK
python3 $A/mk_manifest.py AndroidManifest.xml AM.new.xml
python3 $A/rebuild2.py SecSettings.apk ss673.apk classes4.dex=classes4.new.dex classes5.dex=classes5.dex AndroidManifest.xml=AM.new.xml res/layout/sec_homepage_preference.xml=$R/row671.xml
python3 $R/rebuild_apk.py SecSettings.apk ss671.apk res/layout/sec_homepage_preference.xml=$R/row671.xml
python3 -c "import zipfile,sys;z=zipfile.ZipFile(sys.argv[1]);assert z.testzip() is None;print('zip ok',len(z.namelist()))" ss673.apk
NCUT=$(python3 - <<'PY'
import struct
d=open('SecSettings.apk','rb').read(); e=d.rfind(b'PK\x05\x06'); cd=struct.unpack('<I',d[e+16:e+20])[0]
bsz=struct.unpack('<Q',d[cd-24:cd-16])[0]; print(cd-(bsz+8))
PY
)
for f in ss673.apk ss671.apk; do python3 -c "import sys;a=open('SecSettings.apk','rb').read(int(sys.argv[1]));b=open(sys.argv[2],'rb').read(int(sys.argv[1]));assert a==b" $NCUT $f; done
tail -c +$((NCUT+1)) SecSettings.apk > ss_ekor_asli.bin; tail -c +$((NCUT+1)) ss673.apk > ss_ekor_baru.bin
SA=$(md5sum < SecSettings.apk | cut -c1-32); SB=$(md5sum < ss673.apk | cut -c1-32); S1=$(md5sum < ss671.apk | cut -c1-32)
echo "NCUT=$NCUT asli=$SA 671=$S1 673=$SB ekor=$(stat -c%s ss_ekor_baru.bin)"
for m in pasang batal; do
  Z=$W/z_$m; rm -rf $Z; mkdir -p $Z/META-INF/com/google/android $Z/vayu
  { echo '#!/sbin/sh'; echo "MODE=\${MODE:-$m}"; cat $R/ub/common.sh $R/ub/u673.sh; } | sed "s/@SS_ASLI@/$SA/;s/@SS_BARU@/$SB/;s/@SS_B671@/$S1/;s/@SS_NCUT@/$NCUT/" > $Z/META-INF/com/google/android/update-binary
  echo '#MAGISK' > $Z/META-INF/com/google/android/updater-script
  cp ss_ekor_asli.bin ss_ekor_baru.bin $Z/vayu/
  n=OneUI8_vayu_patch6.73_about_banner.zip; [ $m = batal ] && n=pembatal_6.73_about_banner.zip
  (cd $Z && zip -q -r -9 $OUT/$n .)
done
ls -l $OUT; md5sum $OUT/*.zip
