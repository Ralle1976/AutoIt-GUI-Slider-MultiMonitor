#include-once
#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include <StaticConstants.au3>
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "DpiAwareness.au3"

; ==========================================
; Hauptfenster
; ==========================================
; Baut das Hauptfenster des Sliders: Titel, Monitor-Info, die fuenf Tasten
; und die Statuszeile. Die Maesse stehen in Einheiten von 100 %
; Anzeigeskalierung und wachsen mit der Anzeigeskalierung des Prozesses
; (_ScaleGui in DpiAwareness.au3) - so wie eine Schrift in Punkt. Die
; Ereignisse rufen die Funktionen in GUIControl.au3.

; Erstellt das Haupt-GUI
Func _CreateMainGUI()
    ; GUI erstellen
    $g_hMainGUI = GUICreate("Multi-Monitor Slider", _ScaleGui($g_iGUIWidth), _ScaleGui($g_iGUIHeight), -1, -1, _
                            BitOR($WS_POPUP, $WS_BORDER), BitOR($WS_EX_TOOLWINDOW, $WS_EX_TOPMOST))

    If Not IsHWnd($g_hMainGUI) Then
        MsgBox(16, "Fehler", "GUI konnte nicht erstellt werden!")
        Return False
    EndIf

    ; GUI-Hintergrund
    GUISetBkColor(0x2B2B2B, $g_hMainGUI)

    ; Titel-Label
    Local $lblTitle = GUICtrlCreateLabel("Multi-Monitor Slider", _ScaleGui(10), _ScaleGui(10), _
                                         _ScaleGui($g_iGUIWidth - 20), _ScaleGui(30), $SS_CENTER)
    GUICtrlSetFont($lblTitle, 16, 800, 0, "Arial")
    GUICtrlSetColor($lblTitle, 0xFFFFFF)

    ; Monitor-Info Label
    Local $lblMonitorInfo = GUICtrlCreateLabel("Monitor: " & $g_iCurrentScreenNumber, _ScaleGui(10), _ScaleGui(50), _
                                               _ScaleGui($g_iGUIWidth - 20), _ScaleGui(20), $SS_CENTER)
    GUICtrlSetFont($lblMonitorInfo, 10, 400, 0, "Arial")
    GUICtrlSetColor($lblMonitorInfo, 0xAAAAAA)

    ; Kontroll-Buttons
    Local $btnLeft = GUICtrlCreateButton("◄", _ScaleGui(10), _ScaleGui(80), _ScaleGui(60), _ScaleGui(40))
    Local $btnRight = GUICtrlCreateButton("►", _ScaleGui($g_iGUIWidth - 70), _ScaleGui(80), _ScaleGui(60), _ScaleGui(40))
    Local $btnUp = GUICtrlCreateButton("▲", _ScaleGui(($g_iGUIWidth - 60) / 2), _ScaleGui(80), _ScaleGui(60), _ScaleGui(40))
    Local $btnDown = GUICtrlCreateButton("▼", _ScaleGui(($g_iGUIWidth - 60) / 2), _ScaleGui(130), _ScaleGui(60), _ScaleGui(40))

    ; Center Button
    Local $btnCenter = GUICtrlCreateButton("Center", _ScaleGui(($g_iGUIWidth - 100) / 2), _ScaleGui(190), _
                                           _ScaleGui(100), _ScaleGui(30))

    ; Status-Label
    Local $lblStatus = GUICtrlCreateLabel("Bereit", _ScaleGui(10), _ScaleGui($g_iGUIHeight - 30), _
                                          _ScaleGui($g_iGUIWidth - 20), _ScaleGui(20), $SS_CENTER)
    GUICtrlSetFont($lblStatus, 9, 400, 0, "Arial")
    GUICtrlSetColor($lblStatus, 0x00FF00)

    ; Speichere Control-IDs global für späteren Zugriff
    $g_idLblMonitorInfo = $lblMonitorInfo
    $g_idLblStatus = $lblStatus
    $g_idBtnLeft = $btnLeft
    $g_idBtnRight = $btnRight
    $g_idBtnUp = $btnUp
    $g_idBtnDown = $btnDown
    $g_idBtnCenter = $btnCenter

    ; Event-Handler registrieren
    GUISetOnEvent($GUI_EVENT_CLOSE, "_OnClose", $g_hMainGUI)
    GUISetOnEvent($GUI_EVENT_PRIMARYDOWN, "_OnPrimaryDown", $g_hMainGUI)

    ; Button Events
    GUICtrlSetOnEvent($btnLeft, "_OnButtonLeft")
    GUICtrlSetOnEvent($btnRight, "_OnButtonRight")
    GUICtrlSetOnEvent($btnUp, "_OnButtonUp")
    GUICtrlSetOnEvent($btnDown, "_OnButtonDown")
    GUICtrlSetOnEvent($btnCenter, "_OnButtonCenter")

    Return True
EndFunc
