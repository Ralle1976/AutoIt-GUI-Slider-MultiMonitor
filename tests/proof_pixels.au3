#cs ----------------------------------------------------------------------------
 Checks of what the visualizer drew

 Reads the back buffer of the visualizer window pixel by pixel and compares
 it with what the drawn desk and the real slider window say: the colour of
 every monitor, the marker of the window, the gap between two monitors.
 Points count in units of the layout, whatever display scaling made of the
 image. Also writes the back buffer to an image.

 Used by capture_proof.au3 - it needs the globals of the slider system.
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include "../SliderSystem.au3"
#include "assert.au3"

Global $g_sProofDir = @ScriptDir & "\output\proof"

; Builds a desk from a flat list: width, height, x, y per monitor.
Func _ProofDesk($aFlat)
    Local $iCount = Int(UBound($aFlat) / 4)
    Local $aDesk[$iCount + 1][4]
    $aDesk[0][0] = $iCount
    For $i = 1 To $iCount
        For $j = 0 To 3
            $aDesk[$i][$j] = $aFlat[($i - 1) * 4 + $j]
        Next
    Next
    Return $aDesk
EndFunc

; The desk the visualizer draws from now on, with the scale it labels each
; monitor with.
Func _ProofUseDesk($aDesk, $aScales)
    $g_aMonitors = $aDesk
    $g_iMonitorCount = $aDesk[0][0]
    For $i = 1 To $aDesk[0][0]
        $g_aMonitorScaling[$i] = $aScales[$i - 1]
    Next
EndFunc

; Colour of a back buffer pixel as 0xAARRGGBB, -1 when it cannot be read.
; The point counts in units of the layout: The image is larger by the
; factor of the display scaling.
Func _ProofPixel($iX, $iY)
    Local $iColor = _GDIPlus_BitmapGetPixel($g_hBitmap, Int($iX * $g_fVisFactor), Int($iY * $g_fVisFactor))
    If @error Then Return -1
    Return $iColor
EndFunc

; A colour as a layer over another one: what a translucent fill leaves of
; what it covers.
Func _ProofBlend($iTop, $iBottom)
    Local $iAlpha = BitAND(BitShift($iTop, 24), 0xFF)
    Local $iOut = 0xFF000000
    For $i = 0 To 2
        Local $iTopC = BitAND(BitShift($iTop, $i * 8), 0xFF)
        Local $iBottomC = BitAND(BitShift($iBottom, $i * 8), 0xFF)
        $iOut += BitShift(Round($iBottomC + ($iTopC - $iBottomC) * $iAlpha / 255), -$i * 8)
    Next
    Return $iOut
EndFunc

; True when both colours are equal to the eye. The areas compared here are
; filled opaque, so they must be close to the colour they were filled with.
Func _ProofNear($iColor, $iExpected)
    If $iColor < 0 Then Return False
    For $i = 0 To 3
        Local $iDrawn = BitAND(BitShift($iColor, $i * 8), 0xFF)
        Local $iWanted = BitAND(BitShift($iExpected, $i * 8), 0xFF)
        If Abs($iDrawn - $iWanted) > 8 Then Return False
    Next
    Return True
EndFunc

; True when a drawn monitor shows a colour: in one of three corners of its
; rectangle. The number sits in the fourth, top left, and the marker of the
; window covers at most one corner.
Func _ProofRectShows($iX, $iY, $iW, $iH, $iExpected)
    Local $bShows = _ProofNear(_ProofPixel(Int($iX + $iW - 9), Int($iY + 8)), $iExpected)
    $bShows = $bShows Or _ProofNear(_ProofPixel(Int($iX + 8), Int($iY + $iH - 9)), $iExpected)
    Return $bShows Or _ProofNear(_ProofPixel(Int($iX + $iW - 9), Int($iY + $iH - 9)), $iExpected)
EndFunc

; A check of the colour of one pixel. A failed one writes the pixels around
; it to the log: what stood there instead tells whether the drawing or the
; check is wrong.
Func _ProofShows($iX, $iY, $iExpected, $sName)
    Local $bShows = _ProofNear(_ProofPixel($iX, $iY), $iExpected)
    If Not $bShows Then
        ConsoleWrite("[pixel] " & $sName & ": wanted " & StringRight(Hex($iExpected, 8), 6) & @CRLF)
        _ProofDump($iX, $iY)
    EndIf
    Return _TCheck($bShows, $sName)
EndFunc

; The row and the column through a point, seven pixels each, as RRGGBB.
Func _ProofDump($iX, $iY)
    Local $sRow = "", $sColumn = ""
    For $i = -3 To 3
        $sRow &= " " & StringRight(Hex(_ProofPixel($iX + $i, $iY), 8), 6)
        $sColumn &= " " & StringRight(Hex(_ProofPixel($iX, $iY + $i), 8), 6)
    Next
    ConsoleWrite("[pixel]   around " & $iX & "," & $iY & "   row: " & $sRow & @CRLF)
    ConsoleWrite("[pixel]                      column: " & $sColumn & @CRLF)
EndFunc

; Writes the back buffer to tests/output/proof/<name>.png
Func _ProofSave($sName)
    Local $sPath = $g_sProofDir & "\" & $sName & ".png"
    FileDelete($sPath)
    _GDIPlus_ImageSaveToFile($g_hBitmap, $sPath)
    Return _TCheck(FileExists($sPath), "image written: " & $sName & ".png")
EndFunc

; Checks the rectangles of the desk that was drawn last: the current monitor
; in the selected colour, every other one in the monitor colour.
Func _ProofCheckMonitors($iCurrent)
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return _TCheck(False, "the visualizer builds a layout")

    For $i = 1 To $aRects[0][0]
        Local $iExpected = $COLOR_WIN11_MONITOR
        Local $sName = "monitor " & $i & " is drawn in the monitor colour"
        If $i = $iCurrent Then
            $iExpected = $COLOR_WIN11_SELECTED
            $sName = "monitor " & $i & " is drawn in the selected colour"
        EndIf
        _TCheck(_ProofRectShows($aRects[$i][0], $aRects[$i][1], $aRects[$i][2], $aRects[$i][3], $iExpected), $sName)
    Next
    Return True
EndFunc

; The rectangle the visualizer draws for the slider window on a monitor, in
; units of the layout - the geometry the drawing uses - or 0.
Func _ProofMarker($iMonitor, $sSide)
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return 0

    Local $aPos = WinGetPos($g_hMainGUI)
    If Not IsArray($aPos) Then Return 0

    Local $iWidth = $g_aMonitors[$iMonitor][0]
    Local $iHeight = $g_aMonitors[$iMonitor][1]
    Local $aMonitor[4] = [$aRects[$iMonitor][0], $aRects[$iMonitor][1], $aRects[$iMonitor][2], $aRects[$iMonitor][3]]
    Return _GetWindowMarkerRect($aMonitor, _
        ($aPos[0] - $g_aMonitors[$iMonitor][2]) / $iWidth, ($aPos[1] - $g_aMonitors[$iMonitor][3]) / $iHeight, _
        $aPos[2] / $iWidth, $aPos[3] / $iHeight, $sSide)
EndFunc

; Checks the marker of the slider window against the window itself: it lies
; inside its monitor, with a green frame while the window is in and an
; orange one plus the yellow visible edge at the park side when it is out.
Func _ProofCheckMarker($iMonitor, $sSide)
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return _TCheck(False, "the visualizer builds a layout")

    Local $aMarker = _ProofMarker($iMonitor, $sSide)
    If Not IsArray($aMarker) Then Return _TCheck(False, "the slider window has a position")

    Local $aMonitor[4] = [$aRects[$iMonitor][0], $aRects[$iMonitor][1], $aRects[$iMonitor][2], $aRects[$iMonitor][3]]

    ; The marker lies inside its monitor, whatever the window does
    Local $bInside = ($aMarker[0] >= $aMonitor[0] - 0.5) And ($aMarker[1] >= $aMonitor[1] - 0.5) And _
        ($aMarker[0] + $aMarker[2] <= $aMonitor[0] + $aMonitor[2] + 0.5) And _
        ($aMarker[1] + $aMarker[3] <= $aMonitor[1] + $aMonitor[3] + 0.5)
    _TCheck($bInside, "the marker of the window lies inside monitor " & $iMonitor)

    ; The frame is sampled on an edge the yellow visible edge does not cover:
    ; the left one of a window parked at the top or bottom, the top one else
    Local $iFrame = $COLOR_MARKER_IN
    If $sSide <> "" Then $iFrame = $COLOR_MARKER_OUT
    Local $iMidX = Int($aMarker[0] + $aMarker[2] / 2)
    Local $iMidY = Int($aMarker[1] + $aMarker[3] / 2)
    Local $bFrame = False
    For $i = -1 To 1
        If $sSide = $POS_TOP Or $sSide = $POS_BOTTOM Then
            $bFrame = $bFrame Or _ProofNear(_ProofPixel(Int($aMarker[0]) + $i, $iMidY), $iFrame)
        Else
            $bFrame = $bFrame Or _ProofNear(_ProofPixel($iMidX, Int($aMarker[1]) + $i), $iFrame)
        EndIf
    Next
    If Not $bFrame Then
        Local $aPos = WinGetPos($g_hMainGUI)
        ConsoleWrite("[pixel] marker " & $aMarker[0] & "," & $aMarker[1] & " " & $aMarker[2] & "x" & $aMarker[3] & _
                     " on " & $aMonitor[0] & "," & $aMonitor[1] & " " & $aMonitor[2] & "x" & $aMonitor[3] & _
                     ", the window at " & $aPos[0] & "," & $aPos[1] & " " & $aPos[2] & "x" & $aPos[3] & @CRLF)
        _ProofDump($iMidX, Int($aMarker[1]))
    EndIf
    _TCheck($bFrame, "the frame of the window is drawn on monitor " & $iMonitor)

    If $sSide = "" Then Return True

    Local $aEdge = _GetVisibleSliverRect($aMarker, $sSide, $g_iVisibleEdgePixels * $g_fScale)
    Local $bEdge = False
    For $i = 0 To 1
        ; The strip is at least two pixels wide, so one of the two pixels from
        ; its middle on lies completely in it, whatever fraction it starts at
        If $sSide = $POS_LEFT Or $sSide = $POS_RIGHT Then
            $bEdge = $bEdge Or _ProofNear(_ProofPixel(Int($aEdge[0] + $aEdge[2] / 2) + $i, $iMidY), $COLOR_MARKER_EDGE)
        Else
            $bEdge = $bEdge Or _ProofNear(_ProofPixel($iMidX, Int($aEdge[1] + $aEdge[3] / 2) + $i), $COLOR_MARKER_EDGE)
        EndIf
    Next
    If Not $bEdge Then
        ConsoleWrite("[pixel] marker " & $aMarker[0] & "," & $aMarker[1] & " " & $aMarker[2] & "x" & $aMarker[3] & _
                     "   strip " & $aEdge[0] & "," & $aEdge[1] & " " & $aEdge[2] & "x" & $aEdge[3] & @CRLF)
        _ProofDump(Int($aEdge[0] + $aEdge[2] / 2), Int($aEdge[1] + $aEdge[3] / 2))
    EndIf
    _TCheck($bEdge, "the visible edge is drawn at the " & $sSide & " side of the window")
    Return True
EndFunc

; Checks that nothing shows through the marker of a window that lies in its
; monitor. The fill of the marker is translucent, and the number of the
; monitor sits in the corner a window takes when it lies top left. Every
; second pixel of the marker's inside has to show the fill over the bare
; monitor.
Func _ProofCheckMarkerHides($iMonitor, $iCurrent)
    Local $aMarker = _ProofMarker($iMonitor, "")
    If Not IsArray($aMarker) Then Return _TCheck(False, "the slider window has a position")

    Local $iBase = $COLOR_WIN11_MONITOR
    If $iMonitor = $iCurrent Then $iBase = $COLOR_WIN11_SELECTED
    Local $iFill = _ProofBlend($COLOR_MARKER_IN_FILL, $iBase)

    ; Free of the frame of the marker and of the rounded corner of the monitor
    Local $iBad = 0
    Local $sFirst = ""
    For $iY = Int($aMarker[1]) + 8 To Int($aMarker[1] + $aMarker[3]) - 3 Step 2
        For $iX = Int($aMarker[0]) + 8 To Int($aMarker[0] + $aMarker[2]) - 3 Step 2
            If Not _ProofNear(_ProofPixel($iX, $iY), $iFill) Then
                $iBad += 1
                If $sFirst = "" Then $sFirst = $iX & "," & $iY
            EndIf
        Next
    Next
    If $iBad > 0 Then
        ConsoleWrite("[pixel] " & $iBad & " pixel(s) inside the marker of the window show something else, " & _
                     "the first at " & $sFirst & @CRLF)
    EndIf
    Return _TCheck($iBad = 0, "nothing shows through the marker of the window")
EndFunc

; True when two drawn edges lie on top of each other.
Func _ProofSameEdge($iEdgeA, $iEdgeB)
    Return Abs($iEdgeA - $iEdgeB) <= 1
EndFunc

; Two monitors that lie next to each other: drawn joined, or with nothing
; but background between them.
Func _ProofCheckJoin($iFirst, $iSecond, $bGap)
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return _TCheck(False, "the visualizer builds a layout")

    Local $iFirstRight = $aRects[$iFirst][0] + $aRects[$iFirst][2]
    Local $iFirstBottom = $aRects[$iFirst][1] + $aRects[$iFirst][3]
    If Not $bGap Then
        ; Either of the two can be the one above or to the left of the other
        Local $bJoined = _ProofSameEdge($iFirstRight, $aRects[$iSecond][0]) Or _
            _ProofSameEdge($aRects[$iSecond][0] + $aRects[$iSecond][2], $aRects[$iFirst][0]) Or _
            _ProofSameEdge($iFirstBottom, $aRects[$iSecond][1]) Or _
            _ProofSameEdge($aRects[$iSecond][1] + $aRects[$iSecond][3], $aRects[$iFirst][1])
        If Not $bJoined Then
            ; The desk data puts a gap where the check expects a shared edge
            ConsoleWrite("[pixel] monitor " & $iFirst & ": " & $aRects[$iFirst][0] & "," & $aRects[$iFirst][1] & " " & _
                         $aRects[$iFirst][2] & "x" & $aRects[$iFirst][3] & "   monitor " & $iSecond & ": " & _
                         $aRects[$iSecond][0] & "," & $aRects[$iSecond][1] & " " & $aRects[$iSecond][2] & "x" & _
                         $aRects[$iSecond][3] & @CRLF)
        EndIf
        Return _TCheck($bJoined, "monitor " & $iSecond & " joins monitor " & $iFirst & " without a gap")
    EndIf

    Local $iColor = _ProofPixel(Int(($iFirstRight + $aRects[$iSecond][0]) / 2), _
                                Int($aRects[$iSecond][1] + $aRects[$iSecond][3] / 2))
    Return _TCheck(_ProofNear($iColor, $COLOR_WIN11_BG), _
                   "the gap between monitor " & $iFirst & " and monitor " & $iSecond & " is drawn empty")
EndFunc

; Checks that an edge of a drawn monitor shows nothing but the monitor. A
; shadow is drawn two pixels below and right of its monitor, so where another
; monitor joins it there the shadow of that one must not darken it.
Func _ProofCheckSeam($iMonitor, $sSide)
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return _TCheck(False, "the visualizer builds a layout")

    Local $iX = Int($aRects[$iMonitor][0] + $aRects[$iMonitor][2] / 2)
    Local $iY = Int($aRects[$iMonitor][1] + $aRects[$iMonitor][3] / 2)
    ; The third pixel row of the edge: the border pens of the edge cover the
    ; first two, a shadow still reaches here
    Switch $sSide
        Case $POS_TOP
            $iY = Int($aRects[$iMonitor][1]) + 2
        Case $POS_BOTTOM
            $iY = Int($aRects[$iMonitor][1] + $aRects[$iMonitor][3]) - 2
        Case $POS_LEFT
            $iX = Int($aRects[$iMonitor][0]) + 2
        Case Else
            $iX = Int($aRects[$iMonitor][0] + $aRects[$iMonitor][2]) - 2
    EndSwitch

    Local $iExpected = $COLOR_WIN11_MONITOR
    If $iMonitor = $g_iCurrentScreenNumber Then $iExpected = $COLOR_WIN11_SELECTED
    Return _ProofShows($iX, $iY, $iExpected, _
                       "the " & $sSide & " edge of monitor " & $iMonitor & " is drawn without a shadow")
EndFunc

; Moves the slider window to where the app parks it at a side: off the
; monitor except for the visible edge.
Func _ProofParkWindow($iMonitor, $sSide)
    Local $aSize = WinGetPos($g_hMainGUI)
    Local $iX = $g_aMonitors[$iMonitor][2] + 700
    Local $iY = $g_aMonitors[$iMonitor][3] + 300
    Switch $sSide
        Case $POS_LEFT
            $iX = $g_aMonitors[$iMonitor][2] - $aSize[2] + $g_iVisibleEdgePixels
        Case $POS_RIGHT
            $iX = $g_aMonitors[$iMonitor][2] + $g_aMonitors[$iMonitor][0] - $g_iVisibleEdgePixels
        Case $POS_BOTTOM
            $iY = $g_aMonitors[$iMonitor][3] + $g_aMonitors[$iMonitor][1] - $g_iVisibleEdgePixels
    EndSwitch
    WinMove($g_hMainGUI, "", $iX, $iY)
EndFunc

; Draws one desk with the slider window on it, checks it and writes the
; image. An empty $sSide leaves the window in the monitor at the given
; position; otherwise the window is parked at that side of the monitor.
Func _ProofRender($sName, $aDesk, $aScales, $iCurrent, $iWindowX, $iWindowY, $sSide)
    _ProofUseDesk($aDesk, $aScales)
    If $sSide = "" Then
        WinMove($g_hMainGUI, "", $iWindowX, $iWindowY)
    Else
        _ProofParkWindow($iCurrent, $sSide)
    EndIf
    $g_iCurrentScreenNumber = $iCurrent
    $g_iHoveredMonitor = 0
    $g_bWindowIsOut = ($sSide <> "")
    $g_sWindowIsAt = $POS_CENTER
    If $g_bWindowIsOut Then $g_sWindowIsAt = $sSide

    _DrawVisualization()
    ConsoleWrite("layout " & $sName & ": " & $aDesk[0][0] & " monitor(s), 1 monitor pixel = " & _
                 Round($g_fScale, 4) & " image pixels" & @CRLF)
    _ProofCheckMonitors($iCurrent)
    _ProofCheckMarker($iCurrent, $sSide)
    If $sSide = "" Then _ProofCheckMarkerHides($iCurrent, $iCurrent)
    Return _ProofSave($sName)
EndFunc
