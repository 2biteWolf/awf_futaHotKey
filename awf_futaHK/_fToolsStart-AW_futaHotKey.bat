@echo off
setlocal
for %%I in ("%~dp0..") do set "ROOT=%%~fI"
taskkill /IM AW_futaHotKey.exe /F >nul 2>&1
taskkill /IM AW_futaHotKey-host.exe /F >nul 2>&1
start "" "%ROOT%\AW_futaHotKey.exe" "%ROOT%\AW_futaHotKey.ahk"
