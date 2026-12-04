#!/bin/bash
# SecSettings 6.83: banner + vayu Lab (judul diperbaiki) + vayu Island. Butuh $W/SecSettings.apk. Hasil: $OUT/*.zip
set -euo pipefail
R=$(cd "$(dirname "$0")/.." && pwd); L=$R/lab; A=$R/about; W=${W:-/tmp/ss}; OUT=${OUT:-/tmp/ss_out}
SDK=${ANDROID_HOME:-/usr/local/lib/android/sdk}; AJ=$SDK/platforms/android-35/android.jar
D8=$(ls -d $SDK/build-tools/*/ | sort -V | tail -1)d8
mkdir -p $W $OUT; cd $W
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
javac -source 8 -target 8 -nowarn -Xlint:-options -bootclasspath $AJ -d cls $(find $R/../scripts/oneui/about/com -name '*.java')
$D8 --min-api 30 --lib $AJ --output d5 $(find cls -name '*.class')
mv d5/classes.dex classes5.dex
python3 $L/mk_manifest3.py AndroidManifest.xml AM.new.xml
python3 $L/mk_toplevel.py res/xml/sec_top_level_settings.xml tl.new.xml
python3 $A/rebuild2.py SecSettings.apk ss683.apk classes4.dex=classes4.new.dex classes5.dex=classes5.dex AndroidManifest.xml=AM.new.xml res/layout/sec_homepage_preference.xml=$R/row671.xml res/xml/sec_top_level_settings.xml=tl.new.xml
python3 -c "import zipfile;z=zipfile.ZipFile('ss683.apk');assert z.testzip() is None;print('apk ok')"
NC=114098176
python3 -c "import sys;a=open('SecSettings.apk','rb').read(int(sys.argv[1]));b=open('ss683.apk','rb').read(int(sys.argv[1]));assert a==b" $NC
tail -c +$((NC+1)) ss683.apk > ss_ekor_baru.bin
SB=$(md5sum < ss683.apk | cut -c1-32)
S676=$( { head -c $NC SecSettings.apk; cat $L/bahan/ss676_ekor.bin; } | md5sum | cut -c1-32)
[ "$S676" = 97520dddff6de1503bb6a12cba554cdd ] || { echo "ekor 6.76 tidak cocok $S676"; exit 1; }
echo "SS 6.83=$SB"
for m in pasang batal; do
  Z=$W/z_$m; rm -rf $Z; mkdir -p $Z/META-INF/com/google/android $Z/vayu
  { echo '#!/sbin/sh'; echo "MODE=$m"; cat $R/ub/common.sh $R/ub/u683.sh; } | sed "s/@SS_BARU@/$SB/" > $Z/META-INF/com/google/android/update-binary
  echo '#MAGISK' > $Z/META-INF/com/google/android/updater-script
  if [ $m = pasang ]; then cp ss_ekor_baru.bin $Z/vayu/; else cp $L/bahan/ss676_ekor.bin $Z/vayu/ss_ekor_676.bin; fi
  n=OneUI8_vayu_patch6.83_island.zip; [ $m = batal ] && n=pembatal_6.83_island.zip
  (cd $Z && zip -q -r -9 $OUT/$n .)
done
ls -l $OUT; md5sum $OUT/*.zip
