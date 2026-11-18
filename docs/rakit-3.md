# Rakit #3 (2026-11-18) – build uji pertama

Release: `rakit-3`. Total super 7214 MiB / 8702 MiB.

## Cek otomatis
- fstab vendor (port HyperOS) sudah punya baris erofs; fstab ramdisk boot ditambah erofs untuk system/system_ext/product.
- HAL ganda: `android.hardware.drm` (vendor & odm) — kemungkinan beda instance, dipantau.
- Library hilang (diperkirakan tidak menghalangi boot, hanya fitur):
  - commcenter (libdmtp) → layanan communication center OPLUS
  - `libstagefright_foundation-v33.so` → Dolby
  - `android.hardware.wifi.supplicant@1.0.so` → wifi OPLUS
  - `libsubsys-service.so` → `libqti-radio-service.so` dari odm sweet
- **Risiko RIL**: odm membawa `libqti-radio-service.so` / `subsys_daemon` dari sweet. Karena /odm/lib64 dicari sebelum /vendor/lib64,
  ini bisa menimpa library radio vayu → sinyal/panggilan bermasalah. Kandidat pertama untuk dibuang kalau RIL rusak.
