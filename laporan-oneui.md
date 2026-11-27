# Laporan rakit One UI 8 → vayu

- Sumber: Galaxy S21 FE (G990BXXSLIZH2)
- Base vendor: MIUI (asli, tidak dioplos)
- Mode debug: 1
- partisi dari Samsung: system product

## Versi sumber
```
ro.system.build.version.release=16
ro.system.build.version.sdk=36
ro.build.display.id=BP2A.250605.031.A3.G990BXXSLIZH2
ro.build.version.sdk=36
ro.build.version.release=16
ro.build.version.security_patch=2026-08-05
ro.build.version.oneui=80000
```
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/system/system/build.prop: 8 prop diganti, 13 ditambah

## Debloat
```
### 40 folder aplikasi terbesar (sebelum debloat)
146	app/OCRDataProvider
137	priv-app/OneDrive_Samsung_v3
110	priv-app/SecSettings
109	app/HoneyBoard
92	priv-app/YourPhone_P1_5
82	priv-app/SamsungSmartSuggestions
79	priv-app/GalaxyApps_OPEN
78	priv-app/SamsungCoreServices
77	priv-app/PhotoRemasterService
76	priv-app/TalkbackSE
72	priv-app/SamsungMessages
70	priv-app/AREmoji
69	priv-app/Routines
66	app/SmartCapture
63	priv-app/SamsungIntelliVoiceServices
62	priv-app/SamsungCamera
57	priv-app/Bixby
56	priv-app/TelephonyUI
54	app/SamsungTTSVoice_ru_RU_f00
49	priv-app/SamsungGallery2018
49	priv-app/DressRoom
48	app/SamsungTTSVoice_it_IT_f00
48	app/BixbyWakeup
46	priv-app/SamsungContacts
45	priv-app/SamsungPass
45	priv-app/PhotoEditor_Full
45	app/SamsungCalendar
43	priv-app/wallpaper-res
42	app/SmartReminder
41	app/SamsungTTS_tiny_only
40	app/SmartManager_v6_DeviceSecurity
39	app/SamsungWeather
38	priv-app/SamsungAccount
38	app/ClockPackage
37	app/SamsungTTSVoice_de_DE_f00
35	priv-app/ShareLive
35	priv-app/SamsungCloudClient
35	priv-app/Crane
33	priv-app/SingleTakeService
32	priv-app/AODService_v80
  - hidden/INTERNAL_SDCARD
  - hidden/SmartTutor
  - preload/Tips
  - preload/Facebook_stub_preload
  - app/ARCore
  - app/BixbyWakeup
  - app/CameraExtensionsProxy
  - app/ChromeCustomizations
  - app/FBAppManager_NS
  - app/KidsHome_Installer
  - app/LiveTranscribe
  - app/OCRDataProvider
  - app/SamsungCalendar
  - app/SamsungPassAutofill_v1
  - app/SamsungTTSVoice_de_DE_f00
  - app/SamsungTTSVoice_en_GB_f00
  - app/SamsungTTSVoice_en_US_f00
  - app/SamsungTTSVoice_es_ES_f00
  - app/SamsungTTSVoice_fr_FR_f00
  - app/SamsungTTSVoice_it_IT_f00
  - app/SamsungTTSVoice_ru_RU_f00
  - app/SmartReminder
  - app/SmartSwitchAgent
  - app/SmartSwitchStub
  - app/StickerCenter
  - app/VideoEditorLite_Dream_N
  - priv-app/AREmoji
  - priv-app/Bixby
  - priv-app/BixbyVisionFramework3.5
  - priv-app/DigitalWellbeing
  - priv-app/DressRoom
  - priv-app/FBInstaller_NS
  - priv-app/FBServices
  - priv-app/GameHome
  - priv-app/GameOptimizingService
  - priv-app/GameTools_Dream
  - priv-app/KnoxGuard
  - priv-app/LinkToWindowsService
  - priv-app/OneDrive_Samsung_v3
  - priv-app/PaymentFramework
  - priv-app/PhotoEditor_Full
  - priv-app/PhotoRemasterService
  - priv-app/SamsungCalendarProvider
  - priv-app/SamsungCamera
  - priv-app/SamsungCloudClient
  - priv-app/SamsungIntelliVoiceServices
  - priv-app/SamsungPass
  - priv-app/SamsungSmartSuggestions
  - priv-app/SamsungVideoPlayer
  - priv-app/SingleTakeService
  - priv-app/SmartSwitchAssistant
  - priv-app/SmartThingsKit
  - priv-app/StickerFaceARAvatar
  - priv-app/TalkbackSE
  - priv-app/YourPhone_P1_5
debloat: 55 aplikasi dihapus dari /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/system/system
```

## Cek kompatibilitas vendor Android 11
- VNDK v30 sudah ada di system Samsung: system_ext/apex/com.android.vndk.v30.apex — tidak menyalin VNDK MIUI (cegah apex ganda)
- SELinux mapping 30.0 sudah ada
```
202404.cil
202404.compat.cil
202504.cil
29.0.cil
29.0.compat.cil
30.0.cil
30.0.compat.cil
31.0.cil
31.0.compat.cil
32.0.cil
32.0.compat.cil
33.0.cil
33.0.compat.cil
34.0.cil
34.0.compat.cil
```
Level FCM framework One UI:
```
level="202404"
level="202504"
level="5"
level="6"
level="7"
level="8"
```
- property security.fbe. → vold_prop
### Bukti: netbpfload One UI
```
apex tethering One UI: system/apex/com.google.android.tethering_compressed.apex
# by virtue of 'service bpfloader' being overridden by the apex shipped .rc
service bpfloader /system/bin/false
    # 2. comment out 'reboot_on_failure reboot,bpfloader-failed' below
    reboot_on_failure reboot,netbpfload-missing
kernel vayu (boot MIUI): 4.14
```
### Perbaikan BPF (sumber: crDroid 12.x vayu)
```
netbpfload crDroid:
Android 25Q2 requires kernel 5.4.
Android 25Q4 requires kernel 5.10.
Android U requires kernel 4.14.
Android V requires kernel 4.19.
skipping map %s which requires kernel version 0x%x < 0x%x
skipping map %s which requires kernel version 0x%x >= 0x%x
dibuang: system/apex/com.google.android.tethering_compressed.apex
dipasang: system/apex/com.android.tethering.capex (14M)
dipasang: system/bin/bpfloader
dipasang: system/etc/init/netbpfload.rc
```
- adbd: symlink /system/bin/adbd → /apex/com.android.adbd/bin/adbd

## Perbaikan dari port renoir
- renoir-fix: hapus /system/bin/fabric_crypto
- renoir-fix: hapus /system/etc/init/fabric_crypto.rc
- renoir-fix: hapus /system/etc/vintf/manifest/fabric_crypto_manifest.xml
- renoir-fix: hapus /system/etc/init/cppreopts.rc
- renoir-fix: hapus /system/etc/init/recovery-persist.rc
- renoir-fix: VINTF: vendor-ndk 30 dinyatakan (system_ext/etc/vintf/manifest)
- renoir-fix: floating_feature: manufaktur=jdm, sidik jari=side (diubah)
- renoir-fix: seapp: uid OEM -> system_app (system_ext/etc/selinux/system_ext_seapp_contexts)
patch system: 3 daftar
- system: disusun ulang 5595 MiB (isi 5088 MiB, 7136 file)

## Debloat product
```
280	priv-app/Velvet
208	priv-app/GmsCore
152	priv-app/Messages
136	app/Gmail2
125	app/WebViewGoogle
110	app/Maps
108	app/YouTube
93	app/TrichromeLibrary
89	priv-app/Phonesky
67	app/SpeechServicesByGoogle
56	priv-app/AndroidSystemIntelligence
45	app/Chrome
22	priv-app/PrivateComputeServices
17	priv-app/GoogleRestore
12	priv-app/Turbo
6	app/BardShell
5	priv-app/SearchSelector
4	priv-app/CarrierWifi
4	priv-app/AndroidAutoStub
3	app/GoogleLocationHistory
3	app/GoogleCalendarSyncAdapter
3	app/AssistantShell
2	priv-app/GooglePartnerSetup
2	priv-app/GoogleOneTimeInitializer
1	priv-app/HotwordEnrollmentXGoogleEx3HEXAGON
  - app/Chrome
  - app/Gmail2
  - app/Maps
  - app/SpeechServicesByGoogle
  - app/YouTube
  - priv-app/Messages
  - priv-app/Velvet
debloat: 7 aplikasi dihapus dari /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/product
```
- renoir-fix: ro.frp.pst -> /dev/block/bootdevice/by-name/frp (diubah)
- renoir-fix: props product: knox=false, dmverity=false, CSC EUX, density 440
- product: disusun ulang 851 MiB (isi 699 MiB, 284 file)
- vendor MIUI: target-level="5", ro.vndk.version=30
- ueventd: /vendor/ueventd.rc (letak Android 11) disalin ke /vendor/etc/ueventd.rc (dicari Android 16)
- ueventd import (non-vendor): /odm/etc/ueventd.rc
- ueventd import ada: /vendor/etc/ueventd.rc
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/vendor/etc/fstab.qcom: baris ditambah untuk tidak ada
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/vendor/etc/fstab.qcom: baris dibuang untuk ['/system_ext']
- renoir-fix: vendor/default.prop digabung ke vendor/build.prop
- renoir-fix: audio policy: etc/audio_policy_configuration.xml MULTIROUTE dibuang (tidak berubah)
- renoir-fix: audio: audio_policy_configuration_sec.xml dibuat dari etc/audio_policy_configuration.xml
- renoir-fix: audio: audio_effects_sec.xml dibuat
- renoir-fix: hapus vendor/app/SoterService
- renoir-fix: hapus vendor/app/IFAAService
- renoir-fix: hapus vendor/app/CACertService
- renoir-fix: USB: vendor sudah punya aturan configfs adb, aturan AOSP tidak dipasang
/dev/block/bootdevice/by-name/cache                     /cache                   ext4    nosuid,noatime,nodev,barrier=1                               wait
patch vendor: 1 daftar
- mode debug: adb tanpa izin + log boot ke /cache/oneui_log (tiap 2 detik) + log awal ke blok cache (offset 32 MiB)
- vendor: disusun ulang 1597 MiB (isi 1388 MiB, 3085 file)
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/boot/rd/fstab.qcom: baris ditambah untuk tidak ada
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/boot/rd/fstab.qcom: baris dibuang untuk ['/system_ext']
- boot: perekam log pra-init dipasang (/init -> perekam, /init.real -> init asli)
- ramdisk port: 832529 B (dipasang ke boot terpasang oleh rdswap)
- boot: SELinux permissive + init gagal fatal -> recovery (debug)
```
cmdline=console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=2048 loop.max_part=7 androidboot.usbcontroller=a600000.dwc3 buildvariant=user androidboot.selinux=permissive androidboot.init_fatal_reboot_target=recovery printk.devkmsg=on
```

## Cek SELinux (secilc, tiru init)
```
```
## Pemindaian kecocokan system One UI ↔ vendor MIUI

### 1. VINTF (target-level vendor = 5)
- HAL di manifest vendor/odm: 102; HAL di matrix framework level 5: 204
- HAL vendor yang tidak ada di matrix framework One UI (48). HAL khusus vendor (vendor.xiaomi.*, vendor.qti.*) wajar di sini; yang perlu dilihat android.hardware.* :
```
android.hardware.atrace
android.hardware.audio
android.hardware.audio.effect
android.hardware.bluetooth
android.hardware.bluetooth.audio
android.hardware.cas
android.hardware.drm
android.hardware.dumpstate
android.hardware.gatekeeper
android.hardware.graphics.composer
android.hardware.graphics.mapper
android.hardware.health
android.hardware.ir
android.hardware.keymaster
android.hardware.light
android.hardware.media.omx
android.hardware.memtrack
android.hardware.neuralnetworks
android.hardware.power
android.hardware.renderscript
android.hardware.secure_element
android.hardware.sensors
android.hardware.soundtrigger
android.hardware.tetheroffload.config
android.hardware.tetheroffload.control
android.hardware.usb
android.hardware.wifi
android.hardware.wifi.hostapd
com.fingerprints.extension
vendor.qti.hardware.audiohalext
vendor.qti.hardware.wifi.hostapd
vendor.qti.hardware.wifi.supplicant
vendor.qti.hardware.wifi.wifilearner
vendor.xiaomi.cit.wifi
vendor.xiaomi.hardware.citsensorservice
vendor.xiaomi.hardware.displayfeature
vendor.xiaomi.hardware.fingerprintextension
vendor.xiaomi.hardware.fx.tunnel
vendor.xiaomi.hardware.mfidoca
vendor.xiaomi.hardware.micharge
vendor.xiaomi.hardware.mimd
vendor.xiaomi.hardware.misys
vendor.xiaomi.hardware.mlipay
vendor.xiaomi.hardware.mtdservice
vendor.xiaomi.hardware.tidaservice
vendor.xiaomi.hardware.touchfeature
vendor.xiaomi.hardware.vsimapp
vendor.xiaomi.sensor.communicate
```
- HAL WAJIB (optional=false) di matrix yang tidak ada di vendor (0):
```
(tidak ada)
```

### 2. Rujukan HAL Samsung di system One UI (133 paket)
Kolom: paket HAL | ada di vendor? | dipakai oleh (maks 4)
```
vendor.samsung.hardware.audio | tidak | etc/vintf/compatibility_matrix.device.xml, lib/libsecaudiohal.so, lib/libsecaudiohal@1.0.so, lib/vendor.samsung.hardware.audio@1.0.so …
vendor.samsung.hardware.audio.IErrorCallback | tidak | lib64/vendor.samsung.hardware.audio-V1-ndk.so
vendor.samsung.hardware.audio.ISecAudioHal | tidak | lib64/vendor.samsung.hardware.audio-V1-ndk.so
vendor.samsung.hardware.audio.ISecEffectFactory | tidak | lib64/vendor.samsung.hardware.audio-V1-ndk.so
vendor.samsung.hardware.authfw | tidak | etc/vintf/compatibility_matrix.device.xml, framework/framework.jar
vendor.samsung.hardware.biometrics.face | tidak | bin/cameraserver, etc/vintf/compatibility_matrix.device.xml, framework/services.jar, lib/vendor.samsung.hardware.biometrics.face@2.0.so …
vendor.samsung.hardware.biometrics.face.ISehFace | tidak | lib64/vendor.samsung.hardware.biometrics.face-V3-ndk.so
vendor.samsung.hardware.biometrics.face.ISehSession | tidak | lib64/vendor.samsung.hardware.biometrics.face-V3-ndk.so
vendor.samsung.hardware.biometrics.face.SehFaceTag | tidak | lib64/vendor.samsung.hardware.biometrics.face-V3-ndk.so
vendor.samsung.hardware.biometrics.fingerprint | tidak | etc/vintf/compatibility_matrix.device.xml, framework/services.jar, lib64/libdumputils.so
vendor.samsung.hardware.bluetooth | tidak | etc/vintf/compatibility_matrix.device.xml
vendor.samsung.hardware.camera.device | tidak | bin/cameraserver, lib64/vendor.samsung.hardware.camera.device-V1-ndk.so, lib64/vendor.samsung.hardware.camera.device@5.0.so, lib64/vendor.samsung.hardware.camera.provider-V1-ndk.so …
vendor.samsung.hardware.camera.device.ISehCameraDeviceCallback | tidak | lib64/vendor.samsung.hardware.camera.device-V1-ndk.so
vendor.samsung.hardware.camera.device.ISehCameraDeviceSession | tidak | lib64/vendor.samsung.hardware.camera.device-V1-ndk.so
vendor.samsung.hardware.camera.device.SehCaptureResult | tidak | lib64/vendor.samsung.hardware.camera.device-V1-ndk.so
vendor.samsung.hardware.camera.device.SehErrorMsg | tidak | lib64/vendor.samsung.hardware.camera.device-V1-ndk.so
vendor.samsung.hardware.camera.device.SehNotifyMsg | tidak | lib64/vendor.samsung.hardware.camera.device-V1-ndk.so
vendor.samsung.hardware.camera.device.SehStreamBuffer | tidak | lib64/vendor.samsung.hardware.camera.device-V1-ndk.so
vendor.samsung.hardware.camera.provider | tidak | bin/cameraserver, bin/lmkd, framework/services.jar, lib64/vendor.samsung.hardware.camera.provider-V1-ndk.so …
vendor.samsung.hardware.camera.provider.ISehCameraProvider | tidak | lib64/vendor.samsung.hardware.camera.provider-V1-ndk.so
vendor.samsung.hardware.gnss | tidak | etc/vintf/compatibility_matrix.device.xml, lib/libandroid_servers.so, lib/libservices.core-gnss.so, lib/vendor.samsung.hardware.gnss-V4-cpp.so …
vendor.samsung.hardware.health | tidak | framework/services.jar
vendor.samsung.hardware.hyper | tidak | etc/vintf/compatibility_matrix.device.xml, lib/libhyperintf.so, lib/libhypervintf.so, lib/vendor.samsung.hardware.hyper-V2-cpp.so …
vendor.samsung.hardware.hyper.ISehHyPer | tidak | lib/vendor.samsung.hardware.hyper-V2-ndk.so, lib64/vendor.samsung.hardware.hyper-V2-ndk.so
vendor.samsung.hardware.keymint | tidak | bin/keystore2, lib64/android.security.compat-ndk.so, lib64/libkm_compat.so, lib64/vendor.samsung.hardware.keymint-V4-ndk.so
vendor.samsung.hardware.keymint.ISehKeyMintExtension | tidak | bin/keystore2, lib64/vendor.samsung.hardware.keymint-V4-ndk.so
vendor.samsung.hardware.keymint.ISehKeyMintExtensionout | tidak | bin/keystore2
vendor.samsung.hardware.keymint.ISehKeyMintFactory | tidak | lib64/vendor.samsung.hardware.keymint-V4-ndk.so
vendor.samsung.hardware.keymint.SehAttestationResult | tidak | lib64/vendor.samsung.hardware.keymint-V4-ndk.so
vendor.samsung.hardware.keymint.SehEncryptionParam | tidak | lib64/vendor.samsung.hardware.keymint-V4-ndk.so
vendor.samsung.hardware.keymint.SehEncryptionResult | tidak | lib64/vendor.samsung.hardware.keymint-V4-ndk.so
vendor.samsung.hardware.khdm.ISehKhdm | tidak | framework/services.jar
vendor.samsung.hardware.media.converter | tidak | etc/vintf/compatibility_matrix.device.xml, lib/vendor.samsung.hardware.media.converter-V2-ndk.so, lib64/vendor.samsung.hardware.media.converter-V2-ndk.so
vendor.samsung.hardware.media.converter.ISehColorConverter | tidak | lib/libimageconverter.so, lib/libmediacaptureservice.so, lib/vendor.samsung.hardware.media.converter-V2-ndk.so, lib64/libimageconverter.so …
vendor.samsung.hardware.media.converter.ISehColorConverterStore | tidak | lib/libimageconverter.so, lib/libmediacaptureservice.so, lib/vendor.samsung.hardware.media.converter-V2-ndk.so, lib64/libimageconverter.so …
vendor.samsung.hardware.media.converter.ISehColorFormatInfo | tidak | lib/libimageconverter.so, lib/libmediacaptureservice.so, lib/vendor.samsung.hardware.media.converter-V2-ndk.so, lib64/libimageconverter.so …
vendor.samsung.hardware.media.converter.SehBuffer | tidak | lib/libimageconverter.so, lib/libmediacaptureservice.so, lib/vendor.samsung.hardware.media.converter-V2-ndk.so, lib64/libimageconverter.so …
vendor.samsung.hardware.media.converter.SehFrameBufferInfo | tidak | lib/libimageconverter.so, lib/libmediacaptureservice.so, lib/vendor.samsung.hardware.media.converter-V2-ndk.so, lib64/libimageconverter.so …
vendor.samsung.hardware.media.converter.SehVideoMetadataInfo | tidak | lib/libimageconverter.so, lib/libmediacaptureservice.so, lib/vendor.samsung.hardware.media.converter-V2-ndk.so, lib64/libimageconverter.so …
vendor.samsung.hardware.media.mpp | tidak | etc/vintf/compatibility_matrix.device.xml, lib/libmpp.so, lib/libmpp_common.so, lib/libmppclient.so …
vendor.samsung.hardware.media.mpp.ISehMpp | tidak | lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.media.mpp.ISehMppCallback | tidak | lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.media.mpp.ISehMppStore | tidak | lib/libmppclient.so, lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/libmppclient.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.media.mpp.SehBuffer | tidak | lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.media.mpp.SehHardwareBufferDescription | tidak | lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.media.mpp.SehMetadataInfo | tidak | lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.media.mpp.SehMppCapability | tidak | lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.media.mpp.SehMppInfo | tidak | lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.media.mpp.SehMppRangeInfo | tidak | lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.media.mpp.SehRect | tidak | lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.media.mpp.SehRequestOutputInfo | tidak | lib/vendor.samsung.hardware.media.mpp-V5-ndk.so, lib64/vendor.samsung.hardware.media.mpp-V5-ndk.so
vendor.samsung.hardware.miscpower | tidak | etc/vintf/compatibility_matrix.device.xml, lib/libandroid_servers.so, lib/vendor.samsung.hardware.miscpower@2.0.so, lib64/libandroid_servers.so …
vendor.samsung.hardware.mpos | tidak | lib/libhidl_comm_mpos_tui_client.so, lib/vendor.samsung.hardware.mpos-V1-ndk.so, lib64/libhidl_comm_mpos_tui_client.so, lib64/vendor.samsung.hardware.mpos-V1-ndk.so
vendor.samsung.hardware.mpos.ISehMpos | tidak | framework/services.jar, lib/libhidl_comm_mpos_tui_client.so, lib/vendor.samsung.hardware.mpos-V1-ndk.so, lib64/libhidl_comm_mpos_tui_client.so …
vendor.samsung.hardware.mpos.SehCreateContextResponse | tidak | lib/vendor.samsung.hardware.mpos-V1-ndk.so, lib64/vendor.samsung.hardware.mpos-V1-ndk.so
vendor.samsung.hardware.nfc | tidak | etc/vintf/compatibility_matrix.device.xml, framework/framework.jar, lib/libnfc_vendor_extn.so, lib64/libnfc_vendor_extn.so
vendor.samsung.hardware.nfc_aidl.ISehNfc | tidak | lib/libnfc_vendor_extn.so, lib64/libnfc_vendor_extn.so
vendor.samsung.hardware.radio | tidak | etc/vintf/compatibility_matrix.device.xml, framework/framework.jar, lib64/vendor.samsung.hardware.radio-V1-ndk.so, lib64/vendor.samsung.hardware.radio.bridge-V1-ndk.so
vendor.samsung.hardware.radio.SehRadioResponseInfo | tidak | lib64/vendor.samsung.hardware.radio-V1-ndk.so
vendor.samsung.hardware.radio.bridge | tidak | bin/multiclientd, etc/vintf/compatibility_matrix.device.xml, lib64/vendor.samsung.hardware.radio.bridge-V1-ndk.so, lib64/vendor.samsung.hardware.radio.bridge@2.0.so …
vendor.samsung.hardware.radio.bridge.ISehRadioBridge | tidak | lib64/vendor.samsung.hardware.radio.bridge-V1-ndk.so
vendor.samsung.hardware.radio.bridge.ISehRadioBridgeIndication | tidak | lib64/vendor.samsung.hardware.radio.bridge-V1-ndk.so
vendor.samsung.hardware.radio.bridge.ISehRadioBridgeResponse | tidak | lib64/vendor.samsung.hardware.radio.bridge-V1-ndk.so
vendor.samsung.hardware.radio.channel | tidak | etc/vintf/compatibility_matrix.device.xml, priv-app/EpdgService/EpdgService.apk, priv-app/imsservice/imsservice.apk
vendor.samsung.hardware.radio.data | tidak | etc/vintf/compatibility_matrix.device.xml
vendor.samsung.hardware.radio.messaging | tidak | etc/vintf/compatibility_matrix.device.xml
vendor.samsung.hardware.radio.network | tidak | etc/vintf/compatibility_matrix.device.xml
vendor.samsung.hardware.radio.satellite | tidak | etc/vintf/compatibility_matrix.device.xml
vendor.samsung.hardware.radio.satelliteservice | tidak | etc/vintf/compatibility_matrix.device.xml
vendor.samsung.hardware.radio.sim | tidak | etc/vintf/compatibility_matrix.device.xml
vendor.samsung.hardware.security.drk | tidak | bin/dumpstate, etc/vintf/compatibility_matrix.device.xml, lib/lib_vnd_client.dk.samsung.so, lib/libvkjni.so …
vendor.samsung.hardware.security.engmode | tidak | etc/vintf/compatibility_matrix.device.xml, lib/lib.engmode.samsung.so, lib/vendor.samsung.hardware.security.engmode@1.0.so, lib64/lib.engmode.samsung.so …
vendor.samsung.hardware.security.fkeymaster | tidak | etc/vintf/compatibility_matrix.device.xml, lib64/com.samsung.security.fabric.cryptod-V1-cpp.so, lib64/vendor.samsung.hardware.security.fkeymaster-V1-cpp.so, lib64/vendor.samsung.hardware.security.fkeymaster-V1-ndk.so
vendor.samsung.hardware.security.fkeymaster.ISehFkeymaster | tidak | lib64/vendor.samsung.hardware.security.fkeymaster-V1-ndk.so
vendor.samsung.hardware.security.fkeymaster.SehKeyParameter | tidak | lib64/vendor.samsung.hardware.security.fkeymaster-V1-ndk.so
vendor.samsung.hardware.security.hdcp.keyprovisioning | tidak | bin/qchdcpkprov, etc/vintf/compatibility_matrix.device.xml, lib64/vendor.samsung.hardware.security.hdcp.keyprovisioning@1.0.so
vendor.samsung.hardware.security.hermes | tidak | etc/vintf/compatibility_matrix.device.xml
vendor.samsung.hardware.security.rtts | tidak | lib/libvkjni.so, lib64/libvkjni.so
vendor.samsung.hardware.security.sem | tidak | lib/libsec_semHal.so, lib/vendor.samsung.hardware.security.sem@1.0.so, lib64/libsec_semHal.so, lib64/vendor.samsung.hardware.security.sem@1.0.so
vendor.samsung.hardware.security.skpm | tidak | lib/libsec_skpmHal.so, lib/vendor.samsung.hardware.security.skpm@1.0.so, lib64/libsec_skpmHal.so, lib64/vendor.samsung.hardware.security.skpm@1.0.so
vendor.samsung.hardware.security.spqckeymaster | tidak | bin/keystore2
vendor.samsung.hardware.security.spqckeymaster.ISehPQCOperationout | tidak | bin/keystore2
vendor.samsung.hardware.security.spqckeymaster.ISehPQCkeymaster | tidak | bin/keystore2
vendor.samsung.hardware.security.spqckeymaster.ISehPQCkeymasterr | tidak | bin/keystore2
vendor.samsung.hardware.security.ssu | tidak | etc/vintf/compatibility_matrix.device.xml
vendor.samsung.hardware.security.vaultkeeper | tidak | etc/vintf/compatibility_matrix.device.xml, lib/libvkmanager.so, lib/vendor.samsung.hardware.security.vaultkeeper@2.0.so, lib64/libvkmanager.so …
vendor.samsung.hardware.security.widevine.keyprov | tidak | bin/bsd, etc/vintf/compatibility_matrix.device.xml, lib/libsec_wvkprov_serverHal.so, lib/vendor.samsung.hardware.security.widevine.keyprov@1.0.so …
vendor.samsung.hardware.security.wsm | tidak | lib/libhal.wsm.samsung.so, lib64/libhal.wsm.samsung.so
vendor.samsung.hardware.security.wsm.service | tidak | etc/vintf/compatibility_matrix.device.xml, lib/libhal.wsm.samsung.so, lib/vendor.samsung.hardware.security.wsm.service-V1-ndk.so, lib64/libhal.wsm.samsung.so …
vendor.samsung.hardware.security.wsm.service.ISehWsm | tidak | lib/vendor.samsung.hardware.security.wsm.service-V1-ndk.so, lib64/vendor.samsung.hardware.security.wsm.service-V1-ndk.so
vendor.samsung.hardware.security.wsm.service.SehVersion | tidak | lib/vendor.samsung.hardware.security.wsm.service-V1-ndk.so, lib64/vendor.samsung.hardware.security.wsm.service-V1-ndk.so
vendor.samsung.hardware.snap | tidak | etc/vintf/compatibility_matrix.device.xml, lib64/libsnap_aidl.snap.samsung.so, lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.ISehSnap | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.ISehSnapCallback | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehDataBuffer | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehDataBufferV4 | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehDataBufferV5 | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehEdenConfiguration | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehInputShape | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehQuantDequantInfo | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehSerializedGpuCacheBinary | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehSignatureNames | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehSnapOptions | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehSnapTvmQnnCacheOption | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehSnapVersion | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehStringVector | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehTensorSize | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehUserDefinedLayer | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.snap.SehVersionBuffer | tidak | lib64/vendor.samsung.hardware.snap-V3-ndk.so
vendor.samsung.hardware.sysinput | tidak | etc/vintf/compatibility_matrix.device.xml, framework/secinputdev-service.jar
vendor.samsung.hardware.sysinput.ISehSysInputDev | tidak | framework/secinputdev-service.jar
vendor.samsung.hardware.thermal | tidak | etc/vintf/compatibility_matrix.device.xml, framework/framework.jar
vendor.samsung.hardware.tlc.blockchain | tidak | etc/vintf/compatibility_matrix.device.xml, lib/hidl_tlc_blockchain_comm_client.so, lib/vendor.samsung.hardware.tlc.blockchain@1.0.so, lib64/hidl_tlc_blockchain_comm_client.so …
vendor.samsung.hardware.tlc.ddar | tidak | etc/vintf/compatibility_matrix.device.xml, lib/hidl_comm_ddar_client.so, lib/vendor.samsung.hardware.tlc.ddar@1.0.so, lib64/hidl_comm_ddar_client.so …
vendor.samsung.hardware.tlc.ddar.ISehDdar | tidak | framework/services.jar
vendor.samsung.hardware.tlc.hdm | tidak | etc/vintf/compatibility_matrix.device.xml, lib/libandroid_servers.so, lib/vendor.samsung.hardware.tlc.hdm@1.0.so, lib/vendor.samsung.hardware.tlc.hdm@1.1.so …
vendor.samsung.hardware.tlc.iccc | tidak | etc/vintf/compatibility_matrix.device.xml, lib/hidl_comm_iccc_client.so, lib/vendor.samsung.hardware.tlc.iccc@1.0.so, lib64/hidl_comm_iccc_client.so …
vendor.samsung.hardware.tlc.kg | tidak | etc/vintf/compatibility_matrix.device.xml, lib/aidl_comm_kg_client.so, lib/vendor.samsung.hardware.tlc.kg-V2-ndk.so, lib64/aidl_comm_kg_client.so …
vendor.samsung.hardware.tlc.kg.ISehKg | tidak | lib/aidl_comm_kg_client.so, lib/vendor.samsung.hardware.tlc.kg-V2-ndk.so, lib64/aidl_comm_kg_client.so, lib64/vendor.samsung.hardware.tlc.kg-V2-ndk.so
vendor.samsung.hardware.tlc.mpos_tui | tidak | etc/vintf/compatibility_matrix.device.xml, lib/libhidl_comm_mpos_tui_client.so, lib/vendor.samsung.hardware.tlc.mpos_tui@1.0.so, lib64/libhidl_comm_mpos_tui_client.so …
vendor.samsung.hardware.tlc.payment | tidak | etc/vintf/compatibility_matrix.device.xml, lib/hidl_tlc_payment_comm_client.so, lib/vendor.samsung.hardware.tlc.payment@1.0.so, lib64/hidl_tlc_payment_comm_client.so …
vendor.samsung.hardware.tlc.ucm | tidak | etc/vintf/compatibility_matrix.device.xml, lib/libucm_tlc_hidl_api.so, lib/vendor.samsung.hardware.tlc.ucm@2.0.so, lib64/libucm_tlc_hidl_api.so …
vendor.samsung.hardware.vibrator | tidak | lib/libandroid_servers.so, lib/libvibratorservice.so, lib/vendor.samsung.hardware.vibrator-V5-ndk.so, lib/vendor.samsung.hardware.vibrator@2.0.so …
vendor.samsung.hardware.vibrator.ISehVibrator | tidak | lib/vendor.samsung.hardware.vibrator-V5-ndk.so, lib64/vendor.samsung.hardware.vibrator-V5-ndk.so
vendor.samsung.hardware.vibrator.SehCommonInputffPacket | tidak | lib/vendor.samsung.hardware.vibrator-V5-ndk.so, lib64/vendor.samsung.hardware.vibrator-V5-ndk.so
vendor.samsung.hardware.vibrator.SehHapticEnginePacket | tidak | lib/vendor.samsung.hardware.vibrator-V5-ndk.so, lib64/vendor.samsung.hardware.vibrator-V5-ndk.so
vendor.samsung.hardware.vibrator.SehHybridHapticEnginePacket | tidak | lib/vendor.samsung.hardware.vibrator-V5-ndk.so, lib64/vendor.samsung.hardware.vibrator-V5-ndk.so
vendor.samsung.hardware.vibrator.SehPlaybackPacket | tidak | lib/vendor.samsung.hardware.vibrator-V5-ndk.so, lib64/vendor.samsung.hardware.vibrator-V5-ndk.so
vendor.samsung.hardware.wifi | tidak | bin/dumpstate, etc/vintf/compatibility_matrix.device.xml, framework/semwifi-service.jar
vendor.samsung.hardware.wifi.ISehWifi | tidak | bin/dumpstate
vendor.samsung.hardware.wifi.hostapd | tidak | framework/semwifi-service.jar
vendor.samsung.hardware.wifi.nan | tidak | etc/vintf/compatibility_matrix.device.xml, framework/semwifi-service.jar
vendor.samsung.hardware.wifi.supplicant | tidak | framework/semwifi-service.jar
```

### 3. Servis init system: 123 servis, binary hilang: 4
```
traced_relay: /system/bin/traced_relay  (perfetto.rc)
edmaudit: /system/bin/edmaudit  (init.rc)
iod: /vendor/bin/iod  (init.rc)
hcgcd: /vendor/bin/hcgcd  (init.rc)
```

### 4. Library vendor/odm: 1947 ELF dicek, VNDK v30 berisi 286 lib
Library yang dibutuhkan vendor tapi TIDAK ada di vendor/odm/VNDK v30/system (2):
```
libgcc.so  ← lib/rfsa/adsp/capi_v2_aptX_CLHDAD_Encoder.so, lib/rfsa/adsp/capi_v2_aptX_Classic.so, lib/rfsa/adsp/capi_v2_aptX_HD.so, lib/rfsa/adsp/libSuperSensor_skel.so …
ubwcdma_dynlib.so  ← lib/rfsa/adsp/libcvpdsp_skel.so
```
```
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_system/system/system_ext/etc/selinux/mapping/30.0.cil: 468 statement dibuang/diringkas
/home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_product/etc/selinux/mapping/30.0.cil: 0 statement dibuang/diringkas
versi policy vendor: 30.0
  /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_system/system/etc/selinux/plat_sepolicy.cil
  /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_system/system/etc/selinux/mapping/30.0.cil
  /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_system/system/etc/selinux/mapping/30.0.compat.cil
  /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_system/system/system_ext/etc/selinux/system_ext_sepolicy.cil
  /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_system/system/system_ext/etc/selinux/mapping/30.0.cil
  /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_product/etc/selinux/product_sepolicy.cil
  /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_product/etc/selinux/mapping/30.0.cil
  /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_vendor/etc/selinux/plat_pub_versioned.cil
  /home/runner/work/vayu-coloros-port/vayu-coloros-port/work/mnt/chk_vendor/etc/selinux/vendor_sepolicy.cil
SECILC_EXIT=0
domain dibuat permissive: 609 (sudah permissive sebelumnya: 0)
patch 4: policy + semua domain permissive LOLOS secilc

## APEX (nama → file)
```
com.android.adbd chk_system/system/apex/com.google.android.adbd_compressed.apex
com.android.adservices chk_system/system/apex/com.google.android.adservices_compressed.apex
com.android.apex.cts.shim chk_system/system/apex/com.android.apex.cts.shim.apex
com.android.appsearch chk_system/system/apex/com.google.android.appsearch_compressed.apex
com.android.art chk_system/system/apex/com.google.android.art_compressed.apex
com.android.bt chk_system/system/apex/com.android.bt.apex
com.android.cellbroadcast chk_system/system/apex/com.google.android.cellbroadcast_compressed.apex
com.android.conscrypt chk_system/system/apex/com.google.android.conscrypt_compressed.apex
com.android.devicelock chk_system/system/apex/com.android.devicelock.apex
com.android.extservices chk_system/system/apex/com.google.android.extservices_tplus_compressed.apex
com.android.healthfitness chk_system/system/apex/com.google.android.healthfitness_compressed.apex
com.android.i18n chk_system/system/apex/com.android.i18n.apex
com.android.ipsec chk_system/system/apex/com.google.android.ipsec_compressed.apex
com.android.media chk_system/system/apex/com.google.android.media_compressed.apex
com.android.media.swcodec chk_system/system/apex/com.google.android.media.swcodec_compressed.apex
com.android.mediaprovider chk_system/system/apex/com.google.android.mediaprovider_compressed.apex
com.android.neuralnetworks chk_system/system/apex/com.google.android.neuralnetworks_compressed.apex
com.android.os.statsd chk_system/system/apex/com.google.android.os.statsd_compressed.apex
com.android.permission chk_system/system/apex/com.google.android.permission_compressed.apex
com.android.profiling chk_system/system/apex/com.android.profiling.capex
com.android.resolv chk_system/system/apex/com.google.android.resolv_compressed.apex
com.android.rkpd chk_system/system/apex/com.google.android.rkpd_compressed.apex
com.android.runtime chk_system/system/apex/com.android.runtime.apex
com.android.scheduling chk_system/system/apex/com.google.android.scheduling_compressed.apex
com.android.sdkext chk_system/system/apex/com.google.android.sdkext_compressed.apex
com.android.tethering chk_system/system/apex/com.android.tethering.capex
com.android.tzdata chk_system/system/apex/com.google.android.tzdata6.apex
com.android.uprobestats chk_system/system/apex/com.android.uprobestats.capex
com.android.uwb chk_system/system/apex/com.android.uwb.capex
com.android.virt chk_system/system/apex/com.android.virt.apex
com.android.vndk.v30 chk_system/system/system_ext/apex/com.android.vndk.v30.apex
com.android.wifi chk_system/system/apex/com.android.wifi.capex
com.google.android.configinfrastructure chk_system/system/apex/com.google.android.configinfrastructure_compressed.apex
com.google.android.ondevicepersonalization chk_system/system/apex/com.google.android.ondevicepersonalization_compressed.apex
com.samsung.android.lifeguard chk_system/system/apex/com.samsung.android.lifeguard.signed.apex
com.samsung.android.shell chk_system/system/apex/com.samsung.android.shell.apex
com.samsung.android.spqr chk_system/system/apex/com.samsung.android.spqr.apex
libstagefright_flacdec.so chk_system/system/apex/com.samsung.android.media.extractor_signed.apex
libz.so chk_system/system/apex/com.samsung.android.media.imagecodec.system.signed.apex
```
- APEX: 39 paket, tidak ada nama ganda
-rw-r--r-- 1 root root 91K Nov 27 18:09 /home/runner/work/vayu-coloros-port/vayu-coloros-port/out/info_v6.tar.gz
```
- SELinux: policy system One UI + vendor MIUI berhasil disusun ✅

## Ukuran
```
system         5595 MiB
product         851 MiB
vendor         1597 MiB
odm               1 MiB
total 8045 MiB / grup 8700 MiB
```
-rw-r--r-- 1 root root 2.4K Nov 27 18:09 /home/runner/work/vayu-coloros-port/vayu-coloros-port/out/ambil_log_oneui_vayu.zip

## Paket super.img (untuk TWRP)
```
-rw-r--r-- 1 root   root   1.9G Nov 27 18:15 OneUI8_vayu_v6_G990BXXSLIZH2_super.7z.001
-rw-r--r-- 1 root   root   1.4G Nov 27 18:15 OneUI8_vayu_v6_G990BXXSLIZH2_super.7z.002
-rw-r--r-- 1 root   root   2.4K Nov 27 18:09 ambil_log_oneui_vayu.zip
-rw-r--r-- 1 root   root   128M Nov 27 18:09 boot.img
-rw-r--r-- 1 root   root     95 Nov 27 18:09 cmdline_port.txt
-rw-r--r-- 1 root   root    32M Nov 27 18:09 dtbo.img
-rw-r--r-- 1 root   root    91K Nov 27 18:09 info_v6.tar.gz
-rw-r--r-- 1 runner runner 1.5M Nov 27 17:54 odm.img
-rw-r--r-- 1 root   root   852M Nov 27 18:09 product.img
-rw-r--r-- 1 root   root   814K Nov 27 18:09 ramdisk_port.gz
-rw-r--r-- 1 root   root     48 Nov 27 18:14 super.img.zst.md5
-rw-r--r-- 1 root   root   5.5G Nov 27 18:09 system.img
-rw-r--r-- 1 root   root   8.0K Nov 27 18:09 vbmeta.img
-rw-r--r-- 1 root   root   4.0K Nov 27 18:09 vbmeta_system.img
-rw-r--r-- 1 root   root   1.6G Nov 27 18:09 vendor.img
```
total 3.3G
-rw-r--r-- 1 root root  22M Nov 27 18:14 OneUI8_vayu_v6_G990BXXSLIZH2_flasher_superimg.zip
-rw-r--r-- 1 root root 1.9G Nov 27 18:15 OneUI8_vayu_v6_G990BXXSLIZH2_super.7z.001
-rw-r--r-- 1 root root 1.4G Nov 27 18:15 OneUI8_vayu_v6_G990BXXSLIZH2_super.7z.002
-rw-r--r-- 1 root root 2.4K Nov 27 18:09 ambil_log_oneui_vayu.zip
-rw-r--r-- 1 root root  91K Nov 27 18:09 info_v6.tar.gz
-rw-r--r-- 1 root root   48 Nov 27 18:14 super.img.zst.md5
