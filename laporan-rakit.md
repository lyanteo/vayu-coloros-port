# Laporan rakit ColorOS → vayu

Mode debug: 1
- system.img dari ColorOS: 4.7G
- system_ext.img dari ColorOS: 942M
- product.img dari ColorOS: 65M
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/vendor/etc/fstab.qcom: erofs ditambahkan untuk tidak ada
- odm: 189 file OPLUS disalin (file vayu tidak ditimpa)
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/odm/etc/vintf/manifest.xml: 3 HAL ditambahkan dari /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/port_odm/etc/vintf/manifest.xml
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/odm/etc/build.prop: 159 prop ditambahkan
- mode debug: adb tanpa izin + log boot ke /data/local/tmp

## Cek otomatis

### HAL dideklarasikan ganda di vendor & odm: 1
- `android.hardware.drm` (hidl) vendor:['etc/vintf/manifest/manifest_android.hardware.drm@1.3-service.clearkey.xml', 'etc/vintf/manifest/manifest_android.hardware.drm@1.3-service.widevine.xml'] odm:['etc/vintf/manifest.xml']

### HAL OPLUS di odm
- `vendor.oplus.hardware.charger` (aidl)
- `vendor.oplus.hardware.misc` (aidl)
- `vendor.oplus.hardware.ormsHalService` (aidl)
- `vendor.oplus.hardware.performance` (aidl)
- `vendor.oplus.hardware.power.powermonitor` (aidl)
- `vendor.oplus.hardware.stability.oplus_project` (aidl)
- `vendor.oplus.hardware.transfer` (aidl)
- `vendor.oplus.hardware.wifi` (aidl)
- `vendor.dolby_v3_6.hardware.dms360` (hidl)
- `vendor.oplus.hardware.communicationcenter_compat` (hidl)
- `vendor.oplus.hardware.transmessage` (hidl)

### Library yang dibutuhkan binary odm tapi tidak ditemukan
- `android.hardware.wifi.supplicant@1.0.so` ← lib64/vendor.oplus.hardware.wifi.supplicant@2.0.so
- `libcommcenterfw.so` ← lib64/libdmtp.so, lib64/libdmtpclient.so
- `libcommcenterutils.so` ← lib64/libdmtp.so, lib64/libdmtpclient.so
- `libstagefright_foundation-v33.so` ← lib64/libdlbdsservice_v3_6.so
- `libsubsys-service.so` ← lib64/libqti-radio-service.so, lib64/libqti-subsys-service.so

### Sisa prop 'sweet' di vendor/odm

### File odm baru dari ColorOS (contoh 60 pertama)
```
./bin/hw/subsys_daemon
./bin/hw/vendor-oplus-hardware-misc-V1-service
./bin/hw/vendor-oplus-hardware-performance-V1-service
./bin/hw/vendor-oplus-hardware-power-powermonitor-V1-service
./bin/hw/vendor-oplus-hardware-transfer@1.0-service
./bin/hw/vendor-oplus-hardware-transmessage@1.0-service
./bin/hw/vendor.dolby_v3_6.hardware.dms360@2.0-service
./bin/hw/vendor.oplus.hardware.charger-V3-service
./bin/hw/vendor.oplus.hardware.ormsHalService-aidl-service
./bin/hw/vendor.oplus.hardware.stability.oplus_project-V1-service
./bin/hw/vendor.oplus.hardware.wifi-aidl-service
./bin/oplus_performance.sh
./etc/Multimedia_Daemon_List.xml
./etc/ThermalServiceConfig/sys_thermal_config.xml
./etc/aac_richtap.config
./etc/audio_effects.xml
./etc/audio_io_policy.conf
./etc/audio_platform_info.xml
./etc/camera/fwk_config.json
./etc/charge.cfg
./etc/cit_game_config.json
./etc/devices_config/devices_config.json
./etc/dolby/multimedia_dolby_dax_default.xml
./etc/fingerprint.json
./etc/ftm_mixer_paths.xml
./etc/init/oplus_performance.rc
./etc/init/ormsHalService-default.rc
./etc/init/subsys_daemon.rc
./etc/init/vayu_bootlog.rc
./etc/init/vendor-oplus-hardware-misc-V1-service.rc
./etc/init/vendor-oplus-hardware-performance-V1-service.rc
./etc/init/vendor-oplus-hardware-power-powermonitor-V1-service.rc
./etc/init/vendor-oplus-hardware-transfer@1.0-service.rc
./etc/init/vendor-oplus-hardware-transmessage@1.0-service.rc
./etc/init/vendor.dolby_v3_6.hardware.dms360@2.0-service.rc
./etc/init/vendor.oplus.hardware.charger-V3-service.rc
./etc/init/vendor.oplus.hardware.stability.oplus_project-V1-service.rc
./etc/init/vendor.oplus.hardware.wifi-aidl-service-qcom.rc
./etc/media_codecs_c2.xml
./etc/media_codecs_dolby_audio.xml
./etc/media_codecs_vendor_oplus.xml
./etc/mixer_paths.xml
./etc/normalize/flags.prop
./etc/orms/orms_core_config.xml
./etc/orms/orms_permission_config.xml
./etc/permissions/vendor-oplus-hardware-charger.xml
./etc/permissions/vendor-oplus-hardware-misc-V1.xml
./etc/permissions/vendor-oplus-hardware-stability-oproject-V1.xml
./etc/permissions/vendor-oplus-hardware-transmessage.xml
./etc/power_profile/power_monitor_config.xml
./etc/power_profile/power_profile.xml
./etc/setting.xml
./etc/temperature_profile/sys_high_temp_protect_20807.xml
./etc/temperature_profile/sys_thermal_control_config.xml
./etc/uah/uahconfig.pb
./etc/vintf/manifest/device_manifest_communication_center_hidl.xml
./etc/vintf/manifest/manifest_dax_dolby_v3_6.xml
./etc/vintf/manifest/manifest_misc_aidl.xml
./etc/vintf/manifest/manifest_oplus_charger_aidl.xml
./etc/vintf/manifest/manifest_oplus_stability_project_aidl.xml
```
### fstab vendor (partisi logis)
```
# fstab.qcom
system                                                  /system                ext4    ro,barrier=1,discard                                 wait,logical,first_stage_mount,readahead_size_kb=128
system                                                  /system                erofs   ro                                                     wait,logical,first_stage_mount,readahead_size_kb=128
system_ext                                              /system_ext            ext4    ro,barrier=1,discard                                 wait,logical,first_stage_mount,readahead_size_kb=128
system_ext                                              /system_ext            erofs   ro                                                     wait,logical,first_stage_mount,readahead_size_kb=128
product                                                 /product               ext4    ro,barrier=1,discard                                 wait,logical,first_stage_mount,readahead_size_kb=128
product                                                 /product               erofs   ro                                                     wait,logical,first_stage_mount,readahead_size_kb=128
vendor                                                  /vendor                ext4    ro,barrier=1,discard                                 wait,logical,first_stage_mount,readahead_size_kb=128
vendor                                                  /vendor                erofs   ro                                                     wait,logical,first_stage_mount,readahead_size_kb=128
odm                                                     /odm                   ext4    ro,barrier=1,discard                                 wait,logical,first_stage_mount,readahead_size_kb=128
odm                                                     /odm                   erofs   ro                                                     wait,logical,first_stage_mount,readahead_size_kb=128
mi_ext                                                  /mnt/vendor/mi_ext     ext4    ro,barrier=1,discard                                 wait,logical,first_stage_mount,nofail
/dev/block/by-name/metadata                             /metadata              ext4    noatime,nosuid,nodev,discard                         wait,check,formattable,first_stage_mount
```
- vendor.img: 1.4G, odm.img: 31M
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/boot/rd/fstab.qcom: erofs ditambahkan untuk ['/system', '/system_ext', '/product']
- ramdisk boot diperbarui
- boot: SELinux permissive (debug) → cmdline=console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 ser

### Ukuran
Total 7214 MiB dari maksimum 8702 MiB
- super dipecah menjadi 5 bagian
total 7.2G
-rw-r--r-- 1 root root 128M Nov 18 08:49 boot.img
-rw-r--r-- 1 root root  32M Nov 18 08:49 dtbo.img
-rw-r--r-- 1 root root 1.5G Nov 18 08:51 super_00.img
-rw-r--r-- 1 root root 1.5G Nov 18 08:51 super_01.img
-rw-r--r-- 1 root root 1.5G Nov 18 08:52 super_02.img
-rw-r--r-- 1 root root 1.5G Nov 18 08:52 super_03.img
-rw-r--r-- 1 root root 1.2G Nov 18 08:52 super_04.img
-rw-r--r-- 1 root root 8.0K Nov 18 08:49 vbmeta.img
-rw-r--r-- 1 root root 4.0K Nov 18 08:49 vbmeta_system.img
