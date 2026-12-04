#!/bin/bash
# Rakit paket rilis. Butuh: $W/SecSettings.apk (asli firmware), $W/scpm/ (pohon file system), $OUT
set -euo pipefail
R=$(cd "$(dirname "$0")" && pwd); W=${W:-/tmp/rw}; OUT=${OUT:-/tmp/rilis_out}; VER=${VER:-6.71}
mkdir -p $OUT $W/z; rm -rf $W/z/*
# SecSettings 6.71: ekor baru/asli dari APK asli
python3 $R/rebuild_apk.py $W/SecSettings.apk $W/ss_new.apk res/layout/sec_homepage_preference.xml=$R/row671.xml
NCUT=$(python3 -c "import sys;a=open(sys.argv[1],'rb').read();b=open(sys.argv[2],'rb').read();print(next(i for i in range(min(len(a),len(b))) if a[i]!=b[i]))" $W/SecSettings.apk $W/ss_new.apk)
tail -c +$((NCUT+1)) $W/SecSettings.apk > $W/ss_ekor_asli.bin; tail -c +$((NCUT+1)) $W/ss_new.apk > $W/ss_ekor_baru.bin
SA=$(md5sum < $W/SecSettings.apk | cut -c1-32); SB=$(md5sum < $W/ss_new.apk | cut -c1-32)
echo "SecSettings: NCUT=$NCUT asli=$SA baru=$SB ekor=$(stat -c%s $W/ss_ekor_baru.bin)/$(stat -c%s $W/ss_ekor_asli.bin)"
mkub() { # nama skrip-langkah mode
  mkdir -p $W/z/$1/META-INF/com/google/android
  { echo '#!/sbin/sh'; echo "MODE=\${MODE:-$3}"; cat $R/ub/common.sh $R/ub/$2; } | sed "s/@SS_ASLI@/$SA/;s/@SS_BARU@/$SB/;s/@SS_NCUT@/$NCUT/" > $W/z/$1/META-INF/com/google/android/update-binary
  echo '#MAGISK' > $W/z/$1/META-INF/com/google/android/updater-script; }
for m in pasang batal; do
  mkub u665_$m u665.sh $m; mkdir -p $W/z/u665_$m/vayu; cp $R/pay/cne.apk $R/pay/cne_asli.apk $W/z/u665_$m/vayu/
  mkub u666_$m u666.sh $m
  mkub u670_$m u670.sh $m
  mkub u671_$m u671.sh $m; mkdir -p $W/z/u671_$m/vayu; cp $W/ss_ekor_asli.bin $W/z/u671_$m/vayu/; [ $m = pasang ] && cp $W/ss_ekor_baru.bin $W/z/u671_$m/vayu/
  mkub uscpm_$m uscpm.sh $m; mkdir -p $W/z/uscpm_$m/vayu; cp $W/scpm.list $W/z/uscpm_$m/vayu/; [ $m = pasang ] && cp -a $W/scpm $W/z/uscpm_$m/vayu/scpm
done
mkdir -p $W/P/sub $W/B/sub
for d in $W/z/*_pasang; do n=$(basename $d _pasang); (cd $d && zip -q -r -9 $W/P/sub/$n.zip .); done
for d in $W/z/*_batal; do n=$(basename $d _batal); (cd $d && zip -q -r -9 $W/B/sub/$n.zip .); done
for v in 58 59 60 61 62 64; do
  cp $R/sub/OneUI8_vayu_patch6.${v}_*.zip $W/P/sub/p6$v.zip; cp $R/sub/pembatal_6.${v}_*.zip $W/B/sub/p6$v.zip; done
mkmaster() { # dir mode modeval urutan nama
  mkdir -p $1/META-INF/com/google/android
  sed "s/@VER@/$VER/g;s/@MODE@/$2/g;s/@MODEVAL@/$3/;s/@URUTAN@/$4/" $R/master.sh > $1/META-INF/com/google/android/update-binary
  echo '#MAGISK' > $1/META-INF/com/google/android/updater-script
  (cd $1 && zip -q -r -9 $OUT/$5 .); }
mkmaster $W/P pasang pasang "p658 p659 p660 p661 p662 p664 u665 u666 u670 u671 uscpm" OneUI8_vayu_paket_$VER.zip
mkmaster $W/B pembatal batal "uscpm u671 u670 u666 u665 p664 p662 p661 p660 p659 p658" OneUI8_vayu_pembatal_paket_$VER.zip
ls -l $OUT; md5sum $OUT/*.zip
