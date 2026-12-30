#Requires AutoHotkey v2.0
;@Ahk2Exe-Base ..\v2\AutoHotkey64.exe
#NoTrayIcon
#SingleInstance Force
#Warn All, Off

; Relaunch under 64-bit AutoHotkey if started with the 32-bit interpreter
if (!A_IsCompiled && A_PtrSize != 8) {
    ahk64 := StrReplace(A_AhkPath, "AutoHotkey32.exe", "AutoHotkey64.exe")
    if (ahk64 != A_AhkPath && FileExist(ahk64)) {
        Run '"' ahk64 '" "' A_ScriptFullPath '"'
        ExitApp
    }
}

OnError (*) => -1
SetWinDelay -1

; Track taskbar state, lock states, and overlay GUIs
global TaskbarHidden := true
global AutoIdleEnabled := true
global AllWindowBarsHidden := true

; Hide taskbars on startup and keep them hidden if Windows restores them
HideTaskbars()
SetTimer EnforceTaskbarHidden, 250

global IsFrozen := false
global FreezeGui := ""

global IsBSOD := false
global BSODGui := ""
global BSODPercent := 0
global BSODTextCtrl := ""

global IsUpdating := false
global UpdateGui := ""
global UpdatePercent := 14
global UpdateTextCtrl := ""

global IsBlackout := false
global BlackoutGui := ""

global HelpGui := ""

global AltTabActive := false
global AltTabList := []
global AltTabIndex := 1

global HiddenChromeWindows := Map()
global BarExemptWindows := Map()
global CaptureHiddenWindows := Map()

; Hide title & window bars for all windows on startup
HideAllWindowBars()
SetTimer EnforceAllWindowBarsHidden, 500

; Ensure cursor is always restored if script exits or reloads
OnExit (*) => RestoreCursor()

; Check physical idle time every 5 seconds (180,000 ms = 3 minutes)
SetTimer CheckIdleFreeze, 5000

CheckIdleFreeze() {
    global AutoIdleEnabled, IsFrozen, IsBSOD, IsUpdating, IsBlackout
    if (AutoIdleEnabled && !IsFrozen && !IsBSOD && !IsUpdating && !IsBlackout && A_TimeIdlePhysical >= 180000) {
        ToggleFreeze(true)
    }
}

DismissAllOverlays() {
    global IsFrozen, IsBSOD, IsUpdating, IsBlackout
    if IsFrozen
        ToggleFreeze()
    if IsBSOD
        ToggleBSOD()
    if IsUpdating
        ToggleUpdate()
    if IsBlackout
        ToggleBlackout()
}

; ==========================================
; 1. Toggle Taskbar Visibility (Win + Alt + Z)
; ==========================================
#!z:: {
    global TaskbarHidden
    TaskbarHidden := !TaskbarHidden
    if TaskbarHidden {
        HideTaskbars()
        SetTimer EnforceTaskbarHidden, 250
    } else {
        SetTimer EnforceTaskbarHidden, 0
        ShowTaskbars()
    }
}

EnforceTaskbarHidden() {
    global TaskbarHidden
    if !TaskbarHidden
        return
    HideTaskbars()
}

HideTaskbars() {
    prev := DetectHiddenWindows(false)
    for cls in ["Shell_TrayWnd", "Shell_SecondaryTrayWnd"] {
        for hwnd in WinGetList("ahk_class " cls) {
            try WinHide(hwnd)
        }
    }
    DetectHiddenWindows(prev)
}

ShowTaskbars() {
    prev := DetectHiddenWindows(true)
    for cls in ["Shell_TrayWnd", "Shell_SecondaryTrayWnd"] {
        for hwnd in WinGetList("ahk_class " cls) {
            try WinShow(hwnd)
        }
    }
    DetectHiddenWindows(prev)
}

; ==========================================
; 2. Fake Screen Freeze & Hide Cursor (Win + Alt + Q)
; ==========================================
#!q::ToggleFreeze()

ToggleFreeze(forceFreeze := false) {
    global IsFrozen, FreezeGui
    if (!IsFrozen || forceFreeze) {
        if IsFrozen
            return
        DismissAllOverlays()
        IsFrozen := true
        hBmp := CaptureVirtualScreen()
        
        vx := SysGet(76), vy := SysGet(77)
        vw := SysGet(78), vh := SysGet(79)
        
        FreezeGui := Gui("+AlwaysOnTop -Caption +ToolWindow")
        FreezeGui.MarginX := 0
        FreezeGui.MarginY := 0
        FreezeGui.Add("Picture", "w" vw " h" vh, "HBITMAP:*" hBmp)
        FreezeGui.Show("x" vx " y" vy " w" vw " h" vh " NoActivate")
        WinActivate(FreezeGui.Hwnd)
        HideCursor()
    } else {
        IsFrozen := false
        RestoreCursor()
        if IsObject(FreezeGui) {
            FreezeGui.Destroy()
            FreezeGui := ""
        }
    }
}

; ==========================================
; 3. Toggle Auto Idle Freeze (Win + Alt + Shift + Q)
; ==========================================
#!+q::ToggleAutoIdle()

ToggleAutoIdle() {
    global AutoIdleEnabled
    AutoIdleEnabled := !AutoIdleEnabled
    SetTimer CheckIdleFreeze, AutoIdleEnabled ? 5000 : 0
}

; ==========================================
; 4. Screen Blackout Lock (Win + Alt + Shift + B)
; ==========================================
#!+b::ToggleBlackout()

ToggleBlackout() {
    global IsBlackout, BlackoutGui
    if !IsBlackout {
        DismissAllOverlays()
        IsBlackout := true
        
        vx := SysGet(76), vy := SysGet(77)
        vw := SysGet(78), vh := SysGet(79)
        
        BlackoutGui := Gui("+AlwaysOnTop -Caption +ToolWindow")
        BlackoutGui.BackColor := "000000"
        BlackoutGui.Show("x" vx " y" vy " w" vw " h" vh " NoActivate")
        WinActivate(BlackoutGui.Hwnd)
        HideCursor()
    } else {
        IsBlackout := false
        RestoreCursor()
        if IsObject(BlackoutGui) {
            BlackoutGui.Destroy()
            BlackoutGui := ""
        }
    }
}

; ==========================================
; 5. Fake Windows 10 BSOD (Win + Alt + B)
; ==========================================
#!b::ToggleBSOD()

ToggleBSOD() {
    global IsBSOD, BSODGui, BSODPercent, BSODTextCtrl
    if !IsBSOD {
        DismissAllOverlays()
        IsBSOD := true
        BSODPercent := 0
        
        vx := SysGet(76), vy := SysGet(77)
        vw := SysGet(78), vh := SysGet(79)
        
        BSODGui := Gui("+AlwaysOnTop -Caption +ToolWindow")
        BSODGui.BackColor := "0078D7"
        BSODGui.SetFont("cWhite", "Segoe UI Light")
        
        BSODGui.SetFont("s110")
        BSODGui.Add("Text", "x140 y110 BackgroundTrans", ":(")
        
        BSODGui.SetFont("s22")
        BSODGui.Add("Text", "x140 y310 w950 BackgroundTrans", "Your PC ran into a problem and needs to restart. We're just collecting some error info, and then we'll restart for you.")
        
        BSODTextCtrl := BSODGui.Add("Text", "x140 y435 w500 BackgroundTrans", "0% complete")
        
        BSODGui.SetFont("s11", "Segoe UI")
        BSODGui.Add("Text", "x140 y520 w750 BackgroundTrans", "For more information about this issue and possible fixes, visit https://www.windows.com/stopcode`n`nIf you call a support person, give them this info:`nStop code: CRITICAL_PROCESS_DIED")
        
        BSODGui.Show("x" vx " y" vy " w" vw " h" vh " NoActivate")
        WinActivate(BSODGui.Hwnd)
        HideCursor()
        SetTimer UpdateBSODProgress, 2500
    } else {
        IsBSOD := false
        SetTimer UpdateBSODProgress, 0
        RestoreCursor()
        if IsObject(BSODGui) {
            BSODGui.Destroy()
            BSODGui := ""
        }
    }
}

UpdateBSODProgress() {
    global IsBSOD, BSODPercent, BSODTextCtrl
    if !IsBSOD
        return
    if (BSODPercent < 99) {
        BSODPercent += Random(1, 6)
        if (BSODPercent > 99)
            BSODPercent := 99
        try BSODTextCtrl.Value := BSODPercent "% complete"
    }
}

; ==========================================
; 6. Fake Windows Update Screen (Win + Alt + U)
; ==========================================
#!u::ToggleUpdate()

ToggleUpdate() {
    global IsUpdating, UpdateGui, UpdatePercent, UpdateTextCtrl
    if !IsUpdating {
        DismissAllOverlays()
        IsUpdating := true
        UpdatePercent := Random(12, 23)
        
        vx := SysGet(76), vy := SysGet(77)
        vw := SysGet(78), vh := SysGet(79)
        
        UpdateGui := Gui("+AlwaysOnTop -Caption +ToolWindow")
        UpdateGui.BackColor := "006DAE"
        UpdateGui.SetFont("s20 cWhite", "Segoe UI Light")
        
        UpdateTextCtrl := UpdateGui.Add("Text", "x0 y" (vh // 2 - 40) " w" vw " Center BackgroundTrans", "Working on updates " UpdatePercent "% complete.`nDon't turn off your PC. This will take a while.")
        
        UpdateGui.SetFont("s13")
        UpdateGui.Add("Text", "x0 y" (vh - 90) " w" vw " Center BackgroundTrans", "Your PC will restart several times")
        
        UpdateGui.Show("x" vx " y" vy " w" vw " h" vh " NoActivate")
        WinActivate(UpdateGui.Hwnd)
        HideCursor()
        SetTimer UpdateProgressTick, 4000
    } else {
        IsUpdating := false
        SetTimer UpdateProgressTick, 0
        RestoreCursor()
        if IsObject(UpdateGui) {
            UpdateGui.Destroy()
            UpdateGui := ""
        }
    }
}

UpdateProgressTick() {
    global IsUpdating, UpdatePercent, UpdateTextCtrl
    if !IsUpdating
        return
    if (UpdatePercent < 99) {
        UpdatePercent += Random(1, 3)
        if (UpdatePercent > 99)
            UpdatePercent := 99
        try UpdateTextCtrl.Value := "Working on updates " UpdatePercent "% complete.`nDon't turn off your PC. This will take a while."
    }
}

; ==========================================
; 7. Active Window Opacity (Win + Alt + Up / Down)
; ==========================================
#!Up::AdjustOpacity(20)
#!Down::AdjustOpacity(-20)

AdjustOpacity(delta) {
    hwnd := WinExist("A")
    if !hwnd
        return
    current := WinGetTransparent(hwnd)
    if (current = "")
        current := 255
    
    newAlpha := current + delta
    if (newAlpha >= 255) {
        WinSetTransparent "Off", hwnd
    } else {
        if (newAlpha < 40)
            newAlpha := 40
        WinSetTransparent newAlpha, hwnd
    }
}

; ==========================================
; 8. Grid-Based Accelerating Window Move & Resize
;    Move:   Win + Alt + H / J / K / L
;    Resize: Win + Alt + Shift + H / J / K / L
; ==========================================
#!h::AccelerateWindow("move", -1,  0, "h")
#!j::AccelerateWindow("move",  0,  1, "j")
#!k::AccelerateWindow("move",  0, -1, "k")
#!l::AccelerateWindow("move",  1,  0, "l")

#!+h::AccelerateWindow("resize", -1,  0, "h")
#!+j::AccelerateWindow("resize",  0,  1, "j")
#!+k::AccelerateWindow("resize",  0, -1, "k")
#!+l::AccelerateWindow("resize",  1,  0, "l")

SnapGrid(val, dir, grid, cells) {
    if (dir > 0)
        return (Floor(val / grid) + cells) * grid
    if (dir < 0)
        return (Ceil(val / grid) - cells) * grid
    return val
}

AccelerateWindow(mode, dirX, dirY, triggerKey) {
    static grid := 20
    hwnd := WinExist("A")
    if !hwnd
        return
    if (WinGetMinMax(hwnd) = 1)
        WinRestore hwnd
        
    startTime := A_TickCount
    while GetKeyState(triggerKey, "P") {
        elapsed := A_TickCount - startTime
        cells := Min(5, 1 + (elapsed // 220))
        delay := Max(30, 85 - (elapsed // 15))
        
        WinGetPos &wx, &wy, &ww, &wh, hwnd
        if (mode = "move") {
            newX := SnapGrid(wx, dirX, grid, cells)
            newY := SnapGrid(wy, dirY, grid, cells)
            WinMove newX, newY,,, hwnd
        } else {
            newW := (dirX != 0) ? Max(160, SnapGrid(ww, dirX, grid, cells)) : ww
            newH := (dirY != 0) ? Max(100, SnapGrid(wh, dirY, grid, cells)) : wh
            WinMove ,, newW, newH, hwnd
        }
        Sleep delay
    }
}

; ==========================================
; 9. Hotkey Cheat-Sheet Overlay (Win + Alt + /)
; ==========================================
#!/::ToggleHelpGui()

ToggleHelpGui() {
    global HelpGui, AutoIdleEnabled, AllWindowBarsHidden
    if IsObject(HelpGui) {
        HelpGui.Destroy()
        HelpGui := ""
        return
    }
    
    HelpGui := Gui("+AlwaysOnTop -Caption +Border +ToolWindow")
    HelpGui.BackColor := "000000"
    HelpGui.MarginX := 24
    HelpGui.MarginY := 20
    
    HelpGui.SetFont("s13 Bold cFF0000", "Segoe UI")
    HelpGui.Add("Text", "w460", "Active AutoHotkey Shortcuts")
    
    HelpGui.SetFont("s10 Norm cFF0000", "Consolas")
    idleStatus := AutoIdleEnabled ? "ON" : "OFF"
    allBarsStatus := AllWindowBarsHidden ? "ON" : "OFF"
    keybinds := (
        "Win + Alt + Z           Toggle Taskbar Visibility`n"
        "Win + Alt + Q           Fake Screen Freeze (3m Idle Auto)`n"
        "Win + Alt + Shift + Q   Toggle Auto Idle Freeze [" idleStatus "]`n"
        "Win + Alt + B           Fake Windows 10 BSOD`n"
        "Win + Alt + Shift + B   True Blackout Lock`n"
        "Win + Alt + U           Fake Windows Update Screen`n"
        "Win + Alt + Up / Down   Adjust Window Opacity`n"
        "Win + Alt + H/J/K/L     Move Active Window (Grid Accel)`n"
        "Win + Alt + Shift+HJKL  Resize Active Window (Grid Accel)`n"
        "Win + Alt + R           Rename Active Window`n"
        "Win + Alt + ``           Toggle Title & Window Bar`n"
        "Win + Alt + Shift + ``   Toggle All Window Bars [" allBarsStatus "]`n"
        "Win + Alt + '           Toggle Capture-Hide (Red Bar)`n"
        "Win + Alt + /           Toggle This Cheat Sheet"
    )
    HelpGui.Add("Text", "y+14 w460", keybinds)
    
    HelpGui.SetFont("s9 Italic cA6ADC8", "Segoe UI")
    HelpGui.Add("Text", "y+14 w460", "Press Win + Alt + / again to close")
    
    HelpGui.Show("Center")
}

; ==========================================
; 10. UI-Less Alt+Tab Window Switcher (Active on Startup)
; ==========================================
!Tab::AltTabSwitch(1)
!+Tab::AltTabSwitch(-1)
~*LAlt Up::EndAltTab()
~*RAlt Up::EndAltTab()

EndAltTab() {
    global AltTabActive, AltTabList
    AltTabActive := false
    AltTabList := []
}

AltTabSwitch(dir) {
    global AltTabActive, AltTabList, AltTabIndex
    if !AltTabActive {
        AltTabList := GetAltTabWindows()
        if (AltTabList.Length = 0)
            return
        activeHwnd := WinExist("A")
        AltTabIndex := 0
        for idx, hwnd in AltTabList {
            if (hwnd = activeHwnd) {
                AltTabIndex := idx
                break
            }
        }
        if (AltTabIndex = 0)
            AltTabIndex := (dir > 0) ? 0 : 1
        AltTabActive := true
    }
    if (AltTabList.Length = 0)
        return
        
    AltTabIndex += dir
    if (AltTabIndex > AltTabList.Length)
        AltTabIndex := 1
    else if (AltTabIndex < 1)
        AltTabIndex := AltTabList.Length
        
    target := AltTabList[AltTabIndex]
    if WinExist(target)
        try WinActivate(target)
}

GetAltTabWindows() {
    result := []
    for hwnd in WinGetList() {
        try {
            if (WinGetTitle(hwnd) = "")
                continue
            cls := WinGetClass(hwnd)
            if (cls = "Progman" || cls = "WorkerW" || cls = "Shell_TrayWnd" || cls = "Shell_SecondaryTrayWnd" || cls = "Windows.UI.Core.CoreWindow")
                continue
            cloaked := 0
            DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 14, "UInt*", &cloaked, "UInt", 4)
            if (cloaked != 0)
                continue
            exStyle := WinGetExStyle(hwnd)
            if ((exStyle & 0x80) && !(exStyle & 0x40000))
                continue
            hwndWalk := DllCall("GetAncestor", "Ptr", hwnd, "UInt", 3, "Ptr")
            loop {
                hwndTry := DllCall("GetLastActivePopup", "Ptr", hwndWalk, "Ptr")
                if (hwndTry = hwndWalk || DllCall("IsWindowVisible", "Ptr", hwndTry))
                    break
                hwndWalk := hwndTry
            }
            if (hwndTry != hwnd)
                continue
            result.Push(hwnd)
        }
    }
    return result
}

; ==========================================
; 11. UI-Less Volume Control (Active on Startup)
; ==========================================
*Volume_Up:: {
    try SoundSetMute(false)
    try SoundSetVolume("+2")
}
*Volume_Down:: {
    try SoundSetMute(false)
    try SoundSetVolume("-2")
}
*Volume_Mute:: {
    try SoundSetMute(-1)
}

; ==========================================
; 12. Rename Active Window (Win + Alt + R)
; ==========================================
#!r::RenameActiveWindow()

RenameActiveWindow() {
    hwnd := WinExist("A")
    if !hwnd
        return
    currentTitle := ""
    try currentTitle := WinGetTitle(hwnd)
    ib := InputBox("Enter new window title:", "Rename Window", "w360 h105", currentTitle)
    if (ib.Result = "OK" && WinExist(hwnd)) {
        try WinSetTitle(ib.Value, hwnd)
        try WinActivate(hwnd)
    }
}

; ==========================================
; 13. Toggle Title Bar & Window Bar (Win + Alt + ` / Win + Alt + Shift + `)
; ==========================================
#!`::ToggleWindowBars()
#!+`::ToggleAllWindowBars()

HideWindowBar(hwnd) {
    global HiddenChromeWindows
    if (!hwnd || HiddenChromeWindows.Has(hwnd))
        return
    try {
        origStyle := WinGetStyle(hwnd)
        hMenu := DllCall("GetMenu", "Ptr", hwnd, "Ptr")
        if (!(origStyle & 0xC40000) && !hMenu)
            return
        HiddenChromeWindows[hwnd] := {style: origStyle, hMenu: hMenu}
        WinSetStyle("-0xC40000", hwnd)
        if hMenu
            DllCall("SetMenu", "Ptr", hwnd, "Ptr", 0)
        DllCall("SetWindowPos", "Ptr", hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0027)
    }
}

RestoreWindowBar(hwnd) {
    global HiddenChromeWindows
    if !HiddenChromeWindows.Has(hwnd)
        return
    saved := HiddenChromeWindows[hwnd]
    if WinExist(hwnd) {
        try WinSetStyle(saved.style, hwnd)
        if saved.hMenu
            DllCall("SetMenu", "Ptr", hwnd, "Ptr", saved.hMenu)
        DllCall("SetWindowPos", "Ptr", hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0027)
    }
    HiddenChromeWindows.Delete(hwnd)
}

ToggleWindowBars() {
    global HiddenChromeWindows, BarExemptWindows, AllWindowBarsHidden
    hwnd := WinExist("A")
    if !hwnd
        return

    if HiddenChromeWindows.Has(hwnd) {
        RestoreWindowBar(hwnd)
        if AllWindowBarsHidden
            BarExemptWindows[hwnd] := true
    } else {
        if BarExemptWindows.Has(hwnd)
            BarExemptWindows.Delete(hwnd)
        HideWindowBar(hwnd)
    }
}

ToggleAllWindowBars() {
    global AllWindowBarsHidden, BarExemptWindows
    AllWindowBarsHidden := !AllWindowBarsHidden
    BarExemptWindows.Clear()
    if AllWindowBarsHidden {
        HideAllWindowBars()
        SetTimer EnforceAllWindowBarsHidden, 500
    } else {
        SetTimer EnforceAllWindowBarsHidden, 0
        ShowAllWindowBars()
    }
}

EnforceAllWindowBarsHidden() {
    global AllWindowBarsHidden
    if !AllWindowBarsHidden
        return
    HideAllWindowBars()
}

IsEligibleBarWindow(hwnd) {
    static selfPid := DllCall("GetCurrentProcessId", "UInt")
    try {
        if !DllCall("IsWindowVisible", "Ptr", hwnd)
            return false
        if (WinGetPID(hwnd) = selfPid)
            return false
        cls := WinGetClass(hwnd)
        if (cls = "Progman" || cls = "WorkerW" || cls = "Shell_TrayWnd" || cls = "Shell_SecondaryTrayWnd" || cls = "Windows.UI.Core.CoreWindow")
            return false
        cloaked := 0
        DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 14, "UInt*", &cloaked, "UInt", 4)
        if (cloaked != 0)
            return false
        return true
    }
    return false
}

HideAllWindowBars() {
    global HiddenChromeWindows, BarExemptWindows
    for hwnd in WinGetList() {
        if (HiddenChromeWindows.Has(hwnd) || BarExemptWindows.Has(hwnd))
            continue
        if IsEligibleBarWindow(hwnd)
            HideWindowBar(hwnd)
    }
    dead := []
    for hwnd in HiddenChromeWindows {
        if !WinExist(hwnd)
            dead.Push(hwnd)
    }
    for hwnd in dead
        HiddenChromeWindows.Delete(hwnd)
    deadExempt := []
    for hwnd in BarExemptWindows {
        if !WinExist(hwnd)
            deadExempt.Push(hwnd)
    }
    for hwnd in deadExempt
        BarExemptWindows.Delete(hwnd)
}

ShowAllWindowBars() {
    global HiddenChromeWindows
    hwnds := []
    for hwnd in HiddenChromeWindows
        hwnds.Push(hwnd)
    for hwnd in hwnds
        RestoreWindowBar(hwnd)
}

; ==========================================
; 14. Exclude Window From Screen Recording & Red Bar (Win + Alt + ')
; ==========================================
#!'::ToggleCaptureHide()

ToggleCaptureHide() {
    global CaptureHiddenWindows
    hwnd := WinExist("A")
    if !hwnd
        return

    if CaptureHiddenWindows.Has(hwnd) {
        entry := CaptureHiddenWindows[hwnd]
        SetRemoteWindowDisplayAffinity(hwnd, 0x00000000) ; WDA_NONE
        if entry.nativeBar {
            defaultColor := 0xFFFFFFFF ; DWMWA_COLOR_DEFAULT
            DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 35, "UInt*", defaultColor, "UInt", 4)
            DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 34, "UInt*", defaultColor, "UInt", 4)
        }
        if IsObject(entry.barGui)
            try entry.barGui.Destroy()
        CaptureHiddenWindows.Delete(hwnd)
        if (CaptureHiddenWindows.Count = 0)
            SetTimer UpdateCaptureBars, 0
    } else {
        if !SetRemoteWindowDisplayAffinity(hwnd, 0x00000011) ; WDA_EXCLUDEFROMCAPTURE
            return

        ; Try native Windows 11 red title bar & border first (COLORREF 0x000000FF = Red)
        redColor := 0x000000FF
        hr := DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 35, "UInt*", redColor, "UInt", 4, "Int")
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 34, "UInt*", redColor, "UInt", 4, "Int")

        barGui := ""
        nativeBar := (hr = 0)
        if !nativeBar {
            ; Windows 10 fallback: click-through translucent red bar tracking the window's title bar
            barGui := Gui("-Caption +ToolWindow +E0x20")
            barGui.BackColor := "FF0000"
            barGui.Show("x-32000 y-32000 w100 h30 NoActivate")
            try WinSetTransparent(160, barGui.Hwnd)
            DllCall("SetWindowDisplayAffinity", "Ptr", barGui.Hwnd, "UInt", 0x00000011)
        }

        CaptureHiddenWindows[hwnd] := {nativeBar: nativeBar, barGui: barGui, lastRect: ""}
        if !nativeBar {
            UpdateCaptureBars()
            SetTimer UpdateCaptureBars, 50
        }
    }
}

UpdateCaptureBars() {
    global CaptureHiddenWindows
    toRemove := []
    barH := SysGet(4) + 8 ; SM_CYCAPTION + frame padding

    for hwnd, entry in CaptureHiddenWindows {
        if !WinExist(hwnd) {
            if IsObject(entry.barGui)
                try entry.barGui.Destroy()
            toRemove.Push(hwnd)
            continue
        }
        if !IsObject(entry.barGui)
            continue

        if (WinGetMinMax(hwnd) = -1 || !DllCall("IsWindowVisible", "Ptr", hwnd)) {
            entry.barGui.Hide()
            entry.lastRect := "hidden"
            continue
        }

        rect := Buffer(16, 0)
        if (DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 9, "Ptr", rect.Ptr, "UInt", 16, "Int") = 0) {
            wx := NumGet(rect, 0, "Int")
            wy := NumGet(rect, 4, "Int")
            ww := NumGet(rect, 8, "Int") - wx
            wh := NumGet(rect, 12, "Int") - wy
        } else {
            WinGetPos &wx, &wy, &ww, &wh, hwnd
        }

        if (ww <= 0 || wh <= 0)
            continue

        h := Min(barH, wh)
        if (entry.lastRect = "hidden")
            entry.barGui.Show("NoActivate")

        hwndPrev := DllCall("GetWindow", "Ptr", hwnd, "UInt", 3, "Ptr") ; GW_HWNDPREV
        flags := 0x0010 ; SWP_NOACTIVATE
        if (hwndPrev = entry.barGui.Hwnd) {
            insertAfter := 0
            flags |= 0x0004 ; SWP_NOZORDER
        } else if (hwndPrev = 0) {
            insertAfter := (WinGetExStyle(hwnd) & 0x8) ? -1 : 0
        } else {
            insertAfter := hwndPrev
        }

        rectKey := wx "," wy "," ww "," h
        if (entry.lastRect != rectKey || !(flags & 0x0004)) {
            DllCall("SetWindowPos", "Ptr", entry.barGui.Hwnd, "Ptr", insertAfter, "Int", wx, "Int", wy, "Int", ww, "Int", h, "UInt", flags)
            entry.lastRect := rectKey
        }
    }

    for hwnd in toRemove
        CaptureHiddenWindows.Delete(hwnd)
    if (CaptureHiddenWindows.Count = 0)
        SetTimer UpdateCaptureBars, 0
}

SetRemoteWindowDisplayAffinity(hwnd, affinity) {
    if (A_PtrSize != 8)
        return false
    pid := WinGetPID(hwnd)
    if !pid
        return false
    if (pid = DllCall("GetCurrentProcessId", "UInt"))
        return DllCall("SetWindowDisplayAffinity", "Ptr", hwnd, "UInt", affinity, "Int") != 0

    hProc := DllCall("OpenProcess", "UInt", 0x043A, "Int", 0, "UInt", pid, "Ptr")
    if !hProc
        return false

    isWow64 := 0
    DllCall("IsWow64Process", "Ptr", hProc, "Int*", &isWow64)
    if isWow64 {
        DllCall("CloseHandle", "Ptr", hProc)
        return false
    }

    hUser32 := DllCall("GetModuleHandle", "Str", "user32.dll", "Ptr")
    pFunc := DllCall("GetProcAddress", "Ptr", hUser32, "AStr", "SetWindowDisplayAffinity", "Ptr")
    if !pFunc {
        DllCall("CloseHandle", "Ptr", hProc)
        return false
    }

    ; x64 stub: sub rsp, 0x28; mov rcx, hwnd; mov edx, affinity; mov rax, pFunc; call rax; add rsp, 0x28; ret
    stub := Buffer(36, 0)
    NumPut("UInt", 0x28EC8348, stub, 0)
    NumPut("UShort", 0xB948, stub, 4)
    NumPut("Ptr", hwnd, stub, 6)
    NumPut("UChar", 0xBA, stub, 14)
    NumPut("UInt", affinity, stub, 15)
    NumPut("UShort", 0xB848, stub, 19)
    NumPut("Ptr", pFunc, stub, 21)
    NumPut("UShort", 0xD0FF, stub, 29)
    NumPut("UInt", 0x28C48348, stub, 31)
    NumPut("UChar", 0xC3, stub, 35)

    remoteMem := DllCall("VirtualAllocEx", "Ptr", hProc, "Ptr", 0, "UPtr", 64, "UInt", 0x3000, "UInt", 0x40, "Ptr")
    if !remoteMem {
        DllCall("CloseHandle", "Ptr", hProc)
        return false
    }

    ok := false
    if DllCall("WriteProcessMemory", "Ptr", hProc, "Ptr", remoteMem, "Ptr", stub.Ptr, "UPtr", stub.Size, "Ptr", 0, "Int") {
        hThread := DllCall("CreateRemoteThread", "Ptr", hProc, "Ptr", 0, "UPtr", 0, "Ptr", remoteMem, "Ptr", 0, "UInt", 0, "Ptr", 0, "Ptr")
        if hThread {
            DllCall("WaitForSingleObject", "Ptr", hThread, "UInt", 3000)
            exitCode := 0
            DllCall("GetExitCodeThread", "Ptr", hThread, "UInt*", &exitCode)
            ok := (exitCode != 0)
            DllCall("CloseHandle", "Ptr", hThread)
        }
    }

    DllCall("VirtualFreeEx", "Ptr", hProc, "Ptr", remoteMem, "UPtr", 0, "UInt", 0x8000)
    DllCall("CloseHandle", "Ptr", hProc)
    return ok
}

; ==========================================
; Input Blocker While Any Lock Overlay Is Active
; ==========================================
#HotIf (IsFrozen || IsBSOD || IsUpdating || IsBlackout)
LButton::return
RButton::return
MButton::return
WheelUp::return
WheelDown::return
!Tab::return
!+Tab::return
!F4::return
#d::return
#e::return
#r::return
#Tab::return
Esc::return
Space::return
Enter::return
*Backspace::return
*Delete::return
*a::return
*b::return
*c::return
*d::return
*e::return
*f::return
*g::return
*h::return
*i::return
*j::return
*k::return
*l::return
*m::return
*n::return
*o::return
*p::return
*q::return
*r::return
*s::return
*t::return
*u::return
*v::return
*w::return
*x::return
*y::return
*z::return
#HotIf

; ==========================================
; Helper Functions (Screen Capture & Cursor)
; ==========================================
CaptureVirtualScreen() {
    vx := SysGet(76), vy := SysGet(77)
    vw := SysGet(78), vh := SysGet(79)
    hdcScreen := DllCall("GetDC", "Ptr", 0, "Ptr")
    hdcMem := DllCall("CreateCompatibleDC", "Ptr", hdcScreen, "Ptr")
    hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdcScreen, "Int", vw, "Int", vh, "Ptr")
    obm := DllCall("SelectObject", "Ptr", hdcMem, "Ptr", hbm, "Ptr")
    DllCall("BitBlt", "Ptr", hdcMem, "Int", 0, "Int", 0, "Int", vw, "Int", vh, "Ptr", hdcScreen, "Int", vx, "Int", vy, "UInt", 0x40CC0020)
    DllCall("SelectObject", "Ptr", hdcMem, "Ptr", obm)
    DllCall("DeleteDC", "Ptr", hdcMem)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdcScreen)
    return hbm
}

HideCursor() {
    static SystemCursors := [32512, 32513, 32514, 32515, 32516, 32640, 32641, 32642, 32643, 32644, 32645, 32646, 32648, 32649, 32650]
    andMask := Buffer(128, 0xFF)
    xorMask := Buffer(128, 0x00)
    for id in SystemCursors {
        hCursor := DllCall("CreateCursor", "Ptr", 0, "Int", 0, "Int", 0, "Int", 32, "Int", 32, "Ptr", andMask, "Ptr", xorMask, "Ptr")
        DllCall("SetSystemCursor", "Ptr", hCursor, "UInt", id)
    }
}

RestoreCursor() {
    DllCall("SystemParametersInfo", "UInt", 0x0057, "UInt", 0, "Ptr", 0, "UInt", 0)
}
