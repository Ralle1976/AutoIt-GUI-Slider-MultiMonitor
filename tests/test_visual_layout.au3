#cs ----------------------------------------------------------------------------
 Test: the layout the visualizer draws

 The map has to show the monitors the way Windows arranges them: a gap stays
 a gap, a monitor above another stays above it, and every rectangle uses
 the same factor. The layouts below are written into $g_aMonitors directly,
 so the checks do not depend on the monitors of this machine. The layout of
 this machine is checked at the end.

 Exit code 1 and an [ERROR] line when a check fails.
#ce ----------------------------------------------------------------------------

#include "../src/includes/GlobalVars.au3"
#include "../src/includes/Constants.au3"
#include "../src/modules/MonitorDetection.au3"
#include "../src/modules/DpiAwareness.au3"
#include "../src/modules/VisualizationLayout.au3"
#include "assert.au3"

; Areas of the canvas, as the model in tests/tools/visual_layout_model.py
; defines them: margins, first row of the map, the footer with its padding.
Global Const $TEST_MARGIN = 40
Global Const $TEST_MAP_TOP = 72
Global Const $TEST_FOOTER_PAD = 8
Global Const $TEST_LEGEND_COLUMNS = 3
Global Const $TEST_LEGEND_ROW_HEIGHT = 16
Global Const $TEST_HINT_HEIGHT = 16
Global Const $TEST_TOLERANCE = 0.001

; Row 0 holds the count like $g_aMonitors does; then [width, height, left, top].
Global $g_aGAP[3][4] = [[2, 0, 0, 0], [1920, 1080, 0, 0], [1920, 1080, 3000, 0]]
Global $g_aSTACKED[3][4] = [[2, 0, 0, 0], [1920, 1080, 0, 0], [1920, 1080, 0, 1080]]
Global $g_aMIXED[4][4] = [[3, 0, 0, 0], [1920, 1080, -1920, 0], [2560, 1440, 0, 0], [1280, 1024, 2560, -200]]
Global $g_aDESK[4][4] = [[3, 0, 0, 0], [2560, 1440, 0, 0], [1440, 2560, 2560, -2651], [1440, 900, 4720, -615]]
Global $g_aSINGLE[2][4] = [[1, 0, 0, 0], [1920, 1080, 0, 0]]
Global $g_aTALL[2][4] = [[1, 0, 0, 0], [1080, 3840, 0, 0]]
Global $g_aNONE[1][4] = [[0, 0, 0, 0]]
Global $g_aROW[13][4] = [[12, 0, 0, 0]]
For $i = 1 To 12
	$g_aROW[$i][0] = 1920
	$g_aROW[$i][1] = 1080
	$g_aROW[$i][2] = ($i - 1) * 1930
	$g_aROW[$i][3] = 0
Next

ConsoleWrite("=== Test: visualizer layout ===" & @CRLF)

; Checks the layout that is in $g_aMonitors: one factor for every monitor,
; the real offsets, everything inside the rows the map may use.
Func _CheckLayoutInvariants($sName)
	Local $iCount = $g_aMonitors[0][0]
	Local $aRects = 0
	If Not _BuildVisualLayout($aRects) Then
		_TCheck(False, $sName & ": the layout is built")
		Return
	EndIf
	_TCheck($aRects[0][0] = $iCount, $sName & ": one rectangle per monitor")

	Local $iRows = Int(($iCount + $TEST_LEGEND_COLUMNS - 1) / $TEST_LEGEND_COLUMNS)
	Local $iBandBottom = $g_iVisHeight - $TEST_FOOTER_PAD - $iRows * $TEST_LEGEND_ROW_HEIGHT - $TEST_HINT_HEIGHT
	Local $fMinX = $aRects[1][0], $fMinY = $aRects[1][1]
	Local $fMaxRight = $aRects[1][0] + $aRects[1][2], $fMaxBottom = $aRects[1][1] + $aRects[1][3]
	Local $bSized = True, $bOffsets = True, $bInside = True, $bHit = True

	For $i = 1 To $iCount
		Local $fX = $aRects[$i][0], $fY = $aRects[$i][1]
		Local $fW = $aRects[$i][2], $fH = $aRects[$i][3]
		Local $fRight = $fX + $fW, $fBottom = $fY + $fH

		If Abs($fW - $g_aMonitors[$i][0] * $g_fScale) > $TEST_TOLERANCE Then $bSized = False
		If Abs($fH - $g_aMonitors[$i][1] * $g_fScale) > $TEST_TOLERANCE Then $bSized = False
		If $fX < $TEST_MARGIN - $TEST_TOLERANCE Or $fRight > $g_iVisWidth - $TEST_MARGIN + $TEST_TOLERANCE Then $bInside = False
		If $fY < $TEST_MAP_TOP - $TEST_TOLERANCE Or $fBottom > $iBandBottom + $TEST_TOLERANCE Then $bInside = False
		If _GetMonitorAtVisualizerPoint(Int($fX + $fW / 2), Int($fY + $fH / 2)) <> $i Then $bHit = False

		If $fX < $fMinX Then $fMinX = $fX
		If $fY < $fMinY Then $fMinY = $fY
		If $fRight > $fMaxRight Then $fMaxRight = $fRight
		If $fBottom > $fMaxBottom Then $fMaxBottom = $fBottom

		For $j = $i To $iCount
			Local $fDx = ($g_aMonitors[$i][2] - $g_aMonitors[$j][2]) * $g_fScale
			Local $fDy = ($g_aMonitors[$i][3] - $g_aMonitors[$j][3]) * $g_fScale
			If Abs(($aRects[$i][0] - $aRects[$j][0]) - $fDx) > $TEST_TOLERANCE Then $bOffsets = False
			If Abs(($aRects[$i][1] - $aRects[$j][1]) - $fDy) > $TEST_TOLERANCE Then $bOffsets = False
		Next
	Next

	_TCheck($bSized, $sName & ": every rectangle follows the common factor")
	_TCheck($bOffsets, $sName & ": every pair keeps the offset of its monitors")
	_TCheck($bInside, $sName & ": every rectangle stays inside the map band")
	_TCheck($bHit, $sName & ": the centre of every rectangle hits its monitor")
	Local $bFillsWidth = (Abs($fMinX - $TEST_MARGIN) <= $TEST_TOLERANCE) Or (Abs($fMaxRight - ($g_iVisWidth - $TEST_MARGIN)) <= $TEST_TOLERANCE)
	Local $bFillsHeight = (Abs($fMinY - $TEST_MAP_TOP) <= $TEST_TOLERANCE) Or (Abs($fMaxBottom - $iBandBottom) <= $TEST_TOLERANCE)
	_TCheck($bFillsWidth Or $bFillsHeight, $sName & ": the map fills the width or the height")
EndFunc

; --- A gap between two monitors stays a gap ---
$g_aMonitors = $g_aGAP
_CheckLayoutInvariants("gap")
Local $aRects = 0
_BuildVisualLayout($aRects)
Local $iGapX = Int(($aRects[1][0] + $aRects[1][2] + $aRects[2][0]) / 2)
Local $iGapY = Int($aRects[1][1] + $aRects[1][3] / 2)
_TCheck(_GetMonitorAtVisualizerPoint($iGapX, $iGapY) = 0, "gap: the gap between the monitors hits nothing")
_TCheck($aRects[2][0] - ($aRects[1][0] + $aRects[1][2]) >= 50, "gap: the gap is wide enough to be seen")

; --- Monitors above each other stay above each other ---
$g_aMonitors = $g_aSTACKED
_CheckLayoutInvariants("stacked")

; --- Monitors left of and below the primary monitor ---
$g_aMonitors = $g_aMIXED
_CheckLayoutInvariants("mixed")

; --- A portrait monitor above right, a small one behind a gap ---
$g_aMonitors = $g_aDESK
_CheckLayoutInvariants("desk")
$aRects = 0
_BuildVisualLayout($aRects)
_TCheck(Abs(($aRects[2][1] + $aRects[2][3]) - ($aRects[1][1] - 91 * $g_fScale)) <= $TEST_TOLERANCE, _
		"desk: the portrait monitor ends above the primary monitor")
_TCheck(Abs(($aRects[3][0] - ($aRects[2][0] + $aRects[2][2])) - 720 * $g_fScale) <= $TEST_TOLERANCE, _
		"desk: the third monitor keeps its gap of 720 pixels")

; --- One monitor is centred between the margins ---
$g_aMonitors = $g_aSINGLE
_CheckLayoutInvariants("single")
$aRects = 0
_BuildVisualLayout($aRects)
_TCheck(Abs($aRects[1][0] - ($g_iVisWidth - $aRects[1][2]) / 2) <= $TEST_TOLERANCE, "single: centred between the margins")

; --- A tall map fills the band from top to bottom ---
$g_aMonitors = $g_aTALL
_CheckLayoutInvariants("tall")
$aRects = 0
_BuildVisualLayout($aRects)
Local $iTallBottom = $g_iVisHeight - $TEST_FOOTER_PAD - $TEST_LEGEND_ROW_HEIGHT - $TEST_HINT_HEIGHT
_TCheck(Abs($aRects[1][1] - $TEST_MAP_TOP) <= $TEST_TOLERANCE And _
		Abs(($aRects[1][1] + $aRects[1][3]) - $iTallBottom) <= $TEST_TOLERANCE, _
		"tall: the map fills the band from top to bottom")

; --- Twelve monitors in a row still fit the window ---
$g_aMonitors = $g_aROW
_CheckLayoutInvariants("row")

; --- The DPI scale is label text, not geometry ---
$g_aMonitors = $g_aDESK
Local $aReference = 0
_BuildVisualLayout($aReference)
Local $aScales[4] = [1.0, 1.25, 1.5, 2.0]
For $iMode = 0 To 3
	$g_iDpiAwarenessMode = $iMode
	For $i = 1 To $g_aDESK[0][0]
		$g_aMonitorScaling[$i] = $aScales[$iMode]
	Next
	Local $aScaled = 0
	_BuildVisualLayout($aScaled)
	Local $bUnchanged = True
	For $i = 1 To $g_aDESK[0][0]
		For $k = 0 To 3
			If Abs($aScaled[$i][$k] - $aReference[$i][$k]) > $TEST_TOLERANCE Then $bUnchanged = False
		Next
	Next
	_TCheck($bUnchanged, "dpi: awareness mode " & $iMode & " with scale " & $aScales[$iMode] & " leaves the layout unchanged")
Next
$g_iDpiAwarenessMode = $DPI_AWARENESS_UNAWARE

; --- No monitors, no layout ---
$g_aMonitors = $g_aNONE
Local $aNone = 0
_TCheck(Not _BuildVisualLayout($aNone), "none: without monitors there is no layout")
$g_aMonitors = 0
Local $aNoArray = 0
_TCheck(Not _BuildVisualLayout($aNoArray), "none: a missing monitor array is no layout")

; --- The monitors of this machine ---
_InitDpiAwareness()
Local $aReal = _GetMonitors()
If Not _IsUsableMonitorArray($aReal) Then
	ConsoleWrite("[SKIP] no usable monitors detected - the layout of this machine is not checked" & @CRLF)
Else
	$g_aMonitors = $aReal
	_CheckLayoutInvariants("this machine")
	$aRects = 0
	_BuildVisualLayout($aRects)
	For $i = 1 To $aRects[0][0]
		ConsoleWrite("monitor " & $i & ": " & $g_aMonitors[$i][0] & "x" & $g_aMonitors[$i][1] & _
				" at " & $g_aMonitors[$i][2] & "," & $g_aMonitors[$i][3] & _
				" drawn " & Int($aRects[$i][2]) & "x" & Int($aRects[$i][3]) & _
				" at " & Int($aRects[$i][0]) & "," & Int($aRects[$i][1]) & @CRLF)
	Next
EndIf

_TFinish()
