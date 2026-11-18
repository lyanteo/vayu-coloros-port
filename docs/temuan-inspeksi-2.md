# Temuan inspeksi #2 – port HyperOS 2 (A15) untuk vayu

File: Hyper_OS2.0.214.0.VLBCNXM_A15_POCOX3PRO.zip (super terpecah 13 bagian + firmware MIUI 14).

- **vendor = vendor vayu dengan `ro.vndk.version=30`** (fingerprint OS2.0.213.0.VLCCNXM), ext4, 1.6 GB image.
- system_ext membawa APEX VNDK v30, v31, v32, v33.
- odm vayu (Xiaomi) target-level 5, 1.5 MB. Ada partisi `mi_ext`.
- Semua partisi **ext4** (bukan erofs).
- Grup super maksimum **9 124 708 352 byte**.

## Kesimpulan
Vendor vayu VNDK 30 ini sama "jenisnya" dengan vendor sweet (VNDK 30) yang dipakai port ColorOS.
Rencana tahap 2:
- vendor + boot + odm-dasar vayu ← port HyperOS vayu (terbukti booting di vayu)
- system + system_ext + product + odm-OPLUS ← port ColorOS sweet
- prop/overlay sweet → vayu
- **Risiko**: image ColorOS berformat erofs, sementara port HyperOS vayu memakai ext4 → perlu dipastikan kernel vayu mendukung erofs, atau image diubah ke ext4 dengan label SELinux.
