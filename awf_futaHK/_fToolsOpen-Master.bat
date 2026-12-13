@echo off
setlocal
set "HERE=%~dp0"
rem Tools live in _fTools; program root is parent
for %%I in ("%HERE%..") do set "ROOT=%%~fI"
set "HTML=%ROOT%\AW_futaHotKey-Master.html"
set "HOST=%ROOT%\Master-Host.ps1"
set "PORT=19747"
set "URL=http://127.0.0.1:%PORT%/AW_futaHotKey-Master.html"
set "CFG=%USERPROFILE%\Documents\AW_futaHotKey\config.ini"
if not exist "%HTML%" (
  echo Master page not found in program folder.
  pause
  exit /b 1
)
if not exist "%USERPROFILE%\Documents\AW_futaHotKey" mkdir "%USERPROFILE%\Documents\AW_futaHotKey"
if exist "%HOST%" (
  start "" /MIN powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%HOST%" -Root "%ROOT%" -Port %PORT% -ConfigPath "%CFG%"
  ping -n 2 127.0.0.1 >nul
)
set "CHROME="
if exist "%LocalAppData%\Google\Chrome\Application\chrome.exe" set "CHROME=%LocalAppData%\Google\Chrome\Application\chrome.exe"
if not defined CHROME if exist "%ProgramFiles%\Google\Chrome\Application\chrome.exe" set "CHROME=%ProgramFiles%\Google\Chrome\Application\chrome.exe"
if not defined CHROME if exist "%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe" set "CHROME=%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe"
if defined CHROME (
  start "" "%CHROME%" --new-window "%URL%"
  exit /b 0
)
echo Google Chrome was not found. Install Chrome.
pause
exit /b 1
