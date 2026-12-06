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
