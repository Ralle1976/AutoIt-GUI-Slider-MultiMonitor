#cs ----------------------------------------------------------------------------
 Test: park and slide-in geometry

 Runs the coordinate math of src/modules/SlideGeometry.au3 and the
 lost-window rule of SliderLogic.au3 against known monitor layouts. No
 window is needed: the test injects $g_aMonitors directly, so it also runs
 in a session without a desktop.

 The reference model in tests/tools/geometry_model.py is the oracle; this
 script proves that the AutoIt implementation behaves the same way.

 Exit code 1 and an [ERROR] line when a check fails.
#ce ----------------------------------------------------------------------------

#include "../src/modules/SliderLogic.au3"
#include "assert.au3"

; Writes one row of $g_aMonitors: width, height, left and top edge.
Func _SetMonitor($iRow, $iLeft, $iTop, $iWidth, $iHeight)
    $g_aMonitors[$iRow][0] = $iWidth
    $g_aMonitors[$iRow][1] = $iHeight
    $g_aMonitors[$iRow][2] = $iLeft
    $g_aMonitors[$iRow][3] = $iTop
EndFunc

ConsoleWrite("=== Test: park and slide-in geometry ===" & @CRLF)

; --- Park target and slide-in on two monitors side by side -----------------
; Primary 2560x1440 at 0,0 and a second monitor 1920x1080 at 2560,0.
ReDim $g_aMonitors[3][4]
$g_aMonitors[0][0] = 2
_SetMonitor(1, 0, 0, 2560, 1440)
_SetMonitor(2, 2560, 0, 1920, 1080)

Local $aPark = _GetParkPosition(2700, 300, 400, 300, 2, $POS_LEFT)
_TCheck($aPark[0] = 2560 - 400 + $g_iVisibleEdgePixels And $aPark[1] = 300, "park target: the visible edge stays on the monitor")

$g_bWindowIsOut = False         ; the window is in, as before a slide-out
$aPark = _ParkWindow(2700, 300, 400, 300, 2, $POS_LEFT)
_TCheck($g_bParkedPosValid And $g_aParkedPos[0] = 2700 And $g_aParkedPos[1] = 300 And _
        $g_aParkedPos[2] = 400 And $g_aParkedPos[3] = 300, "slide-out: the in-position is remembered")
_TCheck($g_aParkTarget[0] = $aPark[0] And $g_aParkTarget[1] = $aPark[1], "slide-out: the park target is stored")

$g_bWindowIsOut = True          ; state after the slide-out
Local $aIn = _GetSlideInPosition($aPark[0], $aPark[1], 400, 300, 2, $POS_LEFT)
_TCheck($aIn[0] = 2700 And $aIn[1] = 300, "slide-in: back to the position before the slide-out")

; Parked at a seam the main loop may have switched the current monitor to
; the neighbour before the window slides in.
$aIn = _GetSlideInPosition($aPark[0], $aPark[1], 400, 300, 1, $POS_LEFT)
_TCheck($aIn[0] = 2700 And $aIn[1] = 300, "monitor seam: slide-in returns to the origin with the neighbour as current monitor")

$aIn = _GetSlideInPosition($aPark[0] + 1, $aPark[1] - 1, 400, 300, 2, $POS_LEFT)
_TCheck($aIn[0] = 2700 And $aIn[1] = 300, "slide-in: one pixel of drift is tolerated")

$aIn = _GetSlideInPosition($aPark[0] + 40, $aPark[1], 400, 300, 2, $POS_LEFT)
_TCheck($aIn[0] = 2560 + 50 And $aIn[1] = 300, "slide-in: a window moved while parked lands 50 px inside the edge")

; Parked again from another edge: the first in-position must survive.
$aPark = _ParkWindow($aPark[0], $aPark[1], 400, 300, 2, $POS_TOP)
_TCheck($g_aParkedPos[0] = 2700 And $g_aParkedPos[1] = 300 And $g_aParkTarget[1] = $aPark[1], "park again: the first in-position is kept")
$aIn = _GetSlideInPosition($aPark[0], $aPark[1], 400, 300, 2, $POS_TOP)
_TCheck($aIn[0] = 2700 And $aIn[1] = 300, "park again: slide-in still returns to the first in-position")

; --- Lost-window rule --------------------------------------------------------
; Parked at the right edge of the second monitor: only the visible edge of
; the window is on screen. The park state keeps it there; without it the
; same position counts as lost.
Local $iOuterX = $g_aMonitors[2][2] + $g_aMonitors[2][0] - $g_iVisibleEdgePixels
$g_bWindowIsOut = True
_TCheck(Not _IsWindowOutOfBounds($iOuterX, 300, 400, 300), "lost rule: a parked window is not lost")
$g_bWindowIsOut = False
_TCheck(_IsWindowOutOfBounds($iOuterX, 300, 400, 300), "lost rule: the same position counts as lost when the window is not parked")

; --- Monitor unplugged -------------------------------------------------------
; Parked at the outer edge of the monitor that disappears: nothing of the
; window is left on screen, it is lost even while parked. The slide-in
; takes the default target on the remaining monitor.
$g_bWindowIsOut = True
ReDim $g_aMonitors[2][4]
$g_aMonitors[0][0] = 1
_TCheck(_IsWindowOutOfBounds($iOuterX, 300, 400, 300), "monitor removed: a parked window without its monitor is lost")
$aIn = _GetSlideInPosition($iOuterX, 300, 400, 300, 1, $POS_RIGHT)
_TCheck($aIn[0] = 2560 - 400 - 50 And $aIn[1] = 300, "monitor removed: slide-in lands inside the remaining monitor")

; Parked at the shared edge instead: most of the window hangs over the
; primary and stays visible there. Its in-position is gone, so the slide-in
; takes the default target.
ReDim $g_aMonitors[3][4]
$g_aMonitors[0][0] = 2
_SetMonitor(2, 2560, 0, 1920, 1080)
$g_bWindowIsOut = False
$aPark = _ParkWindow(2700, 300, 400, 300, 2, $POS_LEFT)
$g_bWindowIsOut = True
ReDim $g_aMonitors[2][4]
$g_aMonitors[0][0] = 1
_TCheck(Not _IsWindowOutOfBounds($aPark[0], $aPark[1], 400, 300), "monitor removed: a window parked at the shared edge stays")
$aIn = _GetSlideInPosition($aPark[0], $aPark[1], 400, 300, 1, $POS_LEFT)
_TCheck($aIn[0] = 50 And $aIn[1] = 300, "monitor removed: slide-in lands on the remaining monitor")

; --- Visible-pixel threshold -------------------------------------------------
_SetMonitor(1, 0, 0, 1920, 1080)
$g_bWindowIsOut = False
_TCheck(Not _IsWindowOutOfBounds(-300, 100, 400, 300), "lost rule: 100 visible pixel columns are enough")
_TCheck(_IsWindowOutOfBounds(-301, 100, 400, 300), "lost rule: 99 visible pixel columns are not enough")
_TCheck(_IsWindowOutOfBounds(0, -301, 400, 300), "lost rule: 99 visible pixel rows are not enough")

; --- Desktop that is not one rectangle --------------------------------------
ReDim $g_aMonitors[4][4]
$g_aMonitors[0][0] = 3
_SetMonitor(1, 0, 0, 1920, 1080)
_SetMonitor(2, 1920, 0, 1920, 1080)
_SetMonitor(3, 0, 1080, 1920, 1080)
_TCheck(_IsWindowOutOfBounds(2600, 1500, 400, 300), "L-shaped desktop: a window in the hole of the bounding box is lost")
_TCheck(Not _IsWindowOutOfBounds(700, 1400, 400, 300), "L-shaped desktop: a window on the third monitor is not lost")

ReDim $g_aMonitors[3][4]
$g_aMonitors[0][0] = 2
_SetMonitor(1, -1920, 0, 1920, 1080)
_SetMonitor(2, 0, 0, 2560, 1440)
_TCheck(_IsWindowOutOfBounds(-1500, 1150, 400, 300), "stepped desktop: below a shorter monitor a window is lost")

; --- Window across a monitor seam --------------------------------------------
ReDim $g_aMonitors[4][4]
$g_aMonitors[0][0] = 3
_SetMonitor(1, -1920, 0, 1920, 1080)
_SetMonitor(2, 0, 0, 2560, 1440)
_SetMonitor(3, 2560, 0, 1920, 1080)
_TCheck(_GetVisibleExtent(-90, 300, 180, 300, True) = 180, "seam: the visible parts on both sides of a seam are added up")
_TCheck(_GetVisibleExtent(-90, 300, 180, 300, False) = 300, "seam: the height is not affected")
_TCheck(Not _IsWindowOutOfBounds(-90, 300, 180, 300), "seam: a window split by a seam is not lost")

; --- Without monitors --------------------------------------------------------
$g_aMonitors[0][0] = 0
_TCheck(_GetVisibleExtent(0, 0, 400, 300, True) = 0, "no monitors: nothing is visible")
_TCheck(_IsWindowOutOfBounds(0, 0, 400, 300), "no monitors: every window is lost")

$g_aMonitors[0][0] = 1
_TCheck(_IsRectOutOfBounds(100, 100, 0, 100) And _IsRectOutOfBounds(100, 100, 100, 0), "zero-sized window: lost")

_TFinish()
