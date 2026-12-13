@echo off
setlocal
set "HERE=%~dp0"
taskkill /IM AW_futaHotKey.exe /F >nul 2>&1
taskkill /IM AW_futaHotKey-host.exe /F >nul 2>&1
start "" "%HERE%AW_futaHotKey.exe" "%HERE%AW_futaHotKey.ahk"
