# awf_futaHotKey
# v1.0.21
_Portable Windows hold-to-open launcher. No installer._

# Description

This is **Windows portable app** for the convenient and rapid creation and use of shortcuts to frequently accessed applications, folders, and links—without the need to open File Explorer, a browser, or a console.


The core concept is a "hotbar," **similar to the skill bars found in RPGs or other games**.
By holding down the right mouse button **(RMB)** for a set duration—with both the delay and the visual display being customizable—a radial **cross-shaped** menu appears. You can then select a category _(folders, links, or apps)_ using the **WASD keys** and trigger a pre-configured shortcut by pressing one of the number keys (1–6).

<img width="454" height="402" alt="Screenshot 2026-12-05 194719" src="https://github.com/user-attachments/assets/4e31a491-2dc5-4924-9ef5-611f62801cc6" />


INSTALL
1. Unzip → folder AW_futaHotKey/ (keep exe, ahk, html, assets, _fTools together).
2. Double-click AW_futaHotKey.exe
3. Lime F appears in the tray. No window. That is the app.

First run: SmartScreen may ask. Allow.
Start with Windows is ON by default (tray / Settings). It writes a shortcut
into the user Startup folder — moving the folder is OK if you run the exe once
so the shortcut is refreshed.

CONFIG / USERDATA
Settings and binds live under:
  %USERPROFILE%\Documents\AW_futaHotKey\
separate from the program folder, so zip updates do not wipe data.
(No config.ini ships inside the release zip.)

MASTER (browser editor)
- File: AW_futaHotKey-Master.html (same folder as the exe)
- Open: tray → Master, or Open-Master.bat / _fTools\Open-Master.bat
- Chrome is used if installed; otherwise Windows asks which browser.
- Edit names, bank kinds (folder | app | links), presets 1–6, theme/scales. SAVE.
- THEME is per preset. Switch 1–6: whole HUD/Master recolours.

BANK KINDS (1.0.18+)
- folder / app — classic Explorer / launch cells
- links — 6-row list, open URL in browser; Alt+title; Master can convert folder→app→links
- ~ + click on a links row binds URL from clipboard (save/cancel; no InputBox) — 1.0.19
- Contextual bottom HUD hints (Q / ~ / kind) — 1.0.20
- Short RMB is replayed after the hotkey returns, so the click reaches Windows. Same HUD as 1.0.20 — 1.0.21

USE
- Hold right mouse (default 1000ms) anywhere → HUD
- W/D folders, A/S apps, Q presets, ~ + cell bind
- Mouse wheel (HUD): Q on = preset ±1 (1…6); Q off = W/A/S/D cycle
- Tray: Settings, Master, mute, pause in game, start with Windows, Exit
- pause in game ON: fullscreen → hook off

Uninstall: Settings → start with Windows OFF, tray Exit, delete the program folder.
Optional: delete Documents\AW_futaHotKey\ if you want a full wipe.
