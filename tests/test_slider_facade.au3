#cs ----------------------------------------------------------------------------
 Test: public slider API of the UDF (SliderSystem.au3)

 Includes the UDF the way a host does and drives a real window through
 the documented _SliderSystem_* functions: init, modes, slides in all four
 directions, slide in, re-init, busy state, auto-slide, visualizer, config
 dialog and cleanup - including the @error codes of rejected calls.

 Exit code 1 and an [ERROR] line when a check fails.
#ce ----------------------------------------------------------------------------

#include "../SliderSystem.au3"
#include "assert.au3"

; Checks a facade call: True with @error 0, otherwise False with the
; expected @error code.
Func _TCheckResult($bResult, $iError, $iExpectedError, $sName)
    Local $bOk = ($iError = $iExpectedError)
    If $iExpectedError = 0 Then
        $bOk = $bOk And ($bResult = True)
    Else
        $bOk = $bOk And ($bResult = False)
    EndIf
    Return _TCheck($bOk, $sName & " (@error " & $iError & ", expected " & $iExpectedError & ")")
EndFunc

; Calls the public slide function of a direction.
Func _SlideBySide($sSide)
    Local $bResult = False
    Switch $sSide
        Case $POS_LEFT
            $bResult = _SliderSystem_SlideLeft()
        Case $POS_RIGHT
            $bResult = _SliderSystem_SlideRight()
        Case $POS_TOP
            $bResult = _SliderSystem_SlideUp()
        Case $POS_BOTTOM
            $bResult = _SliderSystem_SlideDown()
    EndSwitch
    Return $bResult
EndFunc

; Closes the configuration dialog once it exists, as a user would. Until
; then the handler stays registered and tries again on the next tick.
Func _TestCloseConfig()
    Local $hConfig = WinGetHandle("Slider System Konfiguration")
    If @error Then Return

    AdlibUnregister("_TestCloseConfig")
    WinClose($hConfig)
EndFunc

; Calls before _SliderSystem_Init() are rejected with @error 1.
Func _TestBeforeInit()
    Local $bResult = _SliderSystem_Init(0)
    _TCheckResult($bResult, @error, 1, "init without a window handle")

    $bResult = _SliderSystem_SlideIn()
    _TCheckResult($bResult, @error, 1, "slide in before init")

    $bResult = _SliderSystem_SetMode("Direct")
    _TCheckResult($bResult, @error, 1, "set mode before init")
EndFunc

; SetMode takes the documented names only; a rejected name changes nothing.
Func _TestModes()
    Local $sMode = _SliderSystem_GetMode()
    _TCheck($sMode = "Standard", "get mode: Standard after init")

    Local $aModes[3] = ["Classic", "Direct", "Continuous"]
    Local $bResult
    For $i = 0 To 2
        $bResult = _SliderSystem_SetMode($aModes[$i])
        $sMode = _SliderSystem_GetMode()
        _TCheck($bResult = True And $sMode = $aModes[$i], "set mode: " & $aModes[$i])
    Next

    $bResult = _SliderSystem_SetMode("Nonsense")
    _TCheckResult($bResult, @error, 2, "set mode: an unknown name")
    $sMode = _SliderSystem_GetMode()
    _TCheck($sMode = "Continuous", "set mode: a rejected name leaves the mode unchanged")
EndFunc

; Direct mode ignores neighbouring monitors: every direction parks the
; window at that edge.
Func _TestDirections($hGUI, $iMonitor)
    _SliderSystem_SetMode("Direct")
    _TestDirection($hGUI, $iMonitor, $POS_LEFT)
    _TestDirection($hGUI, $iMonitor, $POS_RIGHT)
    _TestDirection($hGUI, $iMonitor, $POS_TOP)
    _TestDirection($hGUI, $iMonitor, $POS_BOTTOM)
EndFunc

; Slides out at one side and back in again.
Func _TestDirection($hGUI, $iMonitor, $sSide)
    _CenterOnMonitor($hGUI, $iMonitor)
    Local $aOrigin = WinGetPos($hGUI)

    Local $bResult = _SlideBySide($sSide)
    Local $aParked = WinGetPos($hGUI)
    Local $aTarget = _GetParkPosition($aOrigin[0], $aOrigin[1], $aOrigin[2], $aOrigin[3], $iMonitor, $sSide)
    _TCheck($bResult = True And _SliderSystem_IsSlideOut() = True And _
            _SliderSystem_GetSlidePosition() = $sSide, "slide " & $sSide & ": the window is parked")
    _TCheck(_TNear($aParked[0], $aParked[1], $aTarget[0], $aTarget[1], 2), "slide " & $sSide & ": the window stands on the park target")

    $bResult = _SliderSystem_SlideIn()
    Local $iError = @error
    Local $aBack = WinGetPos($hGUI)
    _TCheckResult($bResult, $iError, 0, "slide in from " & $sSide)
    _TCheck(_TNear($aBack[0], $aBack[1], $aOrigin[0], $aOrigin[1], 1), "slide in from " & $sSide & ": back to the position before")
    _TCheck(_SliderSystem_IsSlideOut() = False And _SliderSystem_GetSlidePosition() = $POS_CENTER, "slide in from " & $sSide & ": the state is in")
EndFunc

; Standard mode parks only at a free edge: the same direction again slides
; the window back in.
Func _TestStandardMode($hGUI, $iMonitor)
    Local $sSide = _GetAvailableSlideDirection($iMonitor)
    Local $bResult = _SliderSystem_SetMode("Standard")
    _TCheckResult($bResult, @error, 0, "set mode: Standard")

    _CenterOnMonitor($hGUI, $iMonitor)
    Local $aOrigin = WinGetPos($hGUI)
    $bResult = _SlideBySide($sSide)
    _TCheck($bResult = True And _SliderSystem_IsSlideOut() = True And _SliderSystem_GetSlidePosition() = $sSide, _
            "standard mode: parks at the free edge")
    $bResult = _SlideBySide($sSide)
    Local $aBack = WinGetPos($hGUI)
    _TCheck($bResult = True And _TNear($aBack[0], $aBack[1], $aOrigin[0], $aOrigin[1], 1), "standard mode: the same direction again slides in")
EndFunc

; A second _SliderSystem_Init() drops the park state of the previous window
; and works on the new one. Returns the handle of the second window.
Func _TestReInit($hGUI)
    Local $iMonitor = $g_iCurrentScreenNumber
    Local $sSide = _GetAvailableSlideDirection($iMonitor)
    _CenterOnMonitor($hGUI, $iMonitor)
    _SlideBySide($sSide)                               ; parked with the first window

    Local $hSecond = GUICreate("Slider System Facade Test 2", 300, 200)
    GUISetState(@SW_SHOW, $hSecond)
    Local $bResult = _SliderSystem_Init($hSecond)
    _TCheck($bResult = True And _SliderSystem_IsSlideOut() = False, "re-init: the park state of the previous window is dropped")
    $bResult = _SliderSystem_SlideIn()
    _TCheckResult($bResult, @error, 2, "re-init: slide in while the new window is not parked")

    GUIDelete($hGUI)
    Return $hSecond
EndFunc

; While an animation runs every slide request is rejected and changes nothing.
Func _TestBusy($hGUI, $iMonitor)
    Local $sSide = _GetAvailableSlideDirection($iMonitor)
    _CenterOnMonitor($hGUI, $iMonitor)
    _SlideBySide($sSide)                               ; parked (Standard mode)

    $g_bIsAnimating = True
    Local $bResult = _SliderSystem_SlideIn()
    _TCheckResult($bResult, @error, $ERR_ANIMATION_ACTIVE, "slide in during an animation")
    $bResult = _SliderSystem_SlideLeft()
    _TCheckResult($bResult, @error, $ERR_ANIMATION_ACTIVE, "slide left during an animation")
    $g_bIsAnimating = False
    _TCheck(_SliderSystem_IsSlideOut() = True, "busy: a rejected request leaves the window parked")

    $bResult = _SliderSystem_SlideIn()
    _TCheckResult($bResult, @error, 0, "slide in after the animation")
EndFunc

; An error of the slide itself reaches the caller through the facade and
; leaves the window parked.
Func _TestSlideInError($hGUI, $iMonitor)
    Local $sSide = _GetAvailableSlideDirection($iMonitor)
    _CenterOnMonitor($hGUI, $iMonitor)
    _SlideBySide($sSide)                               ; parked (Standard mode)

    Local $iSaved = $g_iCurrentScreenNumber
    $g_iCurrentScreenNumber = $g_aMonitors[0][0] + 1   ; no such monitor
    Local $bResult = _SliderSystem_SlideIn()
    Local $iError = @error
    $g_iCurrentScreenNumber = $iSaved
    _TCheckResult($bResult, $iError, $ERR_INVALID_MONITOR, "slide in: an invalid monitor number is reported")
    _TCheck(_SliderSystem_IsSlideOut() = True, "slide in: a failed slide leaves the window parked")
EndFunc

Func _TestAutoSlide()
    Local $bResult = _SliderSystem_EnableAutoSlideIn(True, 200)
    _TCheck($bResult = True And $g_bAutoSlideActive = True And $g_iAutoSlideDelayIn = 200 And _
            $g_iAutoSlideDelayOut = 700, "auto slide: enabled with delay 200")
    $bResult = _SliderSystem_EnableAutoSlideIn(False)
    _TCheck($bResult = True And $g_bAutoSlideActive = False, "auto slide: disabled")
EndFunc

Func _TestVisualizer()
    Local $bResult = _SliderSystem_EnableVisualizer(True)
    _TCheckResult($bResult, @error, 0, "visualizer: enabled")
    $bResult = _SliderSystem_UpdateVisualizer()
    _TCheck($bResult = True, "visualizer: an update while it is enabled returns True")

    $bResult = _SliderSystem_EnableVisualizer(False)
    _TCheckResult($bResult, @error, 0, "visualizer: disabled")
    $bResult = _SliderSystem_UpdateVisualizer()
    _TCheck($bResult = False, "visualizer: an update while it is disabled returns False")
EndFunc

; The configuration dialog runs its own message loop; it is closed from the
; Adlib handler. It must not re-detect the monitors on the way.
Func _TestConfigDialog()
    Local $sLayout = _GetMonitorLayoutFingerprint($g_aMonitors)
    Local $iMonitor = _SliderSystem_GetCurrentMonitor()

    AdlibRegister("_TestCloseConfig", 500)
    Local $bResult = _SliderSystem_ShowConfig()
    Local $iError = @error
    AdlibUnregister("_TestCloseConfig")
    _TCheckResult($bResult, $iError, 0, "config dialog: opened and closed")
    _TCheck(_GetMonitorLayoutFingerprint($g_aMonitors) = $sLayout And _SliderSystem_GetCurrentMonitor() = $iMonitor, _
            "config dialog: the monitor layout and the current monitor are unchanged")
EndFunc

Func _TestRefresh()
    Local $bResult = _SliderSystem_RefreshMonitors()
    _TCheck($bResult = False, "refresh monitors: an unchanged layout reports False")
    $bResult = _SliderSystem_RefreshMonitors()
    _TCheck($bResult = False, "refresh monitors: the unchanged layout is still reported as unchanged")
EndFunc

; After _SliderSystem_Cleanup() the facade is back in its initial state.
Func _TestCleanup($hGUI)
    _SliderSystem_Cleanup()
    _TCheck($g_hLogFile = -1, "cleanup: the facade closed the log it opened")

    Local $bResult = _SliderSystem_SetMode("Direct")
    _TCheckResult($bResult, @error, 1, "set mode after cleanup")
    $bResult = _SliderSystem_SlideLeft()
    _TCheckResult($bResult, @error, 1, "slide left after cleanup")
    $bResult = _SliderSystem_SlideIn()
    _TCheckResult($bResult, @error, 1, "slide in after cleanup")
    GUIDelete($hGUI)
EndFunc

ConsoleWrite("=== Test: slider facade ===" & @CRLF)

_TestBeforeInit()

; The facade opens the log itself: the file goes to the temp directory.
Local $sLogFile = @TempDir & "\gui-slider-facade-test.log"
$g_sLogFilePath = $sLogFile
Local $hGUI = GUICreate("Slider System Facade Test", 300, 200)
GUISetState(@SW_SHOW, $hGUI)
$g_iAnimationSpeed = 1     ; keep the test short - the animation takes both
$g_iSlideSteps = 4         ; values from the configuration

Local $bResult = _SliderSystem_Init($hGUI)
_TCheckResult($bResult, @error, 0, "init")
Local $iMonitor = _SliderSystem_GetCurrentMonitor()
_TCheck($iMonitor > 0 And $iMonitor <= $g_aMonitors[0][0], "init: the current monitor is a valid monitor number")

_TestModes()
_TestDirections($hGUI, $iMonitor)
_TestStandardMode($hGUI, $iMonitor)
$hGUI = _TestReInit($hGUI)
_TestBusy($hGUI, $iMonitor)
_TestSlideInError($hGUI, $iMonitor)
_TestAutoSlide()
_TestVisualizer()
_TestConfigDialog()
_TestRefresh()
_TestCleanup($hGUI)

FileDelete($sLogFile)
_TFinish()
