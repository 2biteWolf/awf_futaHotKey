@echo off
setlocal
set "HERE=%~dp0"
set "OPENER=%HERE%Open-Master.bat"

rem .fhkmaster is ours — Windows will let you keep Chrome/Open-Master as default.
rem Do not use .html here; Edge owns that.
reg add "HKCU\Software\Classes\.fhkmaster" /ve /d "AW_futaHotKey.Master" /f >nul
reg add "HKCU\Software\Classes\AW_futaHotKey.Master" /ve /d "AW_futaHotKey Master" /f >nul
reg add "HKCU\Software\Classes\AW_futaHotKey.Master\shell\open\command" /ve /d "\"%OPENER%\" \"%%1\"" /f >nul

echo Registered .fhkmaster -^> _fTools\Open-Master.bat -^> Chrome
echo Double-click AW_futaHotKey-Master.fhkmaster after this.
pause
