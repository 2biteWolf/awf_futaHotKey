#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent
FileEncoding "UTF-8"
CoordMode "Mouse", "Screen"
SetTitleMatchMode 2

App.Start()

class App {
    ; =====================================================================
    ; Architecture (game-style modules — keep light, plug features here):
    ;   Banks:  type modules — folder | app | links (BankKind dispatch)
    ;   Pipeline: SetPresetGroupData → NormKind/kinds → InitLinkPaths
    ;             → CheckLostPaths → DrawBanksUi → RefreshIfChanged
    ;   Presets: SwitchPreset = StorePreset(old) → SetPresetGroupData(n)
    ;   Wheel (HUD): Q on = preset±1 clamp 1..6 (keep Q); Q off = W/A/S/D cycle
    ;   Config:  Load / ReloadFromDisk finish via SetPresetGroupData
    ;   Master:  JS mirrors setPresetGroupData / checkLostPaths / paint
    ; Future HUD/settings modules should hook this pipeline, not fork it.
    ; =====================================================================
    static VER := "1.0.21"
    static CELL := 6
    static BANKS := ["w", "a", "s", "d"]
    ; === Bank modules: folder | app | links — preset pipeline owns init ===
    static KIND := Map("w", "folder", "d", "folder", "a", "app", "s", "app")
    static CAP := Map("w", "FOLDER", "a", "APP", "s", "APP", "d", "FOLDER")
    static kinds := Map("w", "folder", "d", "folder", "a", "app", "s", "app")
    static TINT := ["e0c04a", "6a8a4a", "3d6ea8", "8a4a6a", "8a6a4a", "4a6a8a"]
    static FOLDER_BODY := ["e0c04a", "6a8a4a", "3d6ea8", "8a4a6a", "8a6a4a", "4a6a8a"]
    static FOLDER_TAB := ["c9a227", "99e550", "7eb3e8", "e55099", "e5c550", "50a0e5"]
    static COL_BG := "0d0b12"
    static COL_FILL := "222034"
    static COL_CELL := "1a1826"
    static COL_PANEL := "2e2c42"
    static COL_LIME := "99e550"
    static COL_MUTED := "6a8a4a"
    static KW := 84
    static KH := 72
    static KG := 6
    static CW := 132
    static CH := 148
    static CG := 8

    static COL_KEY := "FF00FF"
    static cfg := {holdMs: 1000, pauseInGame: true, manualMute: false, autostart: true, scale: 3, textScale: 3, cellScale: 3, overlay: 70, setScale: 3, bright: 0, contrast: 0, clearApps: true, clearFolders: true, hints: true, charge: true, theme: "default", pal: {bg: "0d0b12", fill: "222034", accent: "99e550", muted: "6a8a4a"}}
    static PAL_DEF := {bg: "0d0b12", fill: "222034", accent: "99e550", muted: "6a8a4a"}
    static custCols := 0
    static SCALE := [0.8, 0.9, 1.0, 1.25, 1.5]
    static SCALE_LBL := ["80", "90", "100", "125", "150"]
    static layout := Map()
    static presets := []
    static hudGui := 0
    static hudHwnds := []
    static hudOpen := false
    static overlayGui := 0
    static panelGui := 0
    static recGui := 0
    static logGui := 0
    static setGui := 0
    static fToolsMenu := 0
    static chargeGui := 0
    static ctrlKeys := Map()
    static ctrlTilde := 0
    static ctrlTildeFill := 0
    static slot := ""
    static tilde := false
    static rec := ""
    static logText := ""
    static logHover := false
    static logs := []
    static fontName := "Consolas"
    static hudX := 0
    static hudY := 0
    static lastTilde := 0
    static lastRecClick := 0
    static hudBmp := 0
    static hudDc := 0
    static hudOld := 0
    static hits := []
    static setHits := []
    static setBmp := 0
    static setTab := "general"
    static setX := -1
    static setY := -1
    static hintGui := 0
    static qmode := false
    static lastWheel := 0
    static preset := 1
    static flashN := 0
    static lastQ := 0
    static iniMTime := ""
    static needCfgRewrite := false

    static MkGui() {
        g := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale -Border -Theme")
        g.BackColor := App.COL_BG
        g.MarginX := 0
        g.MarginY := 0
        return g
    }

    static Naked(ctrl) {
        try DllCall("uxtheme\SetWindowTheme", "ptr", ctrl.Hwnd, "ptr", 0, "ptr", 0)
        return ctrl
    }

    static AddT(g, opt, text := "") {
        c := g.Add("Text", opt, text)
        App.Naked(c)
        return c
    }

    static AddP(g, x, y, w, h, col) {
        c := g.Add("Progress", "x" x " y" y " w" w " h" h " Range0-1 -Smooth Background" col " c" col, 1)
        App.Naked(c)
        return c
    }

    static LimeBox(g, x, y, w, h, fill) {
        App.AddP(g, x, y, w, h, App.COL_LIME)
        return App.AddP(g, x + 1, y + 1, w - 2, h - 2, fill)
    }

    static Start() {
        OnError(ObjBindMethod(App, "KeepAlive"))
        App.LoadFont()
        App.EmptyState()
        hs := App.HudScaleIndex()
        App.cfg.scale := hs
        App.cfg.textScale := hs
        App.cfg.cellScale := hs
        App.cfg.overlay := 85
        App.cfg.setScale := App.WinScaleIndex()
        App.Load()
        App.ApplyTheme()
        if App.needCfgRewrite
            App.Save()
        App.ApplyAutostart()
        App.SetupTray()
        App.iniMTime := App.IniStamp()
        SetTimer(ObjBindMethod(App, "WatchMute"), 800)
        SetTimer(ObjBindMethod(App, "WatchIni"), 800)
        SetTimer(ObjBindMethod(App, "WatchForceHud"), 400)
        SetTimer(ObjBindMethod(App, "WatchForceBind"), 400)
        SetTimer(ObjBindMethod(App, "WatchReloadFlag"), 500)
    }

    static KeepAlive(e, mode) {
        App.hudOpen := false
        App.rec := ""
        try App.CloseHud()
        try App.CancelRec()
        try App.Log("ERR  " e.Message)
        return 1
    }

    static OverWallpaper() {
        try {
            MouseGetPos(, , &hwnd)
            pn := WinGetProcessName(hwnd)
            return InStr(StrLower(pn), "wallpaper") > 0
        }
        return false
    }

    static WinHeld() {
        return GetKeyState("LWin", "P") || GetKeyState("RWin", "P")
    }

    static LoadFont() {
        f := A_ScriptDir "\assets\VT323-Regular.ttf"
        if FileExist(f) {
            DllCall("gdi32\AddFontResourceExW", "Str", f, "UInt", 0x10, "Ptr", 0)
            App.fontName := "VT323"
        }
    }

    static EmptyState() {
        App.layout := Map()
        for bank in App.BANKS {
            row := []
            loop App.CELL
                row.Push({label: "", path: "", tint: 0})
            App.layout[bank] := row
        }
        App.kinds := App.CloneKinds()
        App.presets := []
        loop App.CELL
            App.presets.Push({
                name: "P" A_Index,
                saved: false,
                layout: 0,
                theme: "default",
                pal: App.ClonePal(App.PAL_DEF),
                bright: 0,
                contrast: 0,
                kinds: App.CloneKinds()
            })
    }

    static CfgDir() {
        ; Stable across program-folder updates: Documents\AW_futaHotKey
        return A_MyDocuments "\AW_futaHotKey"
    }

    static CfgPath() {
        dir := App.CfgDir()
        if !DirExist(dir)
            DirCreate(dir)
        dest := dir "\config.ini"
        ; migrate leftover userdata out of the portable program folder / AppData
        for src in [A_ScriptDir "\config.ini", A_AppData "\AW_futaHotKey\config.ini"] {
            if !FileExist(src)
                continue
            if !FileExist(dest) {
                try FileCopy(src, dest, 0)
            } else {
                ; Documents already SoT — stash program-folder copy then remove it
                try FileCopy(src, dir "\config.ini.from_program_folder.bak", 1)
            }
            if (src = A_ScriptDir "\config.ini") {
                try FileMove(src, dir "\config.ini.removed_from_program.ini", 1)
                if FileExist(src)
                    try FileDelete(src)
            }
        }
        return dest
    }

    static IniStamp() {
        p := App.CfgPath()
        if FileExist(p)
            return FileGetTime(p, "M")
        return ""
    }


    static WatchForceBind(*) {
        f := App.CfgDir() "\force_bind"
        if !FileExist(f)
            return
        raw := Trim(FileRead(f, "UTF-8"), " `t`r`n")
        try FileDelete(f)
        if raw = ""
            return
        ; format: bank:index|path   e.g. a:1|C:\...\file.lnk
        parts := StrSplit(raw, "|")
        if parts.Length < 2
            return
        slot := StrSplit(parts[1], ":")
        if slot.Length < 2
            return
        bank := StrLower(slot[1])
        i := Integer(slot[2])
        path := parts[2]
        ok := false
        for b in App.BANKS {
            if b = bank
                ok := true
        }
        if !ok || i < 1 || i > App.CELL
            return
        App.rec := bank ":" i
        App.BindPath(path)
        try FileAppend("FORCEBIND " bank i " " App.layout[bank][i].path "`n", App.CfgDir() "\debug.log", "UTF-8")
    }

    static WatchForceHud(*) {
        force := App.CfgDir() "\force_hud"
        if !FileExist(force)
            return
        try FileDelete(force)
        if App.Muted() {
            try FileAppend("FORCE blocked muted`n", App.CfgDir() "\debug.log")
            return
        }
        App.CloseHud()
        App.OpenHud(A_ScreenWidth // 2, A_ScreenHeight // 2)
        try FileAppend("FORCE open`n", App.CfgDir() "\debug.log")
    }

    static WatchIni(*) {
        if App.hudOpen || App.rec
            return
        st := App.IniStamp()
        if st = "" || st = App.iniMTime
            return
        App.iniMTime := st
        App.ReloadFromDisk("mtime")
    }

    static WatchReloadFlag(*) {
        f := App.CfgDir() "\reload.flag"
        if !FileExist(f)
            return
        try FileDelete(f)
        if App.hudOpen || App.rec
            return
        App.ReloadFromDisk("flag")
    }

    static ReloadFromDisk(why := "disk") {
        App.Load()
        ; Load already ran SetPresetGroupData(preset, false); redraw + soft heal persist
        App.SetPresetGroupData(App.preset, true, false)
        App.iniMTime := App.IniStamp()
        App.Log("RELOAD  " why "  " App.presets[App.preset].name)
    }


    ; --- UTF-8 config (never use Windows IniRead/IniWrite: they corrupt Cyrillic and duplicate sections) ---
    static IniParse(path) {
        root := Map()
        if !FileExist(path)
            return root
        raw := FileRead(path, "UTF-8")
        if SubStr(raw, 1, 1) = Chr(0xFEFF)
            raw := SubStr(raw, 2)
        sec := ""
        for line in StrSplit(raw, "`n", "`r") {
            t := Trim(line)
            if t = "" || SubStr(t, 1, 1) = ";" || SubStr(t, 1, 1) = "#"
                continue
            if SubStr(t, 1, 1) = "[" && InStr(t, "]") {
                sec := SubStr(t, 2, InStr(t, "]") - 2)
                if !root.Has(sec)
                    root[sec] := Map()
                continue
            }
            if sec = ""
                continue
            eq := InStr(t, "=")
            if !eq
                continue
            k := Trim(SubStr(t, 1, eq - 1))
            v := SubStr(t, eq + 1)
            ; first key wins (ignore duplicate trailing sections from old IniWrite bugs)
            if !root[sec].Has(k)
                root[sec][k] := v
        }
        return root
    }

    static IniGet(root, sec, key, def := "") {
        if !root.Has(sec) || !root[sec].Has(key)
            return def
        return root[sec][key]
    }

    static IniPutLine(lines, key, val) {
        lines.Push(key "=" String(val))
    }

    static HealPath(path) {
        path := Trim(path, " `t`r`n`"")
        if path = ""
            return path
        ; FileExist treats "?" as wildcard — never trust paths that already contain "?"
        if !InStr(path, "?") && (FileExist(path) || DirExist(path))
            return path
        SplitPath(path, &name, &dir)
        if dir = "" || !DirExist(dir)
            return path
        exes := []
        loop files dir "\*.exe" {
            n := A_LoopFileName
            if InStr(n, "Uninstall") || InStr(n, "Update") || InStr(n, "updater")
                continue
            exes.Push(A_LoopFileFullPath)
        }
        if exes.Length = 1
            return exes[1]
        if InStr(name, "?") && exes.Length
            return exes[1]
        return path
    }

    static HealCell(c) {
        if c.path = ""
            return
        fixed := App.HealPath(c.path)
        if fixed != c.path {
            c.path := fixed
            if c.label = "" || InStr(c.label, "?")
                c.label := App.Stem(fixed)
        } else if (c.label = "" || InStr(c.label, "?")) && FileExist(c.path) {
            c.label := App.Stem(c.path)
        }
    }

    static Load() {
        ini := App.CfgPath()
        if !FileExist(ini)
            return
        root := App.IniParse(ini)
        App.cfg.holdMs := Integer(App.IniGet(root, "settings", "holdMs", "1000"))
        App.cfg.pauseInGame := App.IniGet(root, "settings", "pauseInGame", "1") = "1"
        App.cfg.manualMute := App.IniGet(root, "settings", "manualMute", "0") = "1"
        App.cfg.autostart := App.IniGet(root, "settings", "autostart", "1") = "1"
        sc := Integer(App.IniGet(root, "settings", "scale", "3"))
        App.cfg.scale := Min(5, Max(1, sc))
        ts := Integer(App.IniGet(root, "settings", "textScale", "3"))
        App.cfg.textScale := Min(5, Max(1, ts))
        cs := Integer(App.IniGet(root, "settings", "cellScale", "3"))
        App.cfg.cellScale := Min(5, Max(1, cs))
        App.cfg.overlay := Min(220, Max(15, Integer(App.IniGet(root, "settings", "overlay", "70"))))
        App.cfg.bright := App.Snap10(Integer(App.IniGet(root, "settings", "bright", "0")))
        App.cfg.contrast := App.Snap10(Integer(App.IniGet(root, "settings", "contrast", "0")))
        App.cfg.clearApps := App.IniGet(root, "settings", "clearApps", "1") = "1"
        App.cfg.clearFolders := App.IniGet(root, "settings", "clearFolders", "1") = "1"
        App.cfg.hints := App.IniGet(root, "settings", "hints", "1") = "1"
        App.cfg.charge := App.IniGet(root, "settings", "charge", "1") = "1"
        ss := App.IniGet(root, "settings", "setScale", "")
        if ss = "" || ss = "ERROR"
            App.cfg.setScale := App.WinScaleIndex()
        else
            App.cfg.setScale := Min(5, Max(1, Integer(ss)))
        App.preset := Min(6, Max(1, Integer(App.IniGet(root, "settings", "preset", "1"))))
        th := App.IniGet(root, "settings", "theme", "default")
        App.cfg.theme := (th = "windows" || th = "custom") ? th : "default"
        App.cfg.pal := {
            bg: App.NormHex(App.IniGet(root, "theme", "bg", "0d0b12")),
            fill: App.NormHex(App.IniGet(root, "theme", "fill", "222034")),
            accent: App.NormHex(App.IniGet(root, "theme", "accent", "99e550")),
            muted: App.NormHex(App.IniGet(root, "theme", "muted", "6a8a4a"))
        }
        for bank in App.BANKS {
            loop App.CELL {
                i := A_Index
                App.layout[bank][i].label := App.IniGet(root, bank, i "_label", "")
                App.layout[bank][i].path := App.IniGet(root, bank, i "_path", "")
                App.layout[bank][i].tint := Integer(App.IniGet(root, bank, i "_tint", "0"))
                App.HealCell(App.layout[bank][i])
            }
        }
        loop App.CELL {
            p := A_Index
            App.presets[p].name := App.IniGet(root, "preset" p, "name", "P" p)
            App.presets[p].saved := App.IniGet(root, "preset" p, "saved", "0") = "1"
            if App.presets[p].saved {
                snap := Map()
                for bank in App.BANKS {
                    row := []
                    loop App.CELL {
                        i := A_Index
                        cell := {
                            label: App.IniGet(root, "preset" p, bank i "_label", ""),
                            path: App.IniGet(root, "preset" p, bank i "_path", ""),
                            tint: Integer(App.IniGet(root, "preset" p, bank i "_tint", "0"))
                        }
                        App.HealCell(cell)
                        row.Push(cell)
                    }
                    snap[bank] := row
                }
                App.presets[p].layout := snap
            }
            pth := App.IniGet(root, "preset" p, "theme", "")
            if pth = "" || pth = "ERROR"
                pth := App.cfg.theme
            App.presets[p].theme := (pth = "windows" || pth = "custom") ? pth : "default"
            App.presets[p].pal := {
                bg: App.NormHex(App.IniGet(root, "preset" p, "bg", App.cfg.pal.bg)),
                fill: App.NormHex(App.IniGet(root, "preset" p, "fill", App.cfg.pal.fill)),
                accent: App.NormHex(App.IniGet(root, "preset" p, "accent", App.cfg.pal.accent)),
                muted: App.NormHex(App.IniGet(root, "preset" p, "muted", App.cfg.pal.muted))
            }
            pb := App.IniGet(root, "preset" p, "bright", "")
            App.presets[p].bright := (pb = "" || pb = "ERROR") ? App.cfg.bright : App.Snap10(Integer(pb))
            pc := App.IniGet(root, "preset" p, "contrast", "")
            App.presets[p].contrast := (pc = "" || pc = "ERROR") ? App.cfg.contrast : App.Snap10(Integer(pc))
            km := Map()
            for bank in App.BANKS {
                def := App.KIND[bank]
                v := StrLower(App.IniGet(root, "preset" p, bank "_kind", def))
                if v != "app" && v != "folder" && v != "links"
                    v := def
                km[bank] := v
            }
            App.presets[p].kinds := km
        }
        if !App.presets[1].saved
            App.StorePreset(1)
        ; Active preset owns working layout via one pipeline (Start draws later)
        App.SetPresetGroupData(App.preset, false, false)
        App.needCfgRewrite := App.CfgNeedsRewrite(root)
    }

    static CfgNeedsRewrite(root) {
        ; Duplicate sections / literal "?" in paths from old ANSI IniWrite
        raw := ""
        try raw := FileRead(App.CfgPath(), "UTF-8")
        if InStr(raw, "?")
            return true
        if (StrSplit(raw, "[settings]").Length - 1) > 1
            return true
        ; detect non-UTF8 rewrite marker: we always want one clean write after migration
        if !InStr(raw, "cfgFmt=utf8")
            return true
        return false
    }

    static Save() {
        App.StorePreset(App.preset)
        ini := App.CfgPath()
        split := StrSplit(ini, "\")
        dir := SubStr(ini, 1, StrLen(ini) - StrLen(split[split.Length]) - 1)
        if !DirExist(dir)
            DirCreate(dir)
        lines := []
        lines.Push("[settings]")
        App.IniPutLine(lines, "holdMs", App.cfg.holdMs)
        App.IniPutLine(lines, "pauseInGame", App.cfg.pauseInGame ? 1 : 0)
        App.IniPutLine(lines, "manualMute", App.cfg.manualMute ? 1 : 0)
        App.IniPutLine(lines, "autostart", App.cfg.autostart ? 1 : 0)
        App.IniPutLine(lines, "scale", App.cfg.scale)
        App.IniPutLine(lines, "textScale", App.cfg.textScale)
        App.IniPutLine(lines, "cellScale", App.cfg.cellScale)
        App.IniPutLine(lines, "overlay", App.cfg.overlay)
        App.IniPutLine(lines, "setScale", App.cfg.setScale)
        App.IniPutLine(lines, "bright", App.cfg.bright)
        App.IniPutLine(lines, "contrast", App.cfg.contrast)
        App.IniPutLine(lines, "clearApps", App.cfg.clearApps ? 1 : 0)
        App.IniPutLine(lines, "clearFolders", App.cfg.clearFolders ? 1 : 0)
        App.IniPutLine(lines, "hints", App.cfg.hints ? 1 : 0)
        App.IniPutLine(lines, "charge", App.cfg.charge ? 1 : 0)
        App.IniPutLine(lines, "preset", App.preset)
        App.IniPutLine(lines, "theme", App.cfg.theme)
        App.IniPutLine(lines, "cfgFmt", "utf8")
        lines.Push("[theme]")
        App.IniPutLine(lines, "bg", App.cfg.pal.bg)
        App.IniPutLine(lines, "fill", App.cfg.pal.fill)
        App.IniPutLine(lines, "accent", App.cfg.pal.accent)
        App.IniPutLine(lines, "muted", App.cfg.pal.muted)
        for bank in App.BANKS {
            lines.Push("[" bank "]")
            loop App.CELL {
                i := A_Index
                c := App.layout[bank][i]
                App.HealCell(c)
                App.IniPutLine(lines, i "_label", c.label)
                App.IniPutLine(lines, i "_path", c.path)
                App.IniPutLine(lines, i "_tint", c.tint)
            }
        }
        loop App.CELL {
            p := A_Index
            pr := App.presets[p]
            lines.Push("[preset" p "]")
            App.IniPutLine(lines, "name", pr.name)
            App.IniPutLine(lines, "saved", pr.saved ? 1 : 0)
            App.IniPutLine(lines, "theme", pr.theme)
            App.IniPutLine(lines, "bg", pr.pal.bg)
            App.IniPutLine(lines, "fill", pr.pal.fill)
            App.IniPutLine(lines, "accent", pr.pal.accent)
            App.IniPutLine(lines, "muted", pr.pal.muted)
            App.IniPutLine(lines, "bright", pr.bright)
            App.IniPutLine(lines, "contrast", pr.contrast)
            for bank in App.BANKS {
                k := (pr.kinds && pr.kinds.Has(bank)) ? pr.kinds[bank] : App.KIND[bank]
                App.IniPutLine(lines, bank "_kind", k)
            }
            if pr.saved && pr.layout {
                for bank in App.BANKS {
                    loop App.CELL {
                        i := A_Index
                        c := pr.layout[bank][i]
                        App.HealCell(c)
                        App.IniPutLine(lines, bank i "_label", c.label)
                        App.IniPutLine(lines, bank i "_path", c.path)
                        App.IniPutLine(lines, bank i "_tint", c.tint)
                    }
                }
            }
        }
        text := ""
        for line in lines
            text .= line "`r`n"
        tmp := ini ".tmp"
        try FileDelete(tmp)
        ; UTF-8 with BOM — Master + AHK FileRead("UTF-8") both OK; never CP ANSI IniWrite
        f := FileOpen(tmp, "w", "UTF-8")
        f.Write(text)
        f.Close()
        try FileMove(tmp, ini, true)
        catch {
            try FileDelete(ini)
            FileMove(tmp, ini)
        }
        App.iniMTime := App.IniStamp()
        App.needCfgRewrite := false
    }

    static SetupTray() {
        ico := A_ScriptDir "\assets\tray.ico"
        if FileExist(ico)
            TraySetIcon(ico)
        A_IconTip := "AW_futaHotKey"
        A_TrayMenu.Delete()
        A_TrayMenu.Add("AW_futaHotKey", (*) => App.OpenSettings())
        A_TrayMenu.Add()
        A_TrayMenu.Add("Settings", (*) => App.OpenSettings())
        A_TrayMenu.Add("Master", (*) => App.OpenMaster())
        App.BuildFToolsMenu()
        A_TrayMenu.Add("fTools", App.fToolsMenu)
        A_TrayMenu.Add("Mute", (*) => App.ToggleMute())
        A_TrayMenu.Add("Pause in game", (*) => App.TogglePause())
        A_TrayMenu.Add("Start with Windows", (*) => App.ToggleAutostart())
        A_TrayMenu.Add()
        A_TrayMenu.Add("Exit", (*) => ExitApp())
        A_TrayMenu.Default := "Settings"
        A_TrayMenu.ClickCount := 1
        App.SyncTrayChecks()
    }

    static FToolsDir() {
        return A_ScriptDir "\_fTools"
    }

    static BuildFToolsMenu() {
        if !App.fToolsMenu
            App.fToolsMenu := Menu()
        try App.fToolsMenu.Delete()
        App.fToolsMenu.Add("Open _fTools folder", (*) => App.OpenFToolsFolder())
        App.fToolsMenu.Add("Rescan", (*) => App.RescanFTools())
        App.fToolsMenu.Add()
        dir := App.FToolsDir()
        if !DirExist(dir) {
            App.fToolsMenu.Add("(no _fTools folder)", (*) => 0)
            try App.fToolsMenu.Disable("(no _fTools folder)")
            return
        }
        n := 0
        loop files dir "\*.bat" {
            n += 1
            name := A_LoopFileName
            path := A_LoopFileFullPath
            App.fToolsMenu.Add(name, ObjBindMethod(App, "RunFTool", path))
        }
        if n = 0 {
            App.fToolsMenu.Add("(no .bat files)", (*) => 0)
            try App.fToolsMenu.Disable("(no .bat files)")
        }
    }

    static RescanFTools(*) {
        App.BuildFToolsMenu()
        App.Log("fTools  rescanned")
    }

    static OpenFToolsFolder(*) {
        dir := App.FToolsDir()
        if !DirExist(dir)
            DirCreate(dir)
        try Run('explorer.exe "' dir '"')
        App.Log("fTools  open folder")
    }

    static RunFTool(path, *) {
        if !path || !FileExist(path) {
            App.Log("fTools  missing  " path)
            return
        }
        try {
            Run('"' path '"', App.FToolsDir())
            App.Log("fTools  run  " path)
        } catch as e {
            App.Log("fTools  ERR  " e.Message)
            MsgBox "Could not start:`n" path "`n`n" e.Message, "AW_futaHotKey fTools", "Icon!"
        }
    }

    static SyncTrayChecks() {
        A_TrayMenu.Uncheck("Mute")
        A_TrayMenu.Uncheck("Pause in game")
        A_TrayMenu.Uncheck("Start with Windows")
        if App.cfg.manualMute
            A_TrayMenu.Check("Mute")
        if App.cfg.pauseInGame
            A_TrayMenu.Check("Pause in game")
        if App.cfg.autostart
            A_TrayMenu.Check("Start with Windows")
    }

    static ToggleMute() {
        App.cfg.manualMute := !App.cfg.manualMute
        App.Save()
        App.SyncTrayChecks()
        App.Log("MUTE  " (App.cfg.manualMute ? "ON" : "OFF"))
        if App.Muted() {
            App.CloseHud()
            App.CancelRec()
        }
        App.RefreshSettings()
    }

    static TogglePause() {
        App.cfg.pauseInGame := !App.cfg.pauseInGame
        App.Save()
        App.SyncTrayChecks()
        App.Log("PAUSE IN GAME  " (App.cfg.pauseInGame ? "ON" : "OFF"))
        App.RefreshSettings()
    }

    static ChromePath() {
        for p in [
            EnvGet("LocalAppData") "\Google\Chrome\Application\chrome.exe",
            A_ProgramFiles "\Google\Chrome\Application\chrome.exe",
            EnvGet("ProgramFiles(x86)") "\Google\Chrome\Application\chrome.exe"
        ] {
            if p != "" && FileExist(p)
                return p
        }
        return ""
    }

    static MasterPort := 19747

    static MasterHostUp() {
        try {
            whr := ComObject("WinHttp.WinHttpRequest.5.1")
            whr.Open("HEAD", "http://127.0.0.1:" App.MasterPort "/AW_futaHotKey-Master.html", false)
            whr.SetTimeouts(200, 200, 500, 500)
            whr.Send()
            return Integer(whr.Status) < 500
        } catch {
            return false
        }
    }

    static EnsureMasterHost() {
        host := A_ScriptDir "\Master-Host.ps1"
        if !FileExist(host)
            return false
        if App.MasterHostUp()
            return true
        cfg := App.CfgPath()
        try Run 'powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' host '" -Root "' A_ScriptDir '" -Port ' App.MasterPort ' -ConfigPath "' cfg '"', A_ScriptDir, "Hide"
        loop 25 {
            Sleep 120
            if App.MasterHostUp()
                return true
        }
        return false
    }

    static OpenMaster(*) {
        html := A_ScriptDir "\AW_futaHotKey-Master.html"
        if !FileExist(html) {
            App.Log("MASTER  missing html")
            return
        }
        url := ""
        if App.EnsureMasterHost()
            url := "http://127.0.0.1:" App.MasterPort "/AW_futaHotKey-Master.html"
        ch := App.ChromePath()
        if ch != "" {
            if url != "" {
                Run '"' ch '" --new-window "' url '"'
                App.Log("MASTER  chrome http")
            } else {
                Run '"' ch '" --new-window "' html '"'
                App.Log("MASTER  chrome file (host failed)")
            }
            return
        }
        if url != "" {
            Run url
            return
        }
        MsgBox "Google Chrome was not found.`nInstall Chrome. Or run _fTools\\Open-Master.bat.", "AW_futaHotKey Master", "Icon!"
    }

    static StartupLnk() => A_Startup "\AW_futaHotKey.lnk"

    static LaunchTarget(&target, &args, &icon) {
        ; Launcher exe starts host+ahk. Autostart may call host directly with script arg.
        launcher := A_ScriptDir "\AW_futaHotKey.exe"
        host := A_ScriptDir "\AW_futaHotKey-host.exe"
        script := A_ScriptDir "\AW_futaHotKey.ahk"
        ico := A_ScriptDir "\assets\tray.ico"
        icon := FileExist(ico) ? ico : launcher
        if FileExist(launcher) {
            target := launcher
            args := ""
            return
        }
        if FileExist(host) && FileExist(script) {
            target := host
            args := '"' script '"'
            return
        }
        if FileExist(script) {
            target := A_AhkPath
            args := '"' script '"'
            icon := FileExist(ico) ? ico : A_AhkPath
            return
        }
        target := A_AhkPath
        args := ""
    }

    static ApplyAutostart() {
        lnk := App.StartupLnk()
        if App.cfg.autostart {
            App.LaunchTarget(&target, &args, &icon)
            FileCreateShortcut(target, lnk, A_ScriptDir, args, "AW_futaHotKey", icon)
        } else if FileExist(lnk) {
            FileDelete(lnk)
        }
    }

    static ToggleAutostart() {
        App.cfg.autostart := !App.cfg.autostart
        App.ApplyAutostart()
        App.Save()
        App.SyncTrayChecks()
        App.Log("START WITH WINDOWS  " (App.cfg.autostart ? "ON" : "OFF"))
        App.RefreshSettings()
    }

    static SetHold(ms) {
        ms := Max(300, Min(3000, Integer(Round(Integer(ms) / 100) * 100)))
        App.cfg.holdMs := ms
        App.Save()
        App.Log("HOLD  " App.cfg.holdMs "ms")
        App.RefreshSettings()
    }

    static Muted() {
        if App.cfg.manualMute
            return true
        if App.cfg.pauseInGame && App.IsFullscreen()
            return true
        return false
    }

    static IsFullscreen() {
        hwnd := WinExist("A")
        if !hwnd
            return false
        cls := WinGetClass(hwnd)
        if cls ~= "i)^(Progman|WorkerW|Shell_TrayWnd|NotifyIconOverflowWindow|Windows.UI.Core.CoreWindow)$"
            return false
        try exe := WinGetProcessName(hwnd)
        catch
            exe := ""
        if exe = "AW_futaHotKey.exe" || exe = "AW_futaHotKey-host.exe" || InStr(exe, "AutoHotkey")
            return false
        WinGetPos(&x, &y, &w, &h, hwnd)
        mon := MonitorGetPrimary()
        MonitorGet(mon, &ml, &mt, &mr, &mb)
        mw := mr - ml
        mh := mb - mt
        style := WinGetStyle(hwnd)
        covers := (w >= mw - 8 && h >= mh - 8 && x <= ml + 8 && y <= mt + 8)
        noCaption := !(style & 0x00C00000)
        return covers && noCaption
    }

    static WatchMute(*) {
        if App.Muted() {
            if App.hudGui
                App.CloseHud()
            if App.rec
                App.CancelRec()
        }
    }

    static PruneHudHwnds() {
        keep := []
        for hwnd in App.hudHwnds {
            try {
                if WinExist("ahk_id " hwnd)
                    keep.Push(Integer(hwnd))
            }
        }
        App.hudHwnds := keep
        if App.hudGui {
            try {
                if !WinExist("ahk_id " App.hudGui.Hwnd)
                    App.hudGui := 0
            } catch
                App.hudGui := 0
        }
        if App.overlayGui {
            try {
                if !WinExist("ahk_id " App.overlayGui.Hwnd)
                    App.overlayGui := 0
            } catch
                App.overlayGui := 0
        }
        if App.hintGui {
            try {
                if !WinExist("ahk_id " App.hintGui.Hwnd)
                    App.hintGui := 0
            } catch
                App.hintGui := 0
        }
        if !App.hudGui && !App.overlayGui && !App.hudHwnds.Length
            App.hudOpen := false
    }

    static ForceHudHotkey(*) {
        try FileAppend("HOTKEY force `n", App.CfgDir() "\debug.log")
        App.CloseHud()
        MouseGetPos(&mx, &my)
        App.OpenHud(mx, my)
    }

    static OnHold(*) {
        if App.Muted() || App.rec
            return
        App.PruneHudHwnds()
        if App.hudOpen || App.hudGui || App.overlayGui || App.hudHwnds.Length {
            App.HideCharge()
            App.CloseHud()
            App.PruneHudHwnds()
        }
        MouseGetPos(&mx, &my)
        start := A_TickCount
        App.ShowCharge(mx, my, 0)
        ; KeyWait-based hold: some setups don't keep GetKeyState("RButton","P") true in a spin-loop.
        loop {
            if App.Muted() {
                App.HideCharge()
                return
            }
            left := App.cfg.holdMs - (A_TickCount - start)
            if left <= 0
                break
            slice := Min(40, left)
            ; AHK v2: KeyWait returns 1 if released, 0 if timeout (still held). No ErrorLevel.
            released := KeyWait("RButton", "T" (slice / 1000))
            if released {
                App.HideCharge()
                ; Replay after this hotkey returns. Click() here is eaten by the hook.
                SetTimer(FhkRmbPass, -1)
                return
            }
            t := A_TickCount - start
            App.ShowCharge(mx, my, Min(1, t / App.cfg.holdMs))
        }
        App.HideCharge()
        App.OpenHud(mx, my)
        try FileAppend("OPENHUD " A_Now "`n", App.CfgDir() "\debug.log")
        KeyWait("RButton")
    }

    static ShowCharge(x, y, p) {
        if !App.cfg.charge
            return
        if !App.chargeGui {
            g := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 -DPIScale")
            g.BackColor := App.COL_BG
            g.Add("Text", "vFill x1 y1 w4 h26 Background" App.COL_LIME)
            g.Show("x" x - 14 " y" y - 14 " w28 h28 NoActivate")
            WinSetTransparent(220, g.Hwnd)
            App.chargeGui := g
        }
        w := Max(2, Round(26 * p))
        try App.chargeGui["Fill"].Move(1, 1, w, 26)
    }

    static HideCharge() {
        if App.chargeGui {
            try App.chargeGui.Destroy()
            App.chargeGui := 0
        }
    }

    static Px(n) => Max(1, Round(n * App.SCALE[App.cfg.scale]))
    static PxT(n) => Max(1, Round(n * App.SCALE[App.cfg.textScale]))
    static PxC(n) => Max(1, Round(n * App.SCALE[App.cfg.cellScale]))
    static PxS(n) => Max(1, Round(n * App.SCALE[App.cfg.setScale]))
    static Snap10(n) => Max(-50, Min(50, Integer(Round(Integer(n) / 10) * 10)))
    static PresetTag(n) {
        ; Boundary markers: .1 …… 6.
        n := Integer(n)
        if n = 1
            return ".1"
        if n = 6
            return "6."
        return String(n)
    }
    static HudScaleIndex() {
        ; Ultrawide / large desktop: bump default HUD so WASD stays readable.
        w := A_ScreenWidth
        if w >= 3800
            return 5
        if w >= 3000
            return 4
        return 3
    }

    static WinScaleIndex() {
        dpi := 96
        try dpi := DllCall("user32\GetDpiForSystem", "uint")
        if !dpi
            dpi := 96
        pct := Integer(Round(dpi / 96 * 100))
        best := 3, dist := 999
        loop 5 {
            d := Abs(Integer(App.SCALE_LBL[A_Index]) - pct)
            if d < dist {
                dist := d
                best := A_Index
            }
        }
        return best
    }

    static BGR(hex) {
        r := Integer("0x" SubStr(hex, 1, 2))
        g := Integer("0x" SubStr(hex, 3, 2))
        b := Integer("0x" SubStr(hex, 5, 2))
        return r | (g << 8) | (b << 16)
    }

    static RECT(x, y, w, h) {
        r := Buffer(16)
        NumPut("int", x, "int", y, "int", x + w, "int", y + h, r)
        return r
    }

    static Fill(hdc, x, y, w, h, hex) {
        br := DllCall("CreateSolidBrush", "uint", App.BGR(hex), "ptr")
        DllCall("FillRect", "ptr", hdc, "ptr", App.RECT(x, y, w, h), "ptr", br)
        DllCall("DeleteObject", "ptr", br)
    }

    static Frame(hdc, x, y, w, h, hex) {
        App.Fill(hdc, x, y, w, 1, hex)
        App.Fill(hdc, x, y + h - 1, w, 1, hex)
        App.Fill(hdc, x, y, 1, h, hex)
        App.Fill(hdc, x + w - 1, y, 1, h, hex)
    }

    static Txt(hdc, x, y, w, h, text, hex, sz, mode := "c") {
        sz := Max(10, Integer(sz))
        if mode = "fill" {
            pad := 1
            mode := "cv"
        } else if mode = "lv"
            pad := Max(6, sz // 2)
        else
            pad := Max(3, sz // 4)
        y := y - pad
        h := h + pad * 2
        use := InStr(String(text), "~") ? "Consolas" : App.fontName
        fn := DllCall("CreateFont"
            , "int", -sz, "int", 0, "int", 0, "int", 0, "int", 400
            , "uint", 0, "uint", 0, "uint", 0, "uint", 0
            , "uint", 0, "uint", 0, "uint", 3, "uint", 0
            , "str", use, "ptr")
        if !fn
            fn := DllCall("CreateFont"
                , "int", -sz, "int", 0, "int", 0, "int", 0, "int", 400
                , "uint", 0, "uint", 0, "uint", 0, "uint", 0
                , "uint", 0, "uint", 0, "uint", 0, "uint", 0
                , "str", "Consolas", "ptr")
        old := DllCall("SelectObject", "ptr", hdc, "ptr", fn, "ptr")
        DllCall("SetBkMode", "ptr", hdc, "int", 1)
        DllCall("SetTextColor", "ptr", hdc, "uint", App.BGR(hex))
        rc := App.RECT(x, y, w, h)
        dt := 0x800
        if mode = "c"
            dt |= 1 | 16
        else if mode = "cv"
            dt |= 1 | 4 | 32
        else if mode = "lv"
            dt |= 4 | 32
        else if mode = "lt"
            dt |= 0
        else if mode = "wrap"
            dt |= 1 | 16
        DllCall("DrawTextW", "ptr", hdc, "str", String(text), "int", -1, "ptr", rc, "uint", dt)
        DllCall("SelectObject", "ptr", hdc, "ptr", old, "ptr")
        DllCall("DeleteObject", "ptr", fn)
    }

    static WriteBmp24(path, hdc, hbm, w, h) {
        stride := (w * 3 + 3) & ~3
        img := stride * h
        pixels := Buffer(img, 0)
        bi := Buffer(40, 0)
        NumPut("uint", 40, bi, 0)
        NumPut("int", w, bi, 4)
        NumPut("int", h, bi, 8)
        NumPut("ushort", 1, bi, 12)
        NumPut("ushort", 24, bi, 14)
        DllCall("GetDIBits", "ptr", hdc, "ptr", hbm, "uint", 0, "uint", h, "ptr", pixels, "ptr", bi, "uint", 0)
        hdr := Buffer(54, 0)
        NumPut("ushort", 0x4D42, hdr, 0)
        NumPut("uint", 54 + img, hdr, 2)
        NumPut("uint", 54, hdr, 10)
        NumPut("uint", 40, hdr, 14)
        NumPut("int", w, hdr, 18)
        NumPut("int", h, hdr, 22)
        NumPut("ushort", 1, hdr, 26)
        NumPut("ushort", 24, hdr, 28)
        NumPut("uint", img, hdr, 34)
        try FileDelete(path)
        ; CP0: binary write without UTF-8 BOM (BOM broke Picture → "Can't create control")
        f := FileOpen(path, "w", "CP0")
        f.RawWrite(hdr)
        f.RawWrite(pixels)
        f.Close()
    }

    static MakeDib(w, h, &hdc, &hbm, &old, &bits) {
        hdc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
        bi := Buffer(40, 0)
        NumPut("uint", 40, bi, 0)
        NumPut("int", w, bi, 4)
        NumPut("int", -h, bi, 8)
        NumPut("ushort", 1, bi, 12)
        NumPut("ushort", 32, bi, 14)
        hbm := DllCall("CreateDIBSection", "ptr", 0, "ptr", bi, "uint", 0, "ptr*", &bits, "ptr", 0, "uint", 0, "ptr")
        old := DllCall("SelectObject", "ptr", hdc, "ptr", hbm, "ptr")
    }

    static DrawIconPath(hdc, x, y, size, path) {
        if path = "" || !FileExist(path)
            return false
        sfi := Buffer(A_PtrSize = 8 ? 696 : 352, 0)
        if !DllCall("shell32\SHGetFileInfoW", "str", path, "uint", 0, "ptr", sfi, "uint", sfi.Size, "uint", 0x100)
            return false
        hIcon := NumGet(sfi, 0, "ptr")
        if !hIcon
            return false
        DllCall("DrawIconEx", "ptr", hdc, "int", x, "int", y, "ptr", hIcon, "int", size, "int", size, "uint", 0, "ptr", 0, "uint", 3)
        DllCall("DestroyIcon", "ptr", hIcon)
        return true
    }

    static FreeBmp() {
        if App.hudDc && App.hudOld
            DllCall("SelectObject", "ptr", App.hudDc, "ptr", App.hudOld, "ptr")
        if App.hudBmp
            DllCall("DeleteObject", "ptr", App.hudBmp)
        if App.hudDc
            DllCall("DeleteDC", "ptr", App.hudDc)
        App.hudBmp := 0
        App.hudDc := 0
        App.hudOld := 0
    }

    static OpenHud(x, y) {
        App.CloseHud()
        App.slot := ""
        App.tilde := false
        App.hudOpen := true
        ov := App.MkGui()
        ov.BackColor := "000000"
        ov.OnEvent("Escape", ObjBindMethod(App, "CloseHud"))
        hit := App.AddT(ov, "x0 y0 w" A_ScreenWidth " h" A_ScreenHeight)
        hit.OnEvent("Click", ObjBindMethod(App, "CloseHud"))
        ov.Show("x0 y0 w" A_ScreenWidth " h" A_ScreenHeight " NoActivate")
        WinSetTransparent(App.cfg.overlay, ov.Hwnd)
        App.overlayGui := ov
        App.TrackHud(ov.Hwnd)
        kw := App.Px(84)
        App.hudX := Min(Max(8, x - kw), A_ScreenWidth - App.Px(700))
        App.hudY := Min(Max(8, y - App.Px(72)), A_ScreenHeight - App.Px(340))
        try App.ShowHudAt(App.hudX, App.hudY)
        catch as e {
            try FileAppend("HUD ERR " e.Message "`n", App.CfgDir() "\debug.log")
            App.Log("HUD  " e.Message)
            App.CloseHud()
        }
        if !App.hudGui {
            try FileAppend("HUD fail`n", App.CfgDir() "\debug.log")
            App.CloseHud()
            App.Log("HUD  fail")
        } else {
            try FileAppend("HUD ok`n", App.CfgDir() "\debug.log")
            App.ShowHints()
        }
    }

    static ShowHudAt(x, y) {
        App.KillGui("hudGui")
        App.FreeBmp()
        App.hits := []
        kw := App.Px(84), kh := App.Px(72), kg := App.Px(6)
        cw := App.PxC(132), ch := App.PxC(148), cg := App.PxC(8)
        pad := App.PxC(10)
        clw := kw * 3 + kg * 2
        clh := kh * 3 + kg * 2
        panW := 0, panH := 0
        if App.slot != "" {
            if App.BankKind(App.slot) = "links" {
                rowH := App.PxC(36)
                rowG := App.PxC(4)
                listW := App.PxC(360)
                panW := pad * 2 + listW
                panH := pad + App.PxT(22) + App.CELL * (rowH + rowG) - rowG + pad
            } else {
                panW := pad * 2 + cw * 3 + cg * 2
                panH := pad + App.PxT(22) + ch * 2 + cg + pad
            }
        }
        gap := App.Px(14)
        W := clw + (panW ? gap + panW : 0)
        H := Max(clh, panH)
        hdc := 0, hbm := 0, old := 0, bits := 0
        App.MakeDib(W, H, &hdc, &hbm, &old, &bits)
        App.hudDc := hdc
        App.hudBmp := hbm
        App.hudOld := old
        App.Fill(hdc, 0, 0, W, H, App.COL_KEY)
        qw := Max(1, kw // 2)
        qh := Max(1, kh // 2)
        qx := kw - qw
        qy := kh - qh
        qon := App.qmode
        App.Fill(hdc, qx, qy, qw, qh, qon ? App.COL_LIME : App.COL_FILL)
        App.Frame(hdc, qx, qy, qw, qh, App.COL_LIME)
        App.Txt(hdc, qx, qy, qw, qh, "Q", qon ? App.COL_BG : App.COL_LIME, Max(14, Min(qw, qh) * 11 // 20), "cv")
        App.hits.Push({t: "k", id: "q", x: qx, y: qy, w: qw, h: qh})
        keys := [
            {id: "w", x: kw + kg, y: 0},
            {id: "a", x: 0, y: kh + kg},
            {id: "~", x: kw + kg, y: kh + kg},
            {id: "d", x: (kw + kg) * 2, y: kh + kg},
            {id: "s", x: kw + kg, y: (kh + kg) * 2}
        ]
        for k in keys {
            rec := (k.id = "~" && App.tilde)
            on := (k.id = App.slot)
            fill := rec ? App.COL_LIME : (on ? App.COL_PANEL : App.COL_FILL)
            tc := rec ? App.COL_BG : App.COL_LIME
            App.Fill(hdc, k.x, k.y, kw, kh, fill)
            App.Frame(hdc, k.x, k.y, kw, kh, App.COL_LIME)
            if k.id = "~" {
                if App.flashN
                    cap := "~`n" App.PresetTag(App.flashN)
                else
                    cap := rec ? "~`nREC" : "~`nOFF"
                App.Txt(hdc, k.x + 2, k.y + 4, kw - 4, kh - 8, cap, tc, App.PxT(18), "c")
            } else {
                cap := StrUpper(k.id) "`n" StrUpper(App.BankKind(k.id))
                App.Txt(hdc, k.x + 2, k.y + 4, kw - 4, kh - 8, cap, tc, App.PxT(18), "c")
            }
            App.hits.Push({t: "k", id: k.id, x: k.x, y: k.y, w: kw, h: kh})
        }
        if App.slot != "" {
            px := clw + gap
            App.Fill(hdc, px, 0, panW, panH, App.COL_FILL)
            App.Frame(hdc, px, 0, panW, panH, App.COL_LIME)
            kind := App.BankKind(App.slot)
            head := StrUpper(App.slot) "  " StrUpper(kind) (App.tilde ? "  REC" : "")
            App.Txt(hdc, px + pad, App.PxT(4), panW - pad * 2, App.PxT(22), head, App.COL_MUTED, App.PxT(14), "lt")
            if kind = "links" {
                App.DrawLinkList(hdc, App.slot, px, pad, panW, panH)
            } else {
                loop App.CELL {
                    i := A_Index
                    col := Mod(i - 1, 3)
                    row := (i - 1) // 3
                    cx := px + pad + col * (cw + cg)
                    cy := App.PxT(26) + row * (ch + cg)
                    App.DrawSkill(hdc, App.slot, i, cx, cy, cw, ch)
                    App.hits.Push({t: "c", bank: App.slot, i: i, x: cx, y: cy, w: cw, h: ch})
                }
            }
        }
        path := A_Temp "\aw_futa_hud.bmp"
        App.WriteBmp24(path, hdc, hbm, W, H)
        g := App.MkGui()
        g.BackColor := App.COL_KEY
        g.OnEvent("Escape", ObjBindMethod(App, "CloseHud"))
        pic := g.Add("Picture", "x0 y0 w" W " h" H, path)
        pic.OnEvent("Click", ObjBindMethod(App, "HudClick"))
        g.Show("x" x " y" y " w" W " h" H " NoActivate")
        WinSetTransColor(App.COL_KEY, g.Hwnd)
        WinSetAlwaysOnTop(true, g.Hwnd)
        App.hudGui := g
        App.TrackHud(g.Hwnd)
        App.hudX := x
        App.hudY := y
        App.ShowHints()
    }

    static DrawSkill(hdc, bank, i, x, y, w, h) {
        c := App.layout[bank][i]
        empty := (c.path = "")
        tintI := Mod(Max(c.tint, 0), 6) + 1
        App.Fill(hdc, x, y, w, h, App.COL_CELL)
        App.Frame(hdc, x, y, w, h, App.COL_LIME)
        App.Txt(hdc, x + App.PxT(6), y + App.PxT(4), App.PxT(28), App.PxT(22), i, App.COL_MUTED, App.PxT(16), "lt")
        ico := App.PxC(56)
        ix := x + (w - ico) // 2
        iy := y + App.PxT(26)
        kind := App.BankKind(bank)  ; module: folder | app
        if kind = "folder" {
            body := empty ? "2e2c42" : App.FOLDER_BODY[tintI]
            tab := empty ? "3a3848" : App.FOLDER_TAB[tintI]
            tw := App.PxC(22)
            th := App.PxC(10)
            App.Fill(hdc, ix, iy, tw, th, tab)
            App.Fill(hdc, ix, iy + App.PxC(8), ico, App.PxC(34), body)
        } else if !empty {
            src := FileExist(c.path) ? c.path : App.Resolve(c.path)
            if !App.DrawIconPath(hdc, ix, iy, ico, src) {
                App.Fill(hdc, ix, iy, ico, ico, App.COL_PANEL)
                App.Frame(hdc, ix, iy, ico, ico, App.COL_LIME)
                App.Txt(hdc, ix, iy, ico, ico, App.Letters(c.label != "" ? c.label : App.Stem(c.path)), App.COL_LIME, App.PxT(20), "cv")
            }
        } else {
            App.Fill(hdc, ix, iy, ico, ico, App.COL_PANEL)
            App.Frame(hdc, ix, iy, ico, ico, App.COL_LIME)
            App.Txt(hdc, ix, iy, ico, ico, "?", App.COL_MUTED, App.PxT(22), "cv")
        }
        name := empty ? "empty" : (c.label != "" ? c.label : App.Stem(c.path))
        App.Txt(hdc, x + App.PxT(4), y + h - App.PxT(42), w - App.PxT(8), App.PxT(38), name, empty ? App.COL_MUTED : App.COL_LIME, App.PxT(14), "wrap")
        App.Frame(hdc, x, y, w, h, App.COL_LIME)
    }

    ; --- Links bank: vertical framed list (path=URL, label=title) ---
    static IsUrl(path) {
        p := Trim(path . "")
        return !!RegExMatch(p, "i)^(https?|file)://")
    }

    static NormUrl(url) {
        url := Trim(url, " `t`r`n`"")
        if url = ""
            return ""
        if App.IsUrl(url)
            return url
        ; bare domain / path → https
        if RegExMatch(url, "i)^[a-z0-9][a-z0-9.-]*\.[a-z]{2,}(/|$)")
            return "https://" url
        if !InStr(url, "://") && !InStr(url, ":\") && SubStr(url, 1, 2) != "\\"
            return "https://" url
        return url
    }

    static EllipText(text, maxChars) {
        t := String(text)
        maxChars := Integer(maxChars)
        if maxChars < 1
            return ""
        if StrLen(t) <= maxChars
            return t
        if maxChars <= 3
            return SubStr("...", 1, maxChars)
        return SubStr(t, 1, maxChars - 3) "..."
    }

    static LinkDisplay(c) {
        if c.label != ""
            return c.label
        if c.path != ""
            return c.path
        return "empty"
    }

    static DrawLinkList(hdc, bank, px, pad, panW, panH) {
        rowH := App.PxC(36)
        rowG := App.PxC(4)
        listW := panW - pad * 2
        y0 := App.PxT(26)
        loop App.CELL {
            i := A_Index
            c := App.layout[bank][i]
            empty := (c.path = "")
            rx := px + pad
            ry := y0 + (i - 1) * (rowH + rowG)
            App.Fill(hdc, rx, ry, listW, rowH, App.COL_CELL)
            App.Frame(hdc, rx, ry, listW, rowH, App.COL_LIME)
            disp := App.LinkDisplay(c)
            ; rough char budget from row width / glyph ~0.55*font
            maxDisp := Max(6, (listW - App.PxT(48)) // Max(6, App.PxT(8)))
            disp := App.EllipText(disp, maxDisp)
            line := i "   `"" disp "`""
            col := empty ? App.COL_MUTED : App.COL_LIME
            App.Txt(hdc, rx + App.PxT(8), ry, listW - App.PxT(16), rowH, line, col, App.PxT(14), "lv")
            App.hits.Push({t: "c", bank: bank, i: i, x: rx, y: ry, w: listW, h: rowH})
        }
    }

    static EditLinkTitle(bank, i) {
        c := App.layout[bank][i]
        def := c.label
        result := InputBox("Link title  ·  Enter save  ·  Esc cancel", StrUpper(bank) i "  TITLE", "w420 h130", def)
        if result.Result = "Cancel"
            return
        c.label := Trim(result.Value)
        App.Save()
        App.Log("TITLE  " StrUpper(bank) i "  " (c.label != "" ? c.label : "(path)"))
        App.RebuildHud()
    }

        ; ~ + click links row: bind URL from PC clipboard (no InputBox)
    static BindLinkFromClipboard(bank, i) {
        c := App.layout[bank][i]
        clip := Trim(A_Clipboard, " `t`r`n`"")
        url := ""
        if clip != "" {
            cand := App.NormUrl(clip)
            if App.IsUrl(cand)
                url := cand
            else if RegExMatch(clip, "i)((?:https?|file)://\S+)", &m) {
                raw := RTrim(m[1], '.,);]!?>"')
                url := App.NormUrl(raw)
                if !App.IsUrl(url)
                    url := ""
            }
        }
        if url = "" || !App.IsUrl(url) {
            App.Log("CANCEL  " StrUpper(bank) i "  LINK")
            return
        }
        c.path := url
        App.Save()
        App.Log("BIND/LINK  " StrUpper(bank) i "  " url)
        App.RebuildHud()
    }

static LaunchLink(bank, i) {
        c := App.layout[bank][i]
        if c.path = "" {
            App.Log("EMPTY  " StrUpper(bank) i)
            return
        }
        url := App.NormUrl(c.path)
        App.CloseHud()
        try Run(url)
        App.Log("OPEN/LINK  " (c.label != "" ? c.label : url))
    }

    static RebuildHud() {
        if !App.hudOpen
            return
        x := App.hudX, y := App.hudY
        if App.hudGui {
            try App.hudGui.GetPos(&x, &y)
        }
        App.ShowHudAt(x, y)
    }

    static HudClick(*) {
        if !App.hudGui
            return
        MouseGetPos(&mx, &my)
        pt := Buffer(8)
        NumPut("int", mx, "int", my, pt)
        DllCall("user32\ScreenToClient", "ptr", App.hudGui.Hwnd, "ptr", pt)
        lx := NumGet(pt, 0, "int")
        ly := NumGet(pt, 4, "int")
        for h in App.hits {
            if lx < h.x || ly < h.y || lx >= h.x + h.w || ly >= h.y + h.h
                continue
            if h.t = "k" {
                if h.id = "~"
                    App.TildeToggle()
                else if h.id = "q"
                    App.QToggle()
                else
                    App.PickSlot(h.id)
                return
            }
            App.CellClick(h.bank, h.i)
            return
        }
    }

    static PickSlot(id, *) {
        if !App.hudOpen
            return
        if id = App.slot
            return
        App.slot := id
        App.RebuildHud()
    }

    static TildeToggle(*) {
        if A_TickCount - App.lastTilde < 220
            return
        App.lastTilde := A_TickCount
        if App.rec {
            App.CancelRec()
            return
        }
        if !App.hudOpen
            return
        App.qmode := false
        App.tilde := !App.tilde
        App.RebuildHud()
    }

    static QToggle(*) {
        if A_TickCount - App.lastQ < 220
            return
        App.lastQ := A_TickCount
        if !App.hudOpen
            return
        App.tilde := false
        App.qmode := !App.qmode
        App.RebuildHud()
    }

    static CloneLayout() {
        m := Map()
        for bank in App.BANKS {
            row := []
            loop App.CELL {
                c := App.layout[bank][A_Index]
                row.Push({label: c.label, path: c.path, tint: c.tint})
            }
            m[bank] := row
        }
        return m
    }

    static CloneKinds(src := 0) {
        m := Map()
        for bank in App.BANKS {
            if src && src.Has(bank)
                m[bank] := src[bank]
            else
                m[bank] := App.KIND[bank]
        }
        return m
    }

    ; --- Bank type dispatch (folder | app | links modules) ---
    static NormKind(k) {
        k := StrLower(Trim(k . ""))
        if k = "folder"
            return "folder"
        if k = "links" || k = "link"
            return "links"
        return "app"
    }

    static BankKind(bank) {
        if App.kinds && App.kinds.Has(bank)
            return App.NormKind(App.kinds[bank])
        return App.KIND.Has(bank) ? App.KIND[bank] : "app"
    }

    static ApplyKinds(src := 0) {
        App.kinds := App.CloneKinds(src)
        for bank in App.BANKS
            App.kinds[bank] := App.NormKind(App.kinds[bank])
    }

    static ClonePal(p) {
        if !p
            p := App.PAL_DEF
        return {bg: p.bg, fill: p.fill, accent: p.accent, muted: p.muted}
    }

    static StorePreset(n) {
        n := Min(6, Max(1, Integer(n)))
        App.presets[n].layout := App.CloneLayout()
        App.presets[n].theme := App.cfg.theme
        App.presets[n].pal := App.ClonePal(App.cfg.pal)
        App.presets[n].bright := App.cfg.bright
        App.presets[n].contrast := App.cfg.contrast
        App.presets[n].kinds := App.CloneKinds(App.kinds)
        App.presets[n].saved := true
    }

    static ApplyPresetSkin(n) {
        ; Theme/pal/bright/contrast + kinds + ApplyTheme (pipeline prefers SetPresetGroupData)
        n := Min(6, Max(1, Integer(n)))
        pr := App.presets[n]
        if pr.theme
            App.cfg.theme := pr.theme
        if pr.pal
            App.cfg.pal := App.ClonePal(pr.pal)
        App.cfg.bright := Integer(pr.bright)
        App.cfg.contrast := Integer(pr.contrast)
        if pr.HasOwnProp("kinds") && pr.kinds
            App.ApplyKinds(pr.kinds)
        else
            App.ApplyKinds(0)
        App.ApplyTheme()
    }

    static ApplyLayout(snap) {
        App.InitLinkPaths(snap)
    }

    ; --- Preset pipeline: kinds → paths → validate → draw → refresh if changed ---
    static InitLinkPaths(snap) {
        for bank in App.BANKS {
            loop App.CELL {
                if snap && snap.Has(bank)
                    c := snap[bank][A_Index]
                else
                    c := {label: "", path: "", tint: 0}
                App.layout[bank][A_Index].label := c.label
                App.layout[bank][A_Index].path := c.path
                App.layout[bank][A_Index].tint := c.tint
            }
        }
    }

    static PathValidForKind(path, kind) {
        path := Trim(path . "")
        if path = ""
            return false
        kind := App.NormKind(kind)
        if kind = "links"
            return App.IsUrl(path) || App.IsUrl(App.NormUrl(path))
        if kind = "folder"
            return !!DirExist(path)
        ; app: must be a file / .lnk / .url — bare directory is invalid
        target := path
        if !FileExist(target)
            target := App.Resolve(path)
        if !FileExist(target)
            return false
        if DirExist(target)
            return false
        return true
    }

    static CheckLostPaths() {
        changed := false
        for bank in App.BANKS {
            kind := App.BankKind(bank)
            loop App.CELL {
                c := App.layout[bank][A_Index]
                if c.path = ""
                    continue
                before := c.path
                beforeLbl := c.label
                if kind != "links" {
                    App.HealCell(c)
                    if c.path != before || c.label != beforeLbl
                        changed := true
                }
                if !App.PathValidForKind(c.path, kind) {
                    c.path := ""
                    c.label := ""
                    c.tint := 0
                    changed := true
                }
            }
        }
        return changed
    }

    static DrawBanksUi() {
        if App.hudOpen
            App.RebuildHud()
        App.RefreshSettings()
    }

    static RefreshIfChanged(changed) {
        if !changed
            return
        App.StorePreset(App.preset)
        App.Save()
        App.Log("HEAL/LOST paths fixed")
        App.DrawBanksUi()
    }

    static SetPresetGroupData(n, redraw := true, persist := false) {
        n := Min(6, Max(1, Integer(n)))
        App.preset := n
        pr := App.presets[n]
        ; kinds (folder|app) then layout paths
        if pr.HasOwnProp("kinds") && pr.kinds
            App.ApplyKinds(pr.kinds)
        else
            App.ApplyKinds(0)
        if pr.saved && pr.layout
            App.InitLinkPaths(pr.layout)
        else
            App.InitLinkPaths(0)
        lostChanged := App.CheckLostPaths()
        ; theme/skin without re-ApplyKinds
        if pr.theme
            App.cfg.theme := pr.theme
        if pr.pal
            App.cfg.pal := App.ClonePal(pr.pal)
        App.cfg.bright := Integer(pr.bright)
        App.cfg.contrast := Integer(pr.contrast)
        App.ApplyTheme()
        if redraw
            App.DrawBanksUi()
        if lostChanged {
            if persist {
                App.RefreshIfChanged(true)
            } else {
                ; Soft-write heal into working preset; Save once so disk matches healed paths
                App.StorePreset(App.preset)
                App.Save()
                App.Log("HEAL/LOST paths fixed")
                if redraw
                    App.DrawBanksUi()
            }
        } else if persist {
            App.StorePreset(App.preset)
            App.Save()
        }
    }

    static SwitchPreset(n, keepQ := false) {
        n := Min(6, Max(1, Integer(n)))
        if n = App.preset {
            if !keepQ
                App.qmode := false
            return
        }
        App.StorePreset(App.preset)
        App.SetPresetGroupData(n, true, true)
        if !keepQ
            App.qmode := false
        ; No flashN + delayed RebuildHud — that caused a second HUD flicker ~0.5s later
        App.flashN := 0
        App.Log("PRESET  " App.PresetTag(n) "  " App.presets[n].name)
    }

    static ClearFlash(*) {
        App.flashN := 0
    }

    static CellClick(bank, i, *) {
        if GetKeyState("Alt", "P") && GetKeyState("Ctrl", "P") {
            c := App.layout[bank][i]
            c.path := ""
            c.label := ""
            c.tint := 0
            App.Save()
            App.Log("CLEAR  " StrUpper(bank) i)
            App.RebuildHud()
            return
        }
        kind := App.BankKind(bank)
        if GetKeyState("Alt", "P") {
            if kind = "links" {
                App.EditLinkTitle(bank, i)
                return
            }
            c := App.layout[bank][i]
            if c.path = ""
                return
            c.tint := Mod(c.tint + 1, 6)
            App.Save()
            App.Log("TINT  " StrUpper(bank) i)
            App.RebuildHud()
            return
        }
        c := App.layout[bank][i]
        if App.tilde {
            if kind = "links" {
                App.BindLinkFromClipboard(bank, i)
                return
            }
            App.StartRec(bank, i)
            return
        }
        if c.path = ""
            return
        App.Launch(bank, i)
    }

    static OnDigit(n) {
        if !App.hudOpen
            return
        if App.qmode {
            App.SwitchPreset(n)
            return
        }
        if App.slot = ""
            return
        App.CellClick(App.slot, n)
    }

    ; Cross-menu mouse wheel (button 3 roll): Q on → preset±1; Q off → W/A/S/D cycle
    static OnMouseWheel(dir) {
        if !App.hudOpen || App.rec != ""
            return
        if A_TickCount - App.lastWheel < 40
            return
        App.lastWheel := A_TickCount
        if App.qmode {
            ; Preset wheel: hard clamp 1..6, no wrap
            n := App.preset + dir
            if n < 1 || n > 6
                return
            App.SwitchPreset(n, true)
            return
        }
        banks := App.BANKS
        idx := 0
        if App.slot != "" {
            loop banks.Length {
                if banks[A_Index] = App.slot {
                    idx := A_Index
                    break
                }
            }
        }
        if idx = 0 {
            idx := (dir > 0) ? 1 : banks.Length
        } else {
            idx += dir
            if idx > banks.Length
                idx := 1
            else if idx < 1
                idx := banks.Length
        }
        App.PickSlot(banks[idx])
    }

    static StartRec(bank, i) {

        App.CloseHud()
        App.rec := bank ":" i
        kind := App.BankKind(bank)
        App.Log("REC  " StrUpper(bank) i "  click " kind " on desktop / Explorer")
        g := App.MkGui()
        g.BackColor := App.COL_FILL
        g.SetFont("s16 c" App.COL_LIME, App.fontName)
        App.AddT(g, "x10 y10 w18 h18 Background" App.COL_LIME)
        App.AddT(g, "x36 y8 w300 h22", StrUpper(kind) "  " StrUpper(bank) i)
        g.SetFont("s13 c" App.COL_MUTED, App.fontName)
        App.AddT(g, "x36 y30 w340", "click it  ·  Esc / ~ cancel")
        g.OnEvent("DropFiles", ObjBindMethod(App, "OnDrop"))
        g.Show("x12 y" A_ScreenHeight - 90 " w380 h56 NoActivate")
        App.recGui := g
    }

    static CancelRec(*) {
        if App.rec
            App.Log("CANCEL  " StrReplace(StrUpper(App.rec), ":", ""))
        App.KillRecGui()
        App.rec := ""
    }

    static KillRecGui() {
        if App.recGui {
            try App.recGui.Destroy()
            App.recGui := 0
        }
    }

    static OnRecClick(*) {
        if !App.rec
            return
        if A_TickCount - App.lastRecClick < 180
            return
        App.lastRecClick := A_TickCount
        if App.OverWallpaper()
            return
        try {
            MouseGetPos(, , &hwnd)
            if App.OwnsHwnd(App.recGui, hwnd) || App.OwnsHwnd(App.logGui, hwnd) || App.OwnsHwnd(App.hintGui, hwnd)
                return
            try pn := WinGetProcessName(hwnd)
            catch
                pn := ""
            if InStr(StrLower(pn), "wallpaper")
                return
            path := App.PathUnder(hwnd)
            if path = ""
                return
            App.BindPath(path)
        } catch {
            try App.Log("REC  skip")
        }
    }

    static ExplorerRoot(hwnd) {
        r := DllCall("user32\GetAncestor", "ptr", hwnd, "uint", 2, "ptr")
        if !r
            r := hwnd
        try c := WinGetClass("ahk_id " r)
        catch
            c := ""
        if c = "CabinetWClass" || c = "ExploreWClass"
            return r
        return 0
    }

    static IsDesktopHwnd(hwnd) {
        try c := WinGetClass("ahk_id " hwnd)
        catch
            c := ""
        if c ~= "i)(Progman|WorkerW|SHELLDLL_DefView|SysListView32)"
            return true
        r := DllCall("user32\GetAncestor", "ptr", hwnd, "uint", 2, "ptr")
        try rc := WinGetClass("ahk_id " r)
        catch
            rc := ""
        return rc ~= "i)(Progman|WorkerW)"
    }

    static PathUnder(hwnd) {
        ex := App.ExplorerRoot(hwnd)
        if ex
            return App.ExplorerPath(ex)
        if App.IsDesktopHwnd(hwnd) {
            p := App.DesktopSelected()
            if p != ""
                return p
            return App.DesktopHit()
        }
        return ""
    }

    static LooksLikePath(s) {
        s := Trim(s)
        return s != "" && (InStr(s, ":\") || SubStr(s, 1, 2) = "\\")
    }

    static ExistingPath(s) {
        s := Trim(s, " `t`r`n`"")
        if s = ""
            return ""
        if FileExist(s) || DirExist(s)
            return s
        return ""
    }

    static ExplorerPath(hwnd) {
        root := DllCall("user32\GetAncestor", "ptr", hwnd, "uint", 2, "ptr")
        try {
            for win in ComObject("Shell.Application").Windows {
                try {
                    wh := Integer(win.HWND)
                    if wh != Integer(hwnd) && wh != Integer(root)
                        continue
                    sel := win.Document.SelectedItems
                    if sel.Count >= 1
                        return sel.Item(0).Path
                    try {
                        f := win.Document.FocusedItem
                        if f && f.Path
                            return f.Path
                    }
                    bank := StrSplit(App.rec, ":")[1]
                    if App.BankKind(bank) = "folder"
                        return win.Document.Folder.Self.Path
                    return ""
                }
            }
        }
        return ""
    }

    static DesktopHit() {
        MouseGetPos(&sx, &sy)
        def := App.FindDefView()
        if !def
            return ""
        lv := DllCall("user32\FindWindowEx", "ptr", def, "ptr", 0, "str", "SysListView32", "ptr", 0, "ptr")
        if !lv
            return ""
        pt := Buffer(8)
        NumPut("int", sx, "int", sy, pt)
        DllCall("user32\ScreenToClient", "ptr", lv, "ptr", pt)
        hti := Buffer(24, 0)
        NumPut("int", NumGet(pt, 0, "int"), "int", NumGet(pt, 4, "int"), hti)
        idx := SendMessage(0x1012, 0, hti, lv)
        if idx < 0
            return ""
        name := App.LVGetText(lv, idx)
        return App.ShellResolveName(name)
    }

    static LVGetText(lv, idx) {
        buf := Buffer(1040, 0)
        lvi := Buffer(88, 0)
        NumPut("UInt", 1, lvi, 0)
        NumPut("Int", idx, lvi, 4)
        pszOff := A_PtrSize = 8 ? 24 : 20
        NumPut("Ptr", buf.Ptr, lvi, pszOff)
        NumPut("Int", 260, lvi, pszOff + A_PtrSize)
        SendMessage(0x1073, idx, lvi, lv)
        return Trim(StrGet(buf, "UTF-16"))
    }

    static DesktopSelected() {
        names := ""
        def := App.FindDefView()
        if def {
            lv := DllCall("user32\FindWindowEx", "ptr", def, "ptr", 0, "str", "SysListView32", "ptr", 0, "ptr")
            if lv {
                try names := ListViewGetContent("Selected", "ahk_id " lv)
            }
        }
        if names = "" {
            for cls in ["Progman", "WorkerW"] {
                if !WinExist("ahk_class " cls)
                    continue
                try names := ListViewGetContent("Selected", "SysListView321", "ahk_class " cls)
                if names != ""
                    break
            }
        }
        if names = ""
            return ""
        first := Trim(StrSplit(StrSplit(names, "`n")[1], "`t")[1])
        return App.ShellResolveName(first)
    }

    static ShellResolveName(name) {
        name := Trim(name)
        if name = ""
            return ""
        if p := App.ExistingPath(name)
            return p
        sh := ComObject("Shell.Application")
        folders := []
        try folders.Push(sh.NameSpace(0))
        try folders.Push(sh.NameSpace(A_Desktop))
        try folders.Push(sh.NameSpace(A_DesktopCommon))
        MouseGetPos(, , &hwnd)
        root := DllCall("user32\GetAncestor", "ptr", hwnd, "uint", 2, "ptr")
        try {
            for win in sh.Windows {
                try {
                    wh := Integer(win.HWND)
                    if wh = Integer(hwnd) || wh = Integer(root)
                        folders.Push(win.Document.Folder)
                }
            }
        }
        for ns in folders {
            if !ns
                continue
            for ext in ["", ".lnk", ".exe", ".url", ".bat", ".cmd"] {
                try {
                    it := ns.ParseName(name ext)
                    if it {
                        p := it.Path
                        if p != "" && (FileExist(p) || DirExist(p))
                            return p
                    }
                }
            }
        }
        for rootDir in [A_Desktop, A_DesktopCommon] {
            for ext in ["", ".lnk", ".exe", ".url", ".bat", ".cmd"] {
                p := rootDir "\" name ext
                if FileExist(p) || DirExist(p)
                    return p
            }
        }
        return ""
    }

    static FindDefView() {
        hwnd := WinExist("ahk_class Progman")
        dv := DllCall("user32\FindWindowEx", "ptr", hwnd, "ptr", 0, "str", "SHELLDLL_DefView", "ptr", 0, "ptr")
        if dv
            return dv
        w := 0
        loop 32 {
            w := DllCall("user32\FindWindowEx", "ptr", 0, "ptr", w, "str", "WorkerW", "ptr", 0, "ptr")
            if !w
                break
            dv := DllCall("user32\FindWindowEx", "ptr", w, "ptr", 0, "str", "SHELLDLL_DefView", "ptr", 0, "ptr")
            if dv
                return dv
        }
        return 0
    }

    static OnDrop(gui, files, *) {
        if files.Length
            App.BindPath(files[1])
    }

    static OnPaste(*) {
        if !App.rec
            return
        path := Trim(A_Clipboard, " `t`r`n`"")
        if path = "" || !(InStr(path, ":\") || SubStr(path, 1, 2) = "\\")
            return
        App.BindPath(path)
    }

    static BindPath(path) {
        if !App.rec
            return
        path := Trim(path, " `t`r`n`"")
        resolved := App.Resolve(path)
        bank := StrSplit(App.rec, ":")[1]
        i := Integer(StrSplit(App.rec, ":")[2])
        kind := App.BankKind(bank)
        isDir := !!(DirExist(resolved) || DirExist(path))
        isFile := !!(FileExist(resolved) || FileExist(path))
        if kind = "folder" {
            if !isDir {
                if isFile {
                    SplitPath(resolved, , &dir)
                    resolved := dir
                    isDir := !!DirExist(resolved)
                }
                if !isDir {
                    App.Log("NEED FOLDER")
                    return
                }
            }
        } else {
            if isDir {
                App.Log("NEED EXE")
                return
            }
            if StrLower(SubStr(resolved, -4)) = ".lnk" || !FileExist(resolved) {
                App.Log("NEED EXE  no target")
                return
            }
        }
        label := App.Stem(resolved)
        App.layout[bank][i].label := label
        App.layout[bank][i].path := resolved
        App.layout[bank][i].tint := 0
        App.Save()
        App.KillRecGui()
        App.rec := ""
        App.Log("BIND  " StrUpper(bank) i "  " label)
    }

    static Launch(bank, i) {
        c := App.layout[bank][i]
        if c.path = "" {
            App.Log("EMPTY  " StrUpper(bank) i)
            return
        }
        kind := App.BankKind(bank)
        if kind = "links" {
            App.LaunchLink(bank, i)
            return
        }
        path := App.Resolve(c.path)
        App.CloseHud()
        if kind = "folder" {
            if !DirExist(path) {
                App.Log("MISS  " c.label)
                return
            }
            try Run('explorer.exe "' path '"')
            App.Log("OPEN  " c.label)
            return
        }
        if !FileExist(path) {
            App.Log("MISS  " c.label)
            return
        }
        SplitPath(path, , &dir)
        try Run('"' path '"', dir)
        App.Log("RUN  " c.label)
    }

    static Resolve(path) {
        cur := Trim(path, " `t`r`n`"")
        loop 8 {
            if StrLower(SubStr(cur, -4)) != ".lnk"
                break
            next := App.LnkTarget(cur)
            if next = "" || next = cur
                break
            cur := next
        }
        return cur
    }

    static LnkTarget(lnk) {
        ; Shell.Application first — WScript often returns empty TargetPath for localized .lnk (Яндекс etc.)
        try {
            SplitPath(lnk, &name, &dir)
            ns := ComObject("Shell.Application").NameSpace(dir)
            if ns {
                it := ns.ParseName(name)
                if it {
                    link := it.GetLink
                    if link {
                        t := Trim(link.Path, " `t`"")
                        if t != ""
                            return t
                    }
                }
            }
        }
        try {
            sc := ComObject("WScript.Shell").CreateShortcut(lnk)
            t := Trim(sc.TargetPath, " `t`"")
            if t != ""
                return t
        }
        return ""
    }

    static Stem(path) {
        path := RTrim(path, "\")
        SplitPath(path, &name, , &ext, &nne)
        n := nne != "" ? nne : name
        return n != "" ? n : "ITEM"
    }

    static Letters(label) {
        clean := RegExReplace(label, "[^A-Za-z0-9]", "")
        return StrUpper(SubStr(clean != "" ? clean : "AP", 1, 2))
    }


    static TrackHud(hwnd) {
        if !hwnd
            return
        App.hudHwnds.Push(Integer(hwnd))
    }

    static KillGui(name) {
        ; AHK v2: ByRef (&) cannot target class properties — pass name string.
        ref := App.%name%
        if !ref {
            App.%name% := 0
            return
        }
        hwnd := 0
        try hwnd := Integer(ref.Hwnd)
        try ref.Destroy()
        if hwnd {
            try {
                if WinExist("ahk_id " hwnd)
                    WinClose("ahk_id " hwnd)
            }
            try {
                if WinExist("ahk_id " hwnd)
                    WinKill("ahk_id " hwnd)
            }
            keep := []
            for h in App.hudHwnds {
                if Integer(h) != hwnd
                    keep.Push(Integer(h))
            }
            App.hudHwnds := keep
        }
        App.%name% := 0
    }

    static SweepHud() {
        ; Force-close every HUD/overlay/hint hwnd we created, even if Gui refs were lost.
        for hwnd in App.hudHwnds {
            try {
                if WinExist("ahk_id " hwnd)
                    WinClose("ahk_id " hwnd)
            }
            try {
                if WinExist("ahk_id " hwnd)
                    WinKill("ahk_id " hwnd)
            }
        }
        App.hudHwnds := []
        App.KillGui("panelGui")
        App.KillGui("hudGui")
        App.KillGui("overlayGui")
        App.KillGui("hintGui")
        App.FreeBmp()
    }

    static CloseHud(*) {
        App.hudOpen := false
        App.HideCharge()
        App.SweepHud()
        App.ctrlKeys := Map()
        App.ctrlTilde := 0
        App.ctrlTildeFill := 0
        App.slot := ""
        App.tilde := false
        App.qmode := false
        App.flashN := 0
    }

    ; Contextual bottom HUD hints (laconic RU). Priority: Q → ~ → bank → no slot.
    static HintLines(&l1, &l2) {
        if App.qmode {
            l1 := "Q · 1–6 — пресет (без цикла) · колесо — пресет ±1"
            l2 := "Q снова — выйти · Esc — закрыть"
            return
        }
        if App.tilde {
            if App.slot = "" {
                l1 := "~ запись · сначала открой банк (WASD)"
                l2 := "Esc/~ — отмена"
                return
            }
            kind := App.BankKind(App.slot)
            if kind = "folder" {
                l1 := "~ запись · клик ячейки — выбрать папку в проводнике/рабочем столе"
                l2 := "Esc/~ — отмена · после выбора папка сохранится в слот"
            } else if kind = "links" {
                l1 := "~ запись · клик строки — взять ссылку из буфера"
                l2 := "есть URL — сохранить · нет — отмена · Esc/~ выйти из записи"
            } else {
                l1 := "~ запись · клик ячейки — указать exe/ярлык"
                l2 := "Esc/~ — отмена · файл сохранится в слот"
            }
            return
        }
        if App.slot = "" {
            l1 := "WASD — открыть банк · колесо — цикл банков · Esc — закрыть"
            l2 := "Q — пресеты · ~ — запись · 1-6 с Q — выбрать пресет"
            return
        }
        kind := App.BankKind(App.slot)
        if kind = "folder" {
            l1 := "клик / 1–6 — открыть папку · Alt — цвет · Alt+Ctrl — очистить"
            l2 := "колесо — другой банк · ~ запись · Q пресеты · Esc закрыть"
        } else if kind = "links" {
            l1 := "клик / 1–6 — открыть в браузере · Alt — название · Alt+Ctrl — очистить"
            l2 := "колесо — банк · ~ из буфера · Q пресеты · Esc закрыть"
        } else {
            l1 := "клик / 1–6 — запустить · Alt — цвет · Alt+Ctrl — очистить"
            l2 := "колесо — другой банк · ~ запись · Q пресеты · Esc закрыть"
        }
    }

    static ShowHints() {
        App.HideHints()
        if !App.cfg.hints || !App.hudOpen
            return
        App.HintLines(&l1, &l2)
        W := Min(980, A_ScreenWidth - 32)
        H := 120
        hdc := 0, hbm := 0, old := 0, bits := 0
        App.MakeDib(W, H, &hdc, &hbm, &old, &bits)
        App.Fill(hdc, 0, 0, W, H, App.COL_FILL)
        App.Frame(hdc, 0, 0, W, H, App.COL_LIME)
        App.Txt(hdc, 16, 8, W - 32, 50, l1, App.COL_LIME, 18, "lv")
        App.Txt(hdc, 16, 62, W - 32, 50, l2, App.COL_MUTED, 18, "lv")
        path := A_Temp "\aw_futa_hint.bmp"
        App.WriteBmp24(path, hdc, hbm, W, H)
        DllCall("SelectObject", "ptr", hdc, "ptr", old, "ptr")
        DllCall("DeleteObject", "ptr", hbm)
        DllCall("DeleteDC", "ptr", hdc)
        g := App.MkGui()
        g.BackColor := App.COL_FILL
        pic := g.Add("Picture", "x0 y0 w" W " h" H, path)
        g.Show("x" Max(8, (A_ScreenWidth - W) // 2) " y" (A_ScreenHeight - H - 16) " w" W " h" H " NoActivate")
        WinSetAlwaysOnTop(true, g.Hwnd)
        App.hintGui := g
        App.TrackHud(g.Hwnd)
    }

    static HideHints() {
        App.KillGui("hintGui")
    }

    static ClickAway(*) {
        MouseGetPos(, , &hwnd)
        if App.OwnsHwnd(App.hudGui, hwnd) || App.OwnsHwnd(App.panelGui, hwnd) || App.OwnsHwnd(App.logGui, hwnd) || App.OwnsHwnd(App.setGui, hwnd) || App.OwnsHwnd(App.hintGui, hwnd)
            return
        App.CloseHud()
    }

    static OwnsHwnd(guiObj, hwnd) {
        if !guiObj
            return false
        try root := Integer(guiObj.Hwnd)
        catch
            return false
        hwnd := Integer(hwnd)
        if hwnd = root
            return true
        return DllCall("IsChild", "Ptr", root, "Ptr", hwnd, "Int")
    }

    static Log(text) {
        App.logs.Push(A_Hour ":" A_Min ":" A_Sec "  " text)
        if App.logs.Length > 40
            App.logs.RemoveAt(1)
        App.logText := text
        App.ShowLog()
    }

    static ShowLog() {
        if App.logGui {
            try App.logGui["Line"].Value := App.logText
            App.ArmLogHide()
            return
        }
        g := App.MkGui()
        g.BackColor := App.COL_FILL
        g.SetFont("s12 c" App.COL_LIME, App.fontName)
        App.AddT(g, "vLine x8 y8 w520 h20", App.logText)
        btn := App.AddT(g, "x536 y6 w52 h22 Center Background" App.COL_PANEL " c" App.COL_LIME, "COPY")
        btn.OnEvent("Click", (*) => App.CopyLog())
        g.OnEvent("Close", (*) => 0)
        g.Show("x12 y" A_ScreenHeight - 44 " w600 h32 NoActivate")
        App.logGui := g
        SetTimer(ObjBindMethod(App, "LogHoverCheck"), 100)
        App.ArmLogHide()
    }

    static LogHoverCheck(*) {
        if !App.logGui {
            SetTimer(ObjBindMethod(App, "LogHoverCheck"), 0)
            App.logHover := false
            return
        }
        MouseGetPos(, , &hwnd)
        over := App.OwnsHwnd(App.logGui, hwnd)
        if over {
            App.logHover := true
            SetTimer(ObjBindMethod(App, "HideLog"), 0)
        } else if App.logHover {
            App.logHover := false
            App.ArmLogHide()
        }
    }

    static ArmLogHide() {
        SetTimer(ObjBindMethod(App, "HideLog"), 0)
        if !App.logHover
            SetTimer(ObjBindMethod(App, "HideLog"), -2500)
    }

    static HideLog(*) {
        if App.logHover
            return
        if App.logGui {
            try App.logGui.Destroy()
            App.logGui := 0
        }
        SetTimer(ObjBindMethod(App, "LogHoverCheck"), 0)
        App.logHover := false
    }

    static CopyLog(*) {
        dump := "AW_futaHotKey " App.VER "`nholdMs=" App.cfg.holdMs " theme=" App.cfg.theme " scale=" App.SCALE_LBL[App.cfg.scale] "`n-- log --`n"
        for line in App.logs
            dump .= line "`n"
        A_Clipboard := dump
        App.Log("COPY  dump")
    }

    static NormHex(s) {
        s := StrLower(RegExReplace(s, "[^0-9A-Fa-f]", ""))
        if StrLen(s) = 6
            return s
        return "99e550"
    }

    static HexRGB(r, g, b) {
        return Format("{:02x}{:02x}{:02x}", Max(0, Min(255, Integer(r))), Max(0, Min(255, Integer(g))), Max(0, Min(255, Integer(b))))
    }

    static SplitRGB(hex) {
        hex := App.NormHex(hex)
        return [Integer("0x" SubStr(hex, 1, 2)), Integer("0x" SubStr(hex, 3, 2)), Integer("0x" SubStr(hex, 5, 2))]
    }

    static DimHex(hex, k) {
        c := App.SplitRGB(hex)
        return App.HexRGB(c[1] * k, c[2] * k, c[3] * k)
    }

    static MixHex(a, b, t) {
        ca := App.SplitRGB(a)
        cb := App.SplitRGB(b)
        return App.HexRGB(ca[1] + (cb[1] - ca[1]) * t, ca[2] + (cb[2] - ca[2]) * t, ca[3] + (cb[3] - ca[3]) * t)
    }

    static WinAccent() {
        col := 0
        opaque := 0
        if !DllCall("dwmapi\DwmGetColorizationColor", "uint*", &col, "int*", &opaque) {
            r := (col >> 16) & 0xFF
            g := (col >> 8) & 0xFF
            b := col & 0xFF
            if r + g + b > 24
                return App.HexRGB(r, g, b)
        }
        try {
            raw := Integer(RegRead("HKCU\Software\Microsoft\Windows\DWM", "AccentColor"))
            return App.HexRGB(raw & 0xFF, (raw >> 8) & 0xFF, (raw >> 16) & 0xFF)
        }
        return App.PAL_DEF.accent
    }

    static WinPalette() {
        acc := App.WinAccent()
        return {
            bg: "0d0b12",
            fill: App.MixHex("222034", acc, 0.18),
            accent: acc,
            muted: App.DimHex(acc, 0.55)
        }
    }

    static PaletteNow() {
        if App.cfg.theme = "windows"
            return App.WinPalette()
        if App.cfg.theme = "custom"
            return App.cfg.pal
        return {bg: App.PAL_DEF.bg, fill: App.PAL_DEF.fill, accent: App.cfg.pal.accent, muted: App.cfg.pal.muted}
    }

    static TuneHex(hex) {
        c := App.SplitRGB(hex)
        k := 1 + App.cfg.contrast / 100
        b := App.cfg.bright * 255 / 100
        return App.HexRGB((c[1] - 128) * k + 128 + b, (c[2] - 128) * k + 128 + b, (c[3] - 128) * k + 128 + b)
    }

    static ApplyTheme() {
        p := App.PaletteNow()
        App.COL_BG := App.TuneHex(p.bg)
        App.COL_FILL := App.TuneHex(p.fill)
        App.COL_LIME := App.TuneHex(p.accent)
        App.COL_MUTED := App.TuneHex(p.muted)
        App.COL_PANEL := App.TuneHex(App.MixHex(p.fill, p.accent, 0.12))
        App.COL_CELL := App.TuneHex("1a1826")
    }

    static ThemeClick(name, *) {
        App.cfg.theme := name
        App.ApplyTheme()
        App.Save()
        App.Log("THEME  " name)
        App.RefreshSettings()
        if App.hudOpen
            App.RebuildHud()
    }

    static SwatchClick(key, *) {
        if App.cfg.theme = "windows"
            return
        if App.cfg.theme = "default" && (key = "bg" || key = "fill")
            return
        cur := (key = "accent" || key = "muted" || key = "bg" || key = "fill") ? App.cfg.pal.%key% : App.PAL_DEF.accent
        nxt := App.PickColor(cur)
        if nxt = cur
            return
        App.cfg.pal.%key% := nxt
        App.ApplyTheme()
        App.Save()
        App.Log("COLOR  " key "  " nxt)
        App.RefreshSettings()
        if App.hudOpen
            App.RebuildHud()
    }

    static PickColor(hex) {
        if !App.custCols
            App.custCols := Buffer(64, 0)
        cc := Buffer(72, 0)
        NumPut("uint", 72, cc, 0)
        hwnd := 0
        try hwnd := App.setGui.Hwnd
        NumPut("ptr", hwnd, cc, 8)
        NumPut("uint", App.BGR(hex), cc, 24)
        NumPut("ptr", App.custCols.Ptr, cc, 32)
        NumPut("uint", 0x3, cc, 40)
        if !DllCall("comdlg32\ChooseColorW", "ptr", cc, "int")
            return hex
        rgb := NumGet(cc, 24, "uint")
        return App.HexRGB(rgb & 0xFF, (rgb >> 8) & 0xFF, (rgb >> 16) & 0xFF)
    }

    static DrawChip(hdc, x, y, w, h, label, on) {
        App.Fill(hdc, x, y, w, h, on ? App.COL_PANEL : App.COL_FILL)
        App.Frame(hdc, x, y, w, h, App.COL_LIME)
        App.Txt(hdc, x + 2, y + 2, w - 4, h - 4, label, App.COL_LIME, App.PxS(16), "cv")
    }

    static DrawTri(hdc, cx, y, w, h, hex) {
        pts := Buffer(24)
        NumPut("int", cx, pts, 0)
        NumPut("int", y, pts, 4)
        NumPut("int", cx - w // 2, pts, 8)
        NumPut("int", y + h, pts, 12)
        NumPut("int", cx + w // 2, pts, 16)
        NumPut("int", y + h, pts, 20)
        br := DllCall("CreateSolidBrush", "uint", App.BGR(hex), "ptr")
        pe := DllCall("CreatePen", "int", 0, "int", 1, "uint", App.BGR(hex), "ptr")
        oldb := DllCall("SelectObject", "ptr", hdc, "ptr", br, "ptr")
        oldp := DllCall("SelectObject", "ptr", hdc, "ptr", pe, "ptr")
        DllCall("Polygon", "ptr", hdc, "ptr", pts, "int", 3)
        DllCall("SelectObject", "ptr", hdc, "ptr", oldb, "ptr")
        DllCall("SelectObject", "ptr", hdc, "ptr", oldp, "ptr")
        DllCall("DeleteObject", "ptr", br)
        DllCall("DeleteObject", "ptr", pe)
    }

    static DrawSlider(hdc, x, y, w, label, valText, t, hitId) {
        App.Txt(hdc, x, y, w, App.PxS(22), label, App.COL_LIME, App.PxS(16), "lt")
        App.Txt(hdc, x + w - App.PxS(90), y, App.PxS(90), App.PxS(22), valText, App.COL_MUTED, App.PxS(16), "lt")
        App.Fill(hdc, x, y + App.PxS(26), w, App.PxS(10), App.COL_FILL)
        App.Frame(hdc, x, y + App.PxS(26), w, App.PxS(10), App.COL_LIME)
        kx := x + Max(0, Min(w - App.PxS(10), Round((w - App.PxS(10)) * t)))
        App.Fill(hdc, kx, y + App.PxS(20), App.PxS(10), App.PxS(22), App.COL_LIME)
        App.setHits.Push({t: "slider", id: hitId, x: x, y: y + App.PxS(16), w: w, h: App.PxS(30)})
    }

    static CloseSettings(*) {
        try App.Save()
        if App.setGui {
            try App.setGui.GetPos(&sx, &sy)
            App.setX := sx
            App.setY := sy
            try App.setGui.Destroy()
        }
        App.setGui := 0
        App.iniMTime := App.IniStamp()
    }

    static OpenSettings(*) {
        if App.setGui {
            try App.setGui.GetPos(&sx, &sy)
            App.setX := sx
            App.setY := sy
            try App.setGui.Destroy()
            App.setGui := 0
        }
        App.ApplyTheme()
        App.setHits := []
        W := App.PxS(540), H := App.PxS(860)
        bar := App.PxS(22)
        hdc := 0, hbm := 0, old := 0, bits := 0
        App.MakeDib(W, H, &hdc, &hbm, &old, &bits)
        App.Fill(hdc, 0, 0, W, H, App.COL_BG)
        App.Frame(hdc, 0, 0, W, H, App.COL_LIME)
        App.Fill(hdc, 1, 1, W - 2, bar, App.COL_FILL)
        App.DrawTri(hdc, W // 2, App.PxS(3), App.PxS(18), bar - App.PxS(6), App.COL_LIME)
        App.setHits.Push({t: "drag", id: 1, x: 0, y: 0, w: W, h: bar + App.PxS(36)})
        App.Txt(hdc, App.PxS(16), bar + App.PxS(6), App.PxS(400), App.PxS(28), "AW_futaHotKey", App.COL_LIME, App.PxS(24), "lt")
        App.Txt(hdc, App.PxS(16), bar + App.PxS(32), App.PxS(400), App.PxS(20), "SETTINGS", App.COL_MUTED, App.PxS(14), "lt")
        tabs := ["general", "hud", "theme", "system"]
        tx := App.PxS(16)
        ty := bar + App.PxS(56)
        tw := App.PxS(120), th := App.PxS(34)
        for name in tabs {
            on := (App.setTab = name)
            App.DrawChip(hdc, tx, ty, tw, th, StrUpper(name), on)
            App.setHits.Push({t: "tab", id: name, x: tx, y: ty, w: tw, h: th})
            tx += App.PxS(128)
        }
        y := bar + App.PxS(102)
        pad := App.PxS(16)
        inner := W - pad * 2
        switch App.setTab {
            case "hud":
                App.Txt(hdc, pad, y, inner, App.PxS(22), "HUD SETTINGS", App.COL_MUTED, App.PxS(16), "lt")
                y += App.PxS(28)
                App.DrawSlider(hdc, pad, y, inner, "OVERALL SCALE", App.SCALE_LBL[App.cfg.scale] "%", (App.cfg.scale - 1) / 4, "scale")
                y += App.PxS(58)
                App.DrawSlider(hdc, pad, y, inner, "TEXT SCALE", App.SCALE_LBL[App.cfg.textScale] "%", (App.cfg.textScale - 1) / 4, "text")
                y += App.PxS(58)
                App.DrawSlider(hdc, pad, y, inner, "CELL / THUMB SCALE", App.SCALE_LBL[App.cfg.cellScale] "%", (App.cfg.cellScale - 1) / 4, "cell")
                y += App.PxS(58)
                App.DrawSlider(hdc, pad, y, inner, "OVERLAY", App.cfg.overlay, (App.cfg.overlay - 15) / (220 - 15), "overlay")
                y += App.PxS(64)
                App.Fill(hdc, pad, y, inner, 1, App.COL_LIME)
                y += App.PxS(14)
                App.DrawSlider(hdc, pad, y, inner, "SETTINGS WINDOW", App.SCALE_LBL[App.cfg.setScale] "%", (App.cfg.setScale - 1) / 4, "setwin")
                y += App.PxS(62)
                App.DrawChip(hdc, pad, y, inner, App.PxS(44), (App.cfg.charge ? "[x]  HOLD PROCESS" : "[ ]  HOLD PROCESS"), App.cfg.charge)
                App.setHits.Push({t: "charge", id: 1, x: pad, y: y, w: inner, h: App.PxS(44)})
            case "theme":
                App.Txt(hdc, pad, y, inner, App.PxS(22), "THEME", App.COL_MUTED, App.PxS(16), "lt")
                y += App.PxS(28)
                x := pad
                for name in ["default", "windows", "custom"] {
                    on := (App.cfg.theme = name)
                    cap := (on ? "● " : "○ ") name
                    App.DrawChip(hdc, x, y, App.PxS(160), App.PxS(40), cap, on)
                    App.setHits.Push({t: "theme", id: name, x: x, y: y, w: App.PxS(160), h: App.PxS(40)})
                    x += App.PxS(170)
                }
                y += App.PxS(52)
                p := App.PaletteNow()
                for key in ["bg", "fill", "accent", "muted"] {
                    col := App.TuneHex(p.%key%)
                    App.Txt(hdc, pad, y, App.PxS(90), App.PxS(36), StrUpper(key), App.COL_MUTED, App.PxS(16), "lt")
                    App.Fill(hdc, pad + App.PxS(100), y, inner - App.PxS(100), App.PxS(36), col)
                    App.Frame(hdc, pad + App.PxS(100), y, inner - App.PxS(100), App.PxS(36), App.COL_LIME)
                    App.Txt(hdc, pad + App.PxS(100), y, inner - App.PxS(100), App.PxS(36), p.%key%, App.COL_BG, App.PxS(16), "cv")
                    can := (App.cfg.theme = "custom") || (App.cfg.theme = "default" && (key = "accent" || key = "muted"))
                    if can
                        App.setHits.Push({t: "swatch", id: key, x: pad + App.PxS(100), y: y, w: inner - App.PxS(100), h: App.PxS(36)})
                    y += App.PxS(44)
                }
                App.Fill(hdc, pad, y, App.PxS(160), App.PxS(40), "222034")
                App.Frame(hdc, pad, y, App.PxS(160), App.PxS(40), "99e550")
                App.Txt(hdc, pad, y, App.PxS(160), App.PxS(40), "RESET", "99e550", App.PxS(16), "cv")
                App.setHits.Push({t: "themereset", id: 1, x: pad, y: y, w: App.PxS(160), h: App.PxS(40)})
                y += App.PxS(52)
                App.DrawSlider(hdc, pad, y, inner, "BRIGHTNESS", (App.cfg.bright >= 0 ? "+" : "") App.cfg.bright, (App.cfg.bright + 50) / 100, "bright")
                y += App.PxS(58)
                App.DrawSlider(hdc, pad, y, inner, "CONTRAST", (App.cfg.contrast >= 0 ? "+" : "") App.cfg.contrast, (App.cfg.contrast + 50) / 100, "contrast")
            case "system":
                App.Txt(hdc, pad, y, inner, App.PxS(22), "SYSTEM", App.COL_MUTED, App.PxS(16), "lt")
                y += App.PxS(28)
                App.Txt(hdc, pad, y, inner, App.PxS(24), "version  " App.VER, App.COL_LIME, App.PxS(16), "lt")
                y += App.PxS(32)
                App.Txt(hdc, pad, y, inner, App.PxS(40), "log strip bottom of screen. hover keeps it. COPY dumps.", App.COL_MUTED, App.PxS(14), "lt")
                y += App.PxS(48)
                App.DrawChip(hdc, pad, y, App.PxS(160), App.PxS(40), "COPY LOG", false)
                App.setHits.Push({t: "copylog", id: 1, x: pad, y: y, w: App.PxS(160), h: App.PxS(40)})
                y += App.PxS(56)
                App.Fill(hdc, pad, y, inner, 1, App.COL_LIME)
                y += App.PxS(16)
                App.DrawChip(hdc, pad, y, inner, App.PxS(40), "CLEAR APP / FOLDERS", false)
                App.setHits.Push({t: "clearbinds", id: 1, x: pad, y: y, w: inner, h: App.PxS(40)})
                y += App.PxS(50)
                App.DrawChip(hdc, pad, y, App.PxS(240), App.PxS(40), (App.cfg.clearApps ? "[x]  APPS" : "[ ]  APPS"), App.cfg.clearApps)
                App.setHits.Push({t: "chkapp", id: 1, x: pad, y: y, w: App.PxS(240), h: App.PxS(40)})
                App.DrawChip(hdc, pad + App.PxS(256), y, App.PxS(240), App.PxS(40), (App.cfg.clearFolders ? "[x]  FOLDERS" : "[ ]  FOLDERS"), App.cfg.clearFolders)
                App.setHits.Push({t: "chkfold", id: 1, x: pad + App.PxS(256), y: y, w: App.PxS(240), h: App.PxS(40)})
                y += App.PxS(56)
                App.DrawChip(hdc, pad, y, App.PxS(280), App.PxS(40), "RESET APP SETTINGS", false)
                App.setHits.Push({t: "resetcfg", id: 1, x: pad, y: y, w: App.PxS(280), h: App.PxS(40)})
                y += App.PxS(48)
                App.Txt(hdc, pad, y, inner, App.PxS(48), "does not delete saved binds. only settings in this window.", App.COL_LIME, App.PxS(16), "lt")
            default:
                App.Txt(hdc, pad, y, inner, App.PxS(22), "HOLD MS", App.COL_MUTED, App.PxS(16), "lt")
                y += App.PxS(26)
                x := pad
                for ms in [500, 1000, 1500, 2000] {
                    on := (ms = App.cfg.holdMs)
                    App.DrawChip(hdc, x, y, App.PxS(120), App.PxS(40), ms, on)
                    App.setHits.Push({t: "hold", id: ms, x: x, y: y, w: App.PxS(120), h: App.PxS(40)})
                    x += App.PxS(128)
                }
                y += App.PxS(50)
                App.DrawSlider(hdc, pad, y, inner, "HOLD", App.cfg.holdMs " ms", (App.cfg.holdMs - 300) / (3000 - 300), "holdms")
                y += App.PxS(62)
                rows := [
                    ["pause", "pause in game  " (App.cfg.pauseInGame ? "ON" : "OFF")],
                    ["mute", "mute  " (App.cfg.manualMute ? "ON" : "OFF")],
                    ["auto", "start with Windows  " (App.cfg.autostart ? "ON" : "OFF")]
                ]
                for row in rows {
                    App.DrawChip(hdc, pad, y, inner, App.PxS(44), row[2], false)
                    App.setHits.Push({t: row[1], id: 1, x: pad, y: y, w: inner, h: App.PxS(44)})
                    y += App.PxS(52)
                }
                App.DrawChip(hdc, pad, y, inner, App.PxS(44), (App.cfg.hints ? "[x]  HINTS" : "[ ]  HINTS"), App.cfg.hints)
                App.setHits.Push({t: "hints", id: 1, x: pad, y: y, w: inner, h: App.PxS(44)})
                y += App.PxS(52)
                App.Txt(hdc, pad, y, inner, App.PxS(22), "starts hidden in tray", App.COL_MUTED, App.PxS(14), "lt")
        }
        App.DrawChip(hdc, pad, H - App.PxS(52), App.PxS(120), App.PxS(36), "CLOSE", false)
        App.setHits.Push({t: "close", id: 1, x: pad, y: H - App.PxS(52), w: App.PxS(120), h: App.PxS(36)})
        path := A_Temp "\aw_futa_set.bmp"
        App.WriteBmp24(path, hdc, hbm, W, H)
        DllCall("SelectObject", "ptr", hdc, "ptr", old, "ptr")
        DllCall("DeleteObject", "ptr", hbm)
        DllCall("DeleteDC", "ptr", hdc)
        g := App.MkGui()
        g.BackColor := App.COL_BG
        pic := g.Add("Picture", "x0 y0 w" W " h" H, path)
        pic.OnEvent("Click", ObjBindMethod(App, "SetClick"))
        g.OnEvent("Escape", (*) => App.CloseSettings())
        g.OnEvent("Close", (*) => App.CloseSettings())
        if App.setX >= 0
            g.Show("x" App.setX " y" App.setY " w" W " h" H)
        else
            g.Show("w" W " h" H)
        App.setGui := g
    }

    static SliderSet(id, t) {
        t := Max(0, Min(1, t))
        if id = "overlay" {
            App.cfg.overlay := Integer(15 + t * (220 - 15))
            App.Save()
            App.Log("OVERLAY  " App.cfg.overlay)
            App.RefreshSettings()
            return
        }
        if id = "holdms" {
            App.SetHold(300 + t * (3000 - 300))
            return
        }
        if id = "bright" {
            App.cfg.bright := App.Snap10(-50 + t * 100)
            App.ApplyTheme()
            App.Save()
            App.Log("BRIGHT  " App.cfg.bright)
            App.RefreshSettings()
            if App.hudOpen
                App.RebuildHud()
            return
        }
        if id = "contrast" {
            App.cfg.contrast := App.Snap10(-50 + t * 100)
            App.ApplyTheme()
            App.Save()
            App.Log("CONTRAST  " App.cfg.contrast)
            App.RefreshSettings()
            if App.hudOpen
                App.RebuildHud()
            return
        }
        n := Integer(Round(1 + t * 4))
        n := Min(5, Max(1, n))
        if id = "scale"
            App.cfg.scale := n
        else if id = "text"
            App.cfg.textScale := n
        else if id = "cell"
            App.cfg.cellScale := n
        else if id = "setwin"
            App.cfg.setScale := n
        App.Save()
        App.Log("SCALE  " id "  " App.SCALE_LBL[n])
        App.RefreshSettings()
        if App.hudOpen && id != "setwin"
            App.RebuildHud()
    }

    static DragSettings(*) {
        if !App.setGui
            return
        DllCall("user32\ReleaseCapture")
        DllCall("user32\SendMessage", "ptr", App.setGui.Hwnd, "uint", 0xA1, "uptr", 2, "ptr", 0)
    }

    static ThemeReset(*) {
        App.cfg.theme := "default"
        App.cfg.pal := {bg: "0d0b12", fill: "222034", accent: "99e550", muted: "6a8a4a"}
        App.cfg.bright := 0
        App.cfg.contrast := 0
        App.ApplyTheme()
        App.Save()
        App.Log("THEME  reset")
        App.RefreshSettings()
        if App.hudOpen
            App.RebuildHud()
    }

    static ClearBinds(*) {
        ; links banks clear when clearApps (same toggle; no separate clearLinks)
        n := 0
        for bank in App.BANKS {
            kind := App.BankKind(bank)
            if kind = "app" && !App.cfg.clearApps
                continue
            if kind = "links" && !App.cfg.clearApps
                continue
            if kind = "folder" && !App.cfg.clearFolders
                continue
            loop App.CELL {
                App.layout[bank][A_Index].path := ""
                App.layout[bank][A_Index].label := ""
                App.layout[bank][A_Index].tint := 0
                n++
            }
        }
        App.Save()
        App.Log("CLEAR  binds  " n)
        App.RefreshSettings()
        if App.hudOpen
            App.RebuildHud()
    }

    static ResetCfg(*) {
        App.cfg.holdMs := 1000
        App.cfg.pauseInGame := true
        App.cfg.manualMute := false
        App.cfg.autostart := true
        hs := App.HudScaleIndex()
        App.cfg.scale := hs
        App.cfg.textScale := hs
        App.cfg.cellScale := hs
        App.cfg.overlay := 85
        App.cfg.setScale := App.WinScaleIndex()
        App.cfg.bright := 0
        App.cfg.contrast := 0
        App.cfg.hints := true
        App.cfg.charge := true
        App.cfg.theme := "default"
        App.cfg.pal := {bg: "0d0b12", fill: "222034", accent: "99e550", muted: "6a8a4a"}
        App.ApplyTheme()
        App.Save()
        App.Log("RESET  settings  binds kept")
        App.RefreshSettings()
        if App.hudOpen
            App.RebuildHud()
    }

    static SetClick(*) {
        if !App.setGui
            return
        MouseGetPos(&mx, &my)
        pt := Buffer(8)
        NumPut("int", mx, "int", my, pt)
        DllCall("user32\ScreenToClient", "ptr", App.setGui.Hwnd, "ptr", pt)
        lx := NumGet(pt, 0, "int")
        ly := NumGet(pt, 4, "int")
        for h in App.setHits {
            if lx < h.x || ly < h.y || lx >= h.x + h.w || ly >= h.y + h.h
                continue
            switch h.t {
                case "drag": App.DragSettings()
                case "tab":
                    App.setTab := h.id
                    App.RefreshSettings()
                case "hold": App.HoldClick(h.id)
                case "theme": App.ThemeClick(h.id)
                case "swatch": App.SwatchClick(h.id)
                case "pause": App.TogglePause()
                case "mute": App.ToggleMute()
                case "auto": App.ToggleAutostart()
                case "hints":
                    App.cfg.hints := !App.cfg.hints
                    App.Save()
                    App.RefreshSettings()
                    if App.hudOpen {
                        if App.cfg.hints
                            App.ShowHints()
                        else
                            App.HideHints()
                    }
                case "charge":
                    App.cfg.charge := !App.cfg.charge
                    if !App.cfg.charge
                        App.HideCharge()
                    App.Save()
                    App.RefreshSettings()
                case "copylog": App.CopyLog()
                case "themereset": App.ThemeReset()
                case "clearbinds": App.ClearBinds()
                case "chkapp":
                    App.cfg.clearApps := !App.cfg.clearApps
                    App.Save()
                    App.RefreshSettings()
                case "chkfold":
                    App.cfg.clearFolders := !App.cfg.clearFolders
                    App.Save()
                    App.RefreshSettings()
                case "resetcfg": App.ResetCfg()
                case "slider":
                    t := (lx - h.x) / Max(1, h.w)
                    App.SliderSet(h.id, t)
                case "close": App.CloseSettings()
                    App.setX := -1
                    App.setY := -1
            }
            return
        }
    }

    static ScaleClick(n, *) {



        App.cfg.scale := Integer(n)
        App.Save()
        App.Log("SCALE  " App.SCALE_LBL[App.cfg.scale])
        App.RefreshSettings()
        if App.hudOpen
            App.RebuildHud()
    }

    static HoldClick(ms, *) {
        App.SetHold(ms)
    }

    static RefreshSettings() {
        if !App.setGui
            return
        App.OpenSettings()
    }
}

; Hotkey gates outside the class — #HotIf needs plain functions, not class exprs.
FhkIdle() {
    return !App.Muted() && (App.rec = "") && !App.hudOpen && !App.WinHeld()
}
FhkHud() {
    return App.hudOpen && (App.rec = "") && !App.WinHeld()
}
FhkRecWp() {
    return (App.rec != "") && App.OverWallpaper()
}
FhkRec() {
    return (App.rec != "") && !App.WinHeld()
}

; Idle RMB hold. $ so the replayed click does not start another hold.
#HotIf FhkIdle()
$RButton:: App.OnHold()
#HotIf

FhkRmbPass(*) {
    Click("Right")
}

; Emergency / remote test: force HUD regardless of hold
^+F9:: App.ForceHudHotkey()


; HUD: WASD / digits / tilde / Esc. No * so Win/Ctrl/Shift pass through.
#HotIf FhkHud()
SC011:: App.PickSlot("w")
SC01E:: App.PickSlot("a")
SC01F:: App.PickSlot("s")
SC020:: App.PickSlot("d")
SC010:: App.QToggle()
SC029:: {
    App.TildeToggle()
    KeyWait("SC029")
}
SC002:: App.OnDigit(1)
SC003:: App.OnDigit(2)
SC004:: App.OnDigit(3)
SC005:: App.OnDigit(4)
SC006:: App.OnDigit(5)
SC007:: App.OnDigit(6)
WheelUp:: App.OnMouseWheel(1)
WheelDown:: App.OnMouseWheel(-1)
Esc:: App.CloseHud()
RButton:: App.CloseHud()
~LButton:: App.ClickAway()
#HotIf

; Rec. Do not click through into Wallpaper Engine.
#HotIf FhkRecWp()
*LButton:: return
*LButton Up:: return
#HotIf
#HotIf FhkRec()
SC029:: {
    App.CancelRec()
    KeyWait("SC029")
}
Esc:: App.CancelRec()
~LButton Up:: App.OnRecClick()
^v:: App.OnPaste()
#HotIf
