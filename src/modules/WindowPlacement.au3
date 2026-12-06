#include-once
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "MonitorDetection.au3"
#include "Logging.au3"

; ==========================================
; Window Placement Module
; ==========================================
; Bringt das Fenster auf einen Monitor. Hier und nicht in SliderLogic.au3,
; weil auch der Visualizer (Visualization.au3) einen Klick auf einen Monitor
; so umsetzt - und SliderLogic.au3 den Visualizer einbindet.

; Zentriert GUI auf einem bestimmten Monitor
Func _CenterOnMonitor($hWindow, $iMonitor = Default)
    If $iMonitor = Default Then $iMonitor = $g_iCurrentScreenNumber

    ; Stelle sicher, dass Monitor-Index gültig ist
    If $iMonitor < 1 Or $iMonitor > $g_aMonitors[0][0] Then
        _LogWarning("Ungültiger Monitor-Index in _CenterOnMonitor: " & $iMonitor)
        ; Fallback auf primären Monitor
        $iMonitor = _GetPrimaryMonitor()
        If $iMonitor < 1 Then $iMonitor = 1  ; Letzter Fallback
        _LogInfo("Verwende Monitor " & $iMonitor & " als Fallback")
    EndIf

    Local $aPos = WinGetPos($hWindow)
    If Not IsArray($aPos) Then Return False

    Local $iX = $g_aMonitors[$iMonitor][2] + ($g_aMonitors[$iMonitor][0] - $aPos[2]) / 2
    Local $iY = $g_aMonitors[$iMonitor][3] + ($g_aMonitors[$iMonitor][1] - $aPos[3]) / 2

    WinMove($hWindow, "", $iX, $iY)
    $g_iCurrentScreenNumber = $iMonitor
    $g_bWindowIsOut = False
    $g_bParkedPosValid = False
    $g_sWindowIsAt = $POS_CENTER

    ; WICHTIG: g_sSwitchSide wird NICHT geändert, damit die manuelle Slide-Richtung erhalten bleibt
    _LogDebug("CenterOnMonitor: g_sSwitchSide bleibt unverändert: '" & $g_sSwitchSide & "'")

    Return True
EndFunc
