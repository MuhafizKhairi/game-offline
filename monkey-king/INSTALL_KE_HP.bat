@echo off
title Monkey King Offline - Installer USB (Android)
echo ============================================================
echo   Monkey King: Arena of Heroes (Full Offline Edition)
echo   Installer Otomatis via Kabel USB (ADB)
echo ============================================================
echo.
echo Pastikan sebelum lanjut:
echo   1. ADB Platform-Tools sudah terpasang di PC
echo   2. Debugging USB aktif di HP (POCO/Xiaomi: aktifkan juga Instal via USB)
echo   3. Kabel data USB tercolok dalam mode Transfer File
echo   4. Versi Play Store (jika ada) sudah di-uninstall
echo.
pause
powershell -ExecutionPolicy Bypass -File "%~dp005_Build_And_Repack_Tools\push_to_real_device_usb.ps1" -Action All
echo.
pause
