#cs ----------------------------------------------------------------------------
 Windows of the app, measured in this process

 The main window and the configuration dialog of the app carry their sizes
 in units of 100 % display scaling and grow with _ScaleGui(); a font in
 points grows on its own. Both are built here by the functions of the app
 and measured while they belong to this process (control_text.au3): their
 texts have to fit at the display scaling of this machine.

 The configuration dialog runs a message loop of its own, so a timer
 measures it while it is open - and only when it belongs to this process: a
 dialog of the user's own copy of the app stays open.

 Used by capture_proof.au3 (live).
#ce ----------------------------------------------------------------------------

#include-once
#include "../SliderSystem.au3"
#include "../src/modules/MainWindow.au3"
#include "assert.au3"
#include "control_text.au3"
#include "proof_pixels.au3"

; Texts of the configuration dialog that do not fit; set by the timer
; function that measures the dialog while it is open
Global $g_iProofDialogMisfits = -1

; Measures the configuration dialog and closes it. The dialog runs a
; message loop of its own, so this runs from a timer - and only on a dialog
; of this process: a dialog of the user's own copy of the app stays open.
Func _ProofCloseConfig()
    Local $hConfig = 0
    Local $aList = WinList("Slider System Konfiguration")
    For $i = 1 To $aList[0][0]
        If WinGetProcess($aList[$i][1]) = @AutoItPID Then $hConfig = $aList[$i][1]
    Next
    If $hConfig = 0 Then Return

    AdlibUnregister("_ProofCloseConfig")
    Local $iTallest = 0
    $g_iProofDialogMisfits = _ControlTextsFit($hConfig, "config dialog", 8, $iTallest)
    ConsoleWrite("[info] config dialog: the tallest text is " & $iTallest & " pixel high" & @CRLF)
    WinClose($hConfig)
EndFunc

; The configuration dialog, opened and closed again: a GUI of its own with
; labels and buttons, whose texts have to fit at the display scaling of
; this machine.
Func _ProofConfigDialog()
    $g_iProofDialogMisfits = -1
    AdlibRegister("_ProofCloseConfig", 500)
    Local $bResult = _SliderSystem_ShowConfig()
    Local $iError = @error
    AdlibUnregister("_ProofCloseConfig")
    _TCheck($bResult = True And $iError = 0, "live: the config dialog opened and closed")
    _TCheck($g_iProofDialogMisfits = 0, "live: the texts of the config dialog fit their controls")
EndFunc

; The main window of the app, built by its own function, shown, measured
; and closed again. It is shown for the measurement: the texts are measured
; the way the user sees the window.
Func _ProofMainWindow()
    If Not _CreateMainGUI() Then
        Return _TCheck(False, "live: the main window opened")
    EndIf
    GUISetState(@SW_SHOW, $g_hMainGUI)
    Local $iTallest = 0
    Local $iMisfits = _ControlTextsFit($g_hMainGUI, "main window", 8, $iTallest)
    ConsoleWrite("[info] main window: the tallest text is " & $iTallest & " pixel high" & @CRLF)
    _TCheck($iMisfits = 0, "live: the texts of the main window fit their controls")
    GUIDelete($g_hMainGUI)
    $g_hMainGUI = 0
EndFunc

; The main window names a monitor the way the map does: by the number of
; the detection, the one the map draws on the monitor. Counted from the
; left instead, the window named another monitor than the map did - on a
; desk like this one, whose first monitor stands in the middle.
Func _ProofMonitorNumber()
    Local $aDesk = $g_aMonitors
    Local $iCount = $g_iMonitorCount
    Local $iCurrent = $g_iCurrentScreenNumber
    Local $sAt = $g_sWindowIsAt
    Local $bOut = $g_bWindowIsOut

    ; Monitor 1 in the middle, monitor 2 to its left, monitor 3 to its right
    Local $aFlat[12] = [1920, 1080, 1920, 0, 1920, 1080, 0, 0, 1920, 1080, 3840, 0]
    $g_aMonitors = _ProofDesk($aFlat)
    $g_iMonitorCount = 3
    $g_iCurrentScreenNumber = 1
    $g_sWindowIsAt = $POS_CENTER
    $g_bWindowIsOut = False

    Local $sLabel = ""
    If _CreateMainGUI() Then
        GUISetState(@SW_SHOW, $g_hMainGUI)
        _UpdateMonitorInfo()
        $sLabel = GUICtrlRead($g_idLblMonitorInfo)
        GUIDelete($g_hMainGUI)
        $g_hMainGUI = 0
    EndIf

    $g_aMonitors = $aDesk
    $g_iMonitorCount = $iCount
    $g_iCurrentScreenNumber = $iCurrent
    $g_sWindowIsAt = $sAt
    $g_bWindowIsOut = $bOut

    ConsoleWrite("[info] main window on monitor 1, the one in the middle of three: " & $sLabel & @CRLF)
    _TCheck($sLabel = "Monitor 1 | Position: " & $POS_CENTER, "live: the main window numbers the monitor as the map does")
EndFunc
