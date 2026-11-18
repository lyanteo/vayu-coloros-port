@echo off
title Flash ColorOS port - Poco X3 Pro (vayu)
echo ==========================================================
echo  ColorOS port untuk POCO X3 Pro (vayu)
echo  HP harus dalam mode FASTBOOT (Power + Volume Bawah)
echo  PERINGATAN: semua data di HP akan DIHAPUS (format data)
echo  Pastikan sudah backup persist/EFS (IMEI)!
echo ==========================================================
fastboot devices
fastboot getvar product 2>&1 | findstr /i "vayu" >nul || (echo HP bukan vayu atau tidak terdeteksi! & pause & exit /b 1)
set /p OK=Ketik YA untuk lanjut: 
if /i not "%OK%"=="YA" exit /b 1
fastboot flash boot boot.img || goto gagal
if exist dtbo.img fastboot flash dtbo dtbo.img || goto gagal
fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img || goto gagal
if exist vbmeta_system.img fastboot --disable-verity --disable-verification flash vbmeta_system vbmeta_system.img
for %%f in (super_*.img) do (
  echo Flash %%f ...
  fastboot flash super %%f || goto gagal
)
fastboot erase metadata
fastboot -w || goto gagal
fastboot reboot
echo Selesai. Booting pertama bisa 5-10 menit.
pause
exit /b 0
:gagal
echo Flash GAGAL. Jangan reboot, kirim pesan error ini.
pause
exit /b 1
