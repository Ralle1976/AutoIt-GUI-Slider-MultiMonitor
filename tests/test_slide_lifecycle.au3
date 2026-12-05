#cs ----------------------------------------------------------------------------
 Test: park and slide-in lifecycle of a real window

 A slid-out ("parked") window keeps only its visible edge on the monitor.
 This script drives a real GUI through the lifecycle: park it, let the
 lost-window check of the main loop run, slide it back in to where it came
 from, and survive a layout refresh - minimized or not.

 Exit code 1 and an [ERROR] line when a check fails.
#ce ----------------------------------------------------------------------------

#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include "../src/includes/GlobalVars.au3"
#include "../src/includes/Constants.au3"
#include "../src/modules/MonitorDetection.au3"
#include "../src/modules/SliderLogic.au3"
#include "../src/modules/MonitorChange.au3"
#include "assert.au3"

; Centres the window on a monitor and parks it at a free edge.
Func _Park($hGUI, $iMonitor)
    _CenterOnMonitor($hGUI, $iMonitor)
    Local $sSide = _GetAvailableSlideDirection($iMonitor)
    _SlideWindow($hGUI, $iMonitor, $sSide, $ANIM_OUT)
    Return $sSide
EndFunc

; Slide-in target of a window that was moved while parked: the default
; position, 50 px inside the edge of the monitor.
Func _DefaultTarget($aPos, $iMonitor, $sSide)
    Local $aTarget[2] = [$aPos[0], $aPos[1]]
    Switch $sSide
        Case $POS_LEFT
            $aTarget[0] = $g_aMonitors[$iMonitor][2] + 50
        Case $POS_RIGHT
            $aTarget[0] = $g_aMonitors[$iMonitor][2] + $g_aMonitors[$iMonitor][0] - $aPos[2] - 50
        Case $POS_TOP
            $aTarget[1] = $g_aMonitors[$iMonitor][3] + 50
        Case $POS_BOTTOM
            $aTarget[1] = $g_aMonitors[$iMonitor][3] + $g_aMonitors[$iMonitor][1] - $aPos[3] - 50
    EndSwitch
    Return $aTarget
EndFunc

; Right of every monitor: a position no monitor covers.
Func _OutsideX()
    Local $iRight = $g_aMonitors[1][2] + $g_aMonitors[1][0]
    For $i = 2 To $g_aMonitors[0][0]
        If $g_aMonitors[$i][2] + $g_aMonitors[$i][0] > $iRight Then $iRight = $g_aMonitors[$i][2] + $g_aMonitors[$i][0]
    Next
    Return $iRight + 2000
EndFunc

; Slide out at a free edge and back in again.
Func _TestSlideOutIn($hGUI, $iMonitor)
    _CenterOnMonitor($hGUI, $iMonitor)
    Local $aOrigin = WinGetPos($hGUI)
    Local $sSide = _GetAvailableSlideDirection($iMonitor)

    Local $bOut = _SlideWindow($hGUI, $iMonitor, $sSide, $ANIM_OUT)
    Local $iErrorOut = @error
    Local $aParked = WinGetPos($hGUI)
    Local $aTarget = _GetParkPosition($aOrigin[0], $aOrigin[1], $aOrigin[2], $aOrigin[3], $iMonitor, $sSide)
    _TCheck($bOut = True And $iErrorOut = 0 And $g_bWindowIsOut = True And $g_sWindowIsAt = $sSide, "slide out: the window is parked")
    _TCheck(_TNear($aParked[0], $aParked[1], $aTarget[0], $aTarget[1], 2), "slide out: the window stands on the park target")

    Local $bIn = _ToggleSlide($hGUI)
    Local $iErrorIn = @error
    Local $aBack = WinGetPos($hGUI)
    _TCheck($bIn = True And $iErrorIn = 0 And $g_bWindowIsOut = False And $g_sWindowIsAt = $POS_CENTER, "slide in: the toggle brings a parked window back")
    _TCheck(_TNear($aBack[0], $aBack[1], $aOrigin[0], $aOrigin[1], 1), "slide in: back to the position before the slide-out")
EndFunc

; The lost-window check of the main loop (src/main.au3), run ten times
; while the window is parked.
Func _TestMainLoop($hGUI, $iMonitor)
    _Park($hGUI, $iMonitor)
    Local $aParked = WinGetPos($hGUI)

    Local $bLost = False
    Local $aPos
    For $i = 1 To 10
        If BitAND(WinGetState($hGUI), $WIN_STATE_MINIMIZED) = 0 Then
            $aPos = WinGetPos($hGUI)
            If IsArray($aPos) Then
                If _IsWindowOutOfBounds($aPos[0], $aPos[1], $aPos[2], $aPos[3]) Then
                    $bLost = True
                    _RecoverLostWindow($hGUI)
                EndIf
            EndIf
        EndIf
        Sleep(20)
    Next

    Local $aAfter = WinGetPos($hGUI)
    _TCheck(Not $bLost, "main loop: a parked window is not reported as lost")
    _TCheck(_TNear($aAfter[0], $aAfter[1], $aParked[0], $aParked[1], 0) And $g_bWindowIsOut = True, "main loop: a parked window stays where it is")
EndFunc

; A window that was dragged away from its park target while parked slides in
; to the default position instead of its old one.
Func _TestMovedWhileParked($hGUI, $iMonitor)
    Local $sSide = _Park($hGUI, $iMonitor)
    Local $aParked = WinGetPos($hGUI)
    WinMove($hGUI, "", $aParked[0] + 40, $aParked[1])
    Local $aMoved = WinGetPos($hGUI)

    Local $bIn = _ToggleSlide($hGUI)
    Local $aBack = WinGetPos($hGUI)
    Local $aExpected = _DefaultTarget($aMoved, $iMonitor, $sSide)
    _TCheck($bIn = True And $g_bWindowIsOut = False, "moved while parked: the window slides in")
    _TCheck(_TNear($aBack[0], $aBack[1], $aExpected[0], $aExpected[1], 1), "moved while parked: 50 px inside the edge instead of the old position")
EndFunc

; On an explicit request (hotkey, tray) a parked window is brought back.
Func _TestRecover($hGUI, $iMonitor)
    _Park($hGUI, $iMonitor)

    Local $bRecovered = _RecoverLostWindow($hGUI)
    Local $aCentered = WinGetPos($hGUI)
    Local $iCenterX = $g_aMonitors[$iMonitor][2] + ($g_aMonitors[$iMonitor][0] - $aCentered[2]) / 2
    Local $iCenterY = $g_aMonitors[$iMonitor][3] + ($g_aMonitors[$iMonitor][1] - $aCentered[3]) / 2
    _TCheck($bRecovered = True And $g_bWindowIsOut = False, "recover: a parked window is centred on request")
    _TCheck(_TNear($aCentered[0], $aCentered[1], $iCenterX, $iCenterY, 1), "recover: the window is centred")
EndFunc

; A layout refresh must leave a parked window parked - only a window that is
; really lost is centred.
Func _TestLayoutRefresh($hGUI, $iMonitor)
    _Park($hGUI, $iMonitor)
    Local $aParked = WinGetPos($hGUI)

    Local $bRefreshed = _RefreshMonitorLayout()
    Local $aAfter = WinGetPos($hGUI)
    _TCheck($bRefreshed = True, "layout refresh: ran")
    _TCheck(_TNear($aAfter[0], $aAfter[1], $aParked[0], $aParked[1], 0) And $g_bWindowIsOut = True, "layout refresh: a parked window stays parked")

    ; Really lost: the window stands right of every monitor.
    WinMove($hGUI, "", _OutsideX(), $aParked[1])
    $bRefreshed = _RefreshMonitorLayout()
    Local $aBack = WinGetPos($hGUI)
    Local $iCenterX = $g_aMonitors[$iMonitor][2] + ($g_aMonitors[$iMonitor][0] - $aBack[2]) / 2
    Local $iCenterY = $g_aMonitors[$iMonitor][3] + ($g_aMonitors[$iMonitor][1] - $aBack[3]) / 2
    _TCheck($bRefreshed = True And _TNear($aBack[0], $aBack[1], $iCenterX, $iCenterY, 1), "layout refresh: a lost window is centred")
EndFunc

; A minimized window reports -32000/-32000. The layout refresh must not
; treat that as "lost".
Func _TestMinimized($hGUI, $iMonitor)
    _CenterOnMonitor($hGUI, $iMonitor)
    Local $aNormal = WinGetPos($hGUI)
    GUISetState(@SW_MINIMIZE, $hGUI)

    If BitAND(WinGetState($hGUI), $WIN_STATE_MINIMIZED) = 0 Then
        ConsoleWrite("[SKIP] minimized window: this session does not minimize windows" & @CRLF)
        Return
    EndIf

    Local $aMinimized = WinGetPos($hGUI)
    _TCheck(_IsWindowOutOfBounds($aMinimized[0], $aMinimized[1], $aMinimized[2], $aMinimized[3]), "minimized window: its reported position is outside the desktop")

    _RefreshMonitorLayout()
    _TCheck(BitAND(WinGetState($hGUI), $WIN_STATE_MINIMIZED) <> 0, "minimized window: a layout refresh leaves it minimized")

    GUISetState(@SW_RESTORE, $hGUI)
    Local $aRestored = WinGetPos($hGUI)
    _TCheck(_TNear($aRestored[0], $aRestored[1], $aNormal[0], $aNormal[1], 2), "minimized window: restored at its position")
EndFunc

; Parked at a monitor seam the centre of the window lies on the neighbour, so
; the main loop may switch the current monitor before the slide-in. The
; slide-in must still return to the origin.
Func _TestSeam($hGUI, $iMonitor)
    Local $aSides[4] = [$POS_LEFT, $POS_RIGHT, $POS_TOP, $POS_BOTTOM]
    Local $sShared = ""
    Local $iNeighbour = 0
    For $i = 0 To 3
        $iNeighbour = _HasAdjacentMonitor($iMonitor, $aSides[$i])
        If $iNeighbour > 0 Then
            $sShared = $aSides[$i]
            ExitLoop
        EndIf
    Next
    If $sShared = "" Then
        ConsoleWrite("[SKIP] monitor seam: no neighbouring monitor" & @CRLF)
        Return
    EndIf

    _CenterOnMonitor($hGUI, $iMonitor)
    Local $aOrigin = WinGetPos($hGUI)
    _SlideWindow($hGUI, $iMonitor, $sShared, $ANIM_OUT)
    $g_iCurrentScreenNumber = $iNeighbour     ; as if the main loop had switched

    Local $bIn = _ToggleSlide($hGUI)
    Local $aBack = WinGetPos($hGUI)
    _TCheck($bIn = True And _TNear($aBack[0], $aBack[1], $aOrigin[0], $aOrigin[1], 1), "monitor seam: slide-in returns to the origin with the neighbour as current monitor")
EndFunc

ConsoleWrite("=== Test: park and slide-in lifecycle ===" & @CRLF)

Local $aMonitors = _GetMonitors()
If Not _IsUsableMonitorArray($aMonitors) Then
    ConsoleWrite("[ERROR] no usable monitors detected" & @CRLF)
    Exit 1
EndIf

Local $iMonitor = _GetPrimaryMonitor()
Local $hGUI = GUICreate("Slide Lifecycle Test", 300, 200)
GUISetState(@SW_SHOW, $hGUI)
$g_hMainGUI = $hGUI
$g_iAnimationSpeed = 1     ; keep the test short - the animation takes both
$g_iSlideSteps = 4         ; values from the configuration

_TestSlideOutIn($hGUI, $iMonitor)
_TestMainLoop($hGUI, $iMonitor)
_TestMovedWhileParked($hGUI, $iMonitor)
_TestRecover($hGUI, $iMonitor)
_TestLayoutRefresh($hGUI, $iMonitor)
_TestMinimized($hGUI, $iMonitor)
_TestSeam($hGUI, $iMonitor)

GUIDelete($hGUI)
_TFinish()
