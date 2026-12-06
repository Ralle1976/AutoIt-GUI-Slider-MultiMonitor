#cs ----------------------------------------------------------------------------
 Test: helpers of the visualizer layout

 Legend rows, map band, info button and the marker of the slider window are
 pure functions of VisualizationLayout.au3 - drawing and click handling
 build on them. The numbers come from the model in
 tests/tools/visual_layout_model.py.

 Exit code 1 and an [ERROR] line when a check fails.
#ce ----------------------------------------------------------------------------

#include "../src/includes/GlobalVars.au3"
#include "../src/includes/Constants.au3"
#include "../src/modules/MonitorDetection.au3"
#include "../src/modules/DpiAwareness.au3"
#include "../src/modules/VisualizationLayout.au3"
#include "assert.au3"

Global Const $TEST_TOLERANCE = 0.01

ConsoleWrite("=== Test: visualizer layout helpers ===" & @CRLF)

; --- Legend rows ---
_TCheck(_GetLegendRows(0) = 0, "legend: no monitor needs no row")
_TCheck(_GetLegendRows(1) = 1 And _GetLegendRows(3) = 1, "legend: up to three monitors share a row")
_TCheck(_GetLegendRows(4) = 2, "legend: four monitors need two rows")
_TCheck(_GetLegendRows(12) = 4, "legend: twelve monitors need four rows")

; --- Map band: between the subtitle and the legend ---
Global $g_aNONE[1][4] = [[0, 0, 0, 0]]
Global $g_aROW[13][4] = [[12, 0, 0, 0]]
For $i = 1 To 12
	$g_aROW[$i][0] = 1920
	$g_aROW[$i][1] = 1080
	$g_aROW[$i][2] = ($i - 1) * 1930
	$g_aROW[$i][3] = 0
Next

$g_aMonitors = $g_aNONE
Local $iTop = 0, $iBottom = 0
_GetVisualMapBand($iTop, $iBottom)
_TCheck($iTop = 72, "band: starts below the subtitle")
_TCheck($iBottom = 400 - 8 - 16, "band: without monitors it ends above hint and padding")
$g_aMonitors = $g_aROW
_GetVisualMapBand($iTop, $iBottom)
_TCheck($iTop = 72 And $iBottom = 400 - 8 - 4 * 16 - 16, "band: four legend rows leave less room for the map")

; A tall map fills the band exactly: one monitor, one legend row.
Global $g_aTALL[2][4] = [[1, 0, 0, 0], [1080, 3840, 0, 0]]
$g_aMonitors = $g_aTALL
Local $aRects = 0
_BuildVisualLayout($aRects)
Local $iBandBottom = 400 - 8 - 16 - 16
_TCheck(Abs($aRects[1][1] - 72) <= $TEST_TOLERANCE And _
		Abs(($aRects[1][1] + $aRects[1][3]) - $iBandBottom) <= $TEST_TOLERANCE, _
		"band: a tall map fills it from top to bottom")

; --- Info button: top right, above the map ---
Local $aInfo = _GetInfoButtonRect()
_TCheck(UBound($aInfo) = 4, "info button: a rectangle has four values")
_TCheck($aInfo[0] = 460 And $aInfo[1] = 14 And $aInfo[2] = 100 And $aInfo[3] = 30, _
		"info button: 100x30 at the top right")
_TCheck($aInfo[1] + $aInfo[3] <= 72 And $aInfo[0] + $aInfo[2] = 560, _
		"info button: above the map, inside the right margin")

; --- Marker of the slider window ---
; A drawn monitor: x, y, width, height
Local $aRect[4] = [100, 150, 92, 57]
Local $aMarker = _GetWindowMarkerRect($aRect, 0.3, 0.2, 0.4, 0.5, "")
_TCheck(Abs($aMarker[0] - 127.6) <= $TEST_TOLERANCE And Abs($aMarker[1] - 161.4) <= $TEST_TOLERANCE, _
		"marker: placed like the window on the monitor")
_TCheck(Abs($aMarker[2] - 36.8) <= $TEST_TOLERANCE And Abs($aMarker[3] - 28.5) <= $TEST_TOLERANCE, _
		"marker: sized like the window on the monitor")

Local $aLeft = _GetWindowMarkerRect($aRect, 0.3, 0.2, 0.4, 0.5, "Left")
_TCheck(Abs($aLeft[0] - 100) <= $TEST_TOLERANCE And Abs($aLeft[1] - 161.4) <= $TEST_TOLERANCE, _
		"marker: parked left it hugs the left edge")
Local $aRight = _GetWindowMarkerRect($aRect, 0.3, 0.2, 0.4, 0.5, "Right")
_TCheck(Abs(($aRight[0] + $aRight[2]) - 192) <= $TEST_TOLERANCE, "marker: parked right it hugs the right edge")
_TCheck(Abs($aRight[1] - 161.4) <= $TEST_TOLERANCE, "marker: parking leaves the other axis alone")
Local $aTop = _GetWindowMarkerRect($aRect, 0.3, 0.2, 0.4, 0.5, "Top")
_TCheck(Abs($aTop[1] - 150) <= $TEST_TOLERANCE, "marker: parked top it hugs the top edge")
_TCheck(Abs($aTop[0] - 127.6) <= $TEST_TOLERANCE, "marker: parking top leaves the width alone")
Local $aBottom = _GetWindowMarkerRect($aRect, 0.3, 0.2, 0.4, 0.5, "Bottom")
_TCheck(Abs(($aBottom[1] + $aBottom[3]) - 207) <= $TEST_TOLERANCE, "marker: parked bottom it hugs the bottom edge")

; A window larger than the monitor covers it - and nothing beyond it.
Local $aHuge = _GetWindowMarkerRect($aRect, 0.5, 0.5, 4, 4, "Top")
_TCheck(Abs($aHuge[0] - 100) <= $TEST_TOLERANCE And Abs($aHuge[1] - 150) <= $TEST_TOLERANCE And _
		Abs($aHuge[2] - 92) <= $TEST_TOLERANCE And Abs($aHuge[3] - 57) <= $TEST_TOLERANCE, _
		"marker: a window larger than the monitor covers exactly the monitor")

; A window that reaches past the monitor is pulled in on every side.
Local $aBefore = _GetWindowMarkerRect($aRect, -0.5, -0.5, 0.4, 0.5, "")
_TCheck(Abs($aBefore[0] - 100) <= $TEST_TOLERANCE And Abs($aBefore[1] - 150) <= $TEST_TOLERANCE, _
		"marker: a window before the monitor starts at its edge")
Local $aBeyond = _GetWindowMarkerRect($aRect, 0.9, 0.9, 0.4, 0.5, "")
_TCheck(Abs(($aBeyond[0] + $aBeyond[2]) - 192) <= $TEST_TOLERANCE And _
		Abs(($aBeyond[1] + $aBeyond[3]) - 207) <= $TEST_TOLERANCE, _
		"marker: a window beyond the monitor ends at its edge")

; --- Visible edge of a parked window ---
Local $aSliver = _GetVisibleSliverRect($aRight, "Right", 0.7)
_TCheck(Abs($aSliver[2] - 2) <= $TEST_TOLERANCE And Abs(($aSliver[0] + $aSliver[2]) - 192) <= $TEST_TOLERANCE, _
		"sliver: at least two pixels wide, on the parked edge")
_TCheck(Abs($aSliver[1] - 161.4) <= $TEST_TOLERANCE And Abs($aSliver[3] - 28.5) <= $TEST_TOLERANCE, _
		"sliver: as long as the marker")
Local $aSliverTop = _GetVisibleSliverRect($aTop, "Top", 3)
_TCheck(Abs($aSliverTop[1] - 150) <= $TEST_TOLERANCE And Abs($aSliverTop[3] - 3) <= $TEST_TOLERANCE, _
		"sliver: three pixels high at the top edge")
_TCheck(Abs($aSliverTop[0] - 127.6) <= $TEST_TOLERANCE And Abs($aSliverTop[2] - 36.8) <= $TEST_TOLERANCE, _
		"sliver: as wide as the marker")

; Never wider than the marker itself.
Local $aThin[4] = [100, 150, 1, 28.5]
Local $aSliverThin = _GetVisibleSliverRect($aThin, "Left", 0.7)
_TCheck(Abs($aSliverThin[2] - 1) <= $TEST_TOLERANCE And Abs($aSliverThin[0] - 100) <= $TEST_TOLERANCE, _
		"sliver: never wider than its marker")

; --- Monitor of a parked window ---
; Parked right on the first of two monitors that share an edge: the middle of
; the window lies on the second, its last pixel column on the first.
Local $aParked[4] = [1912, 390, 400, 300]     ; x, y, width, height
Global $g_aPAIR[3][4] = [[2, 0, 0, 0], [1920, 1080, 0, 0], [1920, 1080, 1920, 0]]
$g_aMonitors = $g_aPAIR
$g_iMonitorCount = 2

Local $aPark = _GetParkEdgePoint($aParked, "Right")
_TCheck($aPark[0] = 1912 And $aPark[1] = 540, "park point: parked right it is the left edge of the window")
Local $aPark = _GetParkEdgePoint($aParked, "Left")
_TCheck($aPark[0] = 2311 And $aPark[1] = 540, "park point: parked left it is the right edge of the window")
Local $aPark = _GetParkEdgePoint($aParked, "Top")
_TCheck($aPark[0] = 2112 And $aPark[1] = 689, "park point: parked top it is the bottom edge of the window")
Local $aPark = _GetParkEdgePoint($aParked, "Bottom")
_TCheck($aPark[0] = 2112 And $aPark[1] = 390, "park point: parked bottom it is the top edge of the window")
Local $aPark = _GetParkEdgePoint($aParked, "Center")
_TCheck($aPark[0] = 2112 And $aPark[1] = 540, "park point: an unknown side keeps the middle")

_TCheck(_GetMonitorAtPoint(2112, 540) = 2, "park point: the middle of the window lies on the neighbour")
_TCheck(_GetMonitorAtPoint(1912, 540) = 1, "park point: the parked edge lies on the monitor of the window")

_TFinish()
