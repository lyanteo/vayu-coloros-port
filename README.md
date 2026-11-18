# vayu-coloros-port

Port ColorOS 16.1 (dari port Redmi Note 10 Pro / sweet, sumber OnePlus Ace 5) ke **Poco X3 Pro (vayu)**,
memakai **LineageOS 23.2 (Android 16)** sebagai base vendor/odm/boot.

## Tahap
1. **Inspeksi** – `Actions > 1 - Inspeksi ROM > Run workflow`. Hasil: ringkasan di halaman run + artifact `laporan-inspeksi`.
2. Port & build (menyusul setelah laporan inspeksi dibaca).

> ⚠️ Jangan flash zip port sweet langsung ke vayu. Backup persist/EFS sebelum flash apa pun.

## Tahap 2 – Rakit
`Actions > 2 - Rakit ColorOS untuk vayu > Run workflow`.
Hasil: **Release** berisi `super_XX.img`, `boot.img`, `dtbo.img`, `vbmeta*.img`, `flash_windows.bat`, `flash_linux.sh`,
plus laporan cek otomatis (VINTF ganda, library hilang, sisa prop sweet, ukuran super).

Resep: system/system_ext/product ColorOS (erofs, apa adanya) + vendor/odm/boot vayu dari port HyperOS
+ isi odm OPLUS dari port sweet + baris fstab erofs + mode debug.
