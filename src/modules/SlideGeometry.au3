#include-once
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"

; ==========================================
; Slide Geometry Module
;
; Pure coordinate math for parking a window at a monitor edge and for
; deciding whether a window is still reachable on the virtual desktop.
; No Win32 calls - the tests inject $g_aMonitors directly.
; ==========================================

; A window counts as "not lost" when at least this many pixels are visible
; along both axes.
Global Const $MIN_VISIBLE_PIXELS = 100

; Slide-out target: the window keeps $g_iVisibleEdgePixels pixels on the
; monitor, the coordinate across the travel direction is kept.
Func _GetParkPosition($iX, $iY, $iW, $iH, $iMonitor, $sSide)
    Local $aResult[2] = [$iX, $iY]
    Local $iVisible = $g_iVisibleEdgePixels
    If $iVisible < 1 Then $iVisible = 8

    Switch $sSide
        Case $POS_LEFT, "Left"
            $aResult[0] = $g_aMonitors[$iMonitor][2] - $iW + $iVisible
        Case $POS_RIGHT, "Right"
            $aResult[0] = $g_aMonitors[$iMonitor][2] + $g_aMonitors[$iMonitor][0] - $iVisible
        Case $POS_TOP, "Top"
            $aResult[1] = $g_aMonitors[$iMonitor][3] - $iH + $iVisible
        Case $POS_BOTTOM, "Bottom"
            $aResult[1] = $g_aMonitors[$iMonitor][3] + $g_aMonitors[$iMonitor][1] - $iVisible
    EndSwitch
    Return $aResult
EndFunc

; Slide-out state. The in-position is remembered once - parking again from
; another edge must not overwrite the position the window returns to - and the
; park target is stored, because the slide-in compares against it.
; Returns the park target [x, y].
Func _ParkWindow($iX, $iY, $iW, $iH, $iMonitor, $sSide)
    If Not $g_bWindowIsOut Then
        $g_aParkedPos[0] = $iX
        $g_aParkedPos[1] = $iY
        $g_aParkedPos[2] = $iW
        $g_aParkedPos[3] = $iH
        $g_bParkedPosValid = True
    EndIf

    Local $aTarget = _GetParkPosition($iX, $iY, $iW, $iH, $iMonitor, $sSide)
    $g_aParkTarget[0] = $aTarget[0]
    $g_aParkTarget[1] = $aTarget[1]
    Return $aTarget
EndFunc

; Slide-in target: back to the position the window had before it was parked.
; That only applies while the window still stands on the park target stored at
; slide-out (moved while parked => the 50 px default along the given edge) and
; while the remembered position is still reachable. The stored target is
; compared, not recomputed: parked on a monitor seam the "current" monitor may
; already be the neighbour, whose edge lies somewhere else.
Func _GetSlideInPosition($iX, $iY, $iW, $iH, $iMonitor, $sSide)
    Local $aResult[2] = [$iX, $iY]

    If $g_bParkedPosValid Then
        Local $bUnmoved = (Abs($g_aParkTarget[0] - $iX) <= 1 And Abs($g_aParkTarget[1] - $iY) <= 1)
        Local $bOriginReachable = Not _IsRectOutOfBounds($g_aParkedPos[0], $g_aParkedPos[1], $g_aParkedPos[2], $g_aParkedPos[3])
        If $bUnmoved And $bOriginReachable Then
            $aResult[0] = $g_aParkedPos[0]
            $aResult[1] = $g_aParkedPos[1]
            Return $aResult
        EndIf
    EndIf

    Local $iLeft = $g_aMonitors[$iMonitor][2]
    Local $iTop = $g_aMonitors[$iMonitor][3]
    Switch $sSide
        Case $POS_LEFT, "Left"
            $aResult[0] = $iLeft + 50
        Case $POS_RIGHT, "Right"
            $aResult[0] = $iLeft + $g_aMonitors[$iMonitor][0] - $iW - 50
        Case $POS_TOP, "Top"
            $aResult[1] = $iTop + 50
        Case $POS_BOTTOM, "Bottom"
            $aResult[1] = $iTop + $g_aMonitors[$iMonitor][1] - $iH - 50
    EndSwitch
    Return $aResult
EndFunc

; Rect check regardless of the park state: at least $MIN_VISIBLE_PIXELS
; pixels must be visible along both axes.
Func _IsRectOutOfBounds($iX, $iY, $iW, $iH)
    If $iW < 1 Or $iH < 1 Then Return True
    If _GetVisibleExtent($iX, $iY, $iW, $iH, True) < $MIN_VISIBLE_PIXELS Then Return True
    Return _GetVisibleExtent($iX, $iY, $iW, $iH, False) < $MIN_VISIBLE_PIXELS
EndFunc

; Union length of all visible window sections along one axis.
; $bHorizontal = True: width (X), otherwise height (Y). Only monitors that
; overlap the window on the other axis contribute a section.
Func _GetVisibleExtent($iX, $iY, $iW, $iH, $bHorizontal)
    Local $iCount = $g_aMonitors[0][0]
    If $iCount < 1 Then Return 0

    ; Columns of $g_aMonitors: [0] width, [1] height, [2] X, [3] Y
    Local $iStart = $iX, $iLength = $iW, $iColPos = 2, $iColSize = 0
    Local $iCrossStart = $iY, $iCrossLength = $iH, $iColCrossPos = 3, $iColCrossSize = 1
    If Not $bHorizontal Then
        $iStart = $iY
        $iLength = $iH
        $iColPos = 3
        $iColSize = 1
        $iCrossStart = $iX
        $iCrossLength = $iW
        $iColCrossPos = 2
        $iColCrossSize = 0
    EndIf
    Local $iEnd = $iStart + $iLength
    Local $iCrossEnd = $iCrossStart + $iCrossLength
    Local $iMaxEdges = $iCount * 2
    Local $aFrom[$iCount]
    Local $aTo[$iCount]
    Local $aEdges[$iMaxEdges]
    Local $iUsed = 0, $iEdges = 0, $i, $j, $iTemp
    Local $iFrom, $iTo

    For $i = 1 To $iCount
        If $g_aMonitors[$i][$iColCrossPos] + $g_aMonitors[$i][$iColCrossSize] > $iCrossStart And _
           $g_aMonitors[$i][$iColCrossPos] < $iCrossEnd Then
            $iFrom = $g_aMonitors[$i][$iColPos]
            $iTo = $iFrom + $g_aMonitors[$i][$iColSize]
            If $iFrom < $iStart Then $iFrom = $iStart
            If $iTo > $iEnd Then $iTo = $iEnd
            If $iTo > $iFrom Then
                $aFrom[$iUsed] = $iFrom
                $aTo[$iUsed] = $iTo
                $iUsed += 1
                $aEdges[$iEdges] = $iFrom
                $iEdges += 1
                $aEdges[$iEdges] = $iTo
                $iEdges += 1
            EndIf
        EndIf
    Next
    If $iUsed = 0 Then Return 0

    ; Sort the section edges (insertion sort), then add every strip between
    ; two neighbouring edges that is completely covered by one section.
    For $i = 1 To $iEdges - 1
        $iTemp = $aEdges[$i]
        $j = $i - 1
        While $j >= 0
            If $aEdges[$j] <= $iTemp Then ExitLoop
            $aEdges[$j + 1] = $aEdges[$j]
            $j -= 1
        WEnd
        $aEdges[$j + 1] = $iTemp
    Next

    Local $iVisible = 0, $bCovered
    For $i = 0 To $iEdges - 2
        If $aEdges[$i + 1] = $aEdges[$i] Then ContinueLoop
        $bCovered = False
        For $j = 0 To $iUsed - 1
            If $aFrom[$j] <= $aEdges[$i] And $aTo[$j] >= $aEdges[$i + 1] Then
                $bCovered = True
                ExitLoop
            EndIf
        Next
        If $bCovered Then $iVisible += $aEdges[$i + 1] - $aEdges[$i]
    Next
    Return $iVisible
EndFunc
