@echo off
setlocal
set "DATA=%USERPROFILE%\Documents\AW_futaHotKey"
echo.
echo  AW_futaHotKey — CLEAR ALL DATA
echo  This deletes userdata in:
echo    %DATA%
echo  (config.ini, debug.log, reload flags, backups in that folder)
echo  The portable program folder is NOT touched.
echo.
choice /C YN /M "Delete all HotKey userdata"
if errorlevel 2 (
  echo Cancelled.
  pause
  exit /b 0
)
if errorlevel 1 (
  if exist "%DATA%\config.ini" del /f /q "%DATA%\config.ini"
  if exist "%DATA%\debug.log" del /f /q "%DATA%\debug.log"
  if exist "%DATA%\reload.flag" del /f /q "%DATA%\reload.flag"
  if exist "%DATA%\force_bind" del /f /q "%DATA%\force_bind"
  if exist "%DATA%\force_hud" del /f /q "%DATA%\force_hud"
  echo Done. Restart AW_futaHotKey for defaults.
  pause
  exit /b 0
)
