# Temuan inspeksi #1 (2026-11-18)

## Base: LineageOS 23.2 vayu
- Android 16 (SDK 36), vendor `ro.board.api_level=202504`, **tanpa `ro.vndk.version`** (VNDK sudah dihapus).
- Partisi ext4: system 3.1 GB, system_ext 1.6 GB, product 2.4 GB, vendor 1.37 GB, odm 1.6 MB.
- Grup super `qti_dynamic_partitions` maksimum **9 122 611 200 byte** (non-A/B, retrofit tidak).
- VINTF vendor target-level 6.

## Port: ColorOS 16.1 (OnePlus Ace 5 / PKG110) untuk sweet
- system/system_ext/product = ColorOS 16 (SDK 36), semua my_* sudah digabung ke dalam `system/`.
- **vendor = vendor stock MIUI 14 sweet (Android 13, `ro.vndk.version=30`)**, bukan vendor AOSP.
- system_ext membawa `com.android.vndk.v30.apex` → untuk vendor VNDK 30.
- **odm diganti odm OPLUS** (HAL charger, wifi aidl, performance, dolby, dll) + prop `ro.oplus.*`.
- Ukuran (erofs): system 4.7 GB, system_ext 942 MB, product 65 MB, vendor 841 MB, odm 17 MB; super sweet 9 126 805 504 byte.
- Ada `cust.img` 1 GB (belum diperiksa).

## Kesimpulan
Resep porter = **system ColorOS + vendor stock MIUI 14 (A13, VNDK 30) + odm OPLUS**.
Padanan paling dekat untuk vayu = **vendor stock MIUI 14 vayu** (juga first_api_level 30), bukan vendor LineageOS A16.
Langkah berikut: inspeksi ROM stock MIUI 14 vayu untuk memastikan `ro.vndk.version` dan ukuran vendor.
