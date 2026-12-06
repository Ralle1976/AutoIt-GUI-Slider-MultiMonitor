#cs ----------------------------------------------------------------------------
 Repaint of the visualizer, asked in this process

 Windows asks a window to draw its background again when another window
 stopped covering it: WM_ERASEBKGND, with the device context to draw into.
 The visualizer keeps no image of its own in its window - what it shows is
 the back buffer - so it answers the request by drawing the back buffer
 into that context (_OnVisualizerEraseBkgnd in Visualization.au3).

 Here the handler gets a memory context the size of the window, filled with
 a colour the map does not use: the back buffer has to be in it afterwards.
 The handler is called directly, so nothing depends on timing. The image of
 the compiled app does: it is taken after its request, and it showed the map
 in a gate although the app had no handler - the window had been drawn
 again by then (smoke_capture.au3).

 Used by capture_proof.au3 (live).
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include <WinAPI.au3>
#include "../SliderSystem.au3"
#include "assert.au3"

; Asks the visualizer to draw itself again, the way Windows does, into a
; memory context - and reads what came into it: at a grid of 20 by 14
; points the back buffer and the context.
Func _ProofRepaint()
    Local $aWindow = WinGetClientSize($g_hVisualizerGUI)
    If Not IsArray($aWindow) Then Return _TCheck(False, "live: the visualizer window has a size")

    Local $hWindowDC = _WinAPI_GetDC($g_hVisualizerGUI)
    Local $hMemoryDC = _WinAPI_CreateCompatibleDC($hWindowDC)
    Local $hBitmap = _WinAPI_CreateCompatibleBitmap($hWindowDC, $aWindow[0], $aWindow[1])
    Local $hPrevious = _WinAPI_SelectObject($hMemoryDC, $hBitmap)

    ; A colour the map does not use: a point that shows it was not drawn
    Local $hFill = _GDIPlus_GraphicsCreateFromHDC($hMemoryDC)
    _GDIPlus_GraphicsClear($hFill, 0xFFFF00FF)
    _GDIPlus_GraphicsDispose($hFill)

    Local $iAnswer = _OnVisualizerEraseBkgnd($g_hVisualizerGUI, $WM_ERASEBKGND, $hMemoryDC, 0)

    Local $hDrawn = _GDIPlus_BitmapCreateFromHBITMAP($hBitmap)
    Local $iOpaque = 0, $iShown = 0, $iX = 0, $iY = 0, $iBuffer = 0, $iContext = 0
    Local $iRow = 0, $iColumn = 0
    For $iRow = 0 To 13
        For $iColumn = 0 To 19
            $iX = Int(($iColumn + 0.5) * $aWindow[0] / 20)
            $iY = Int(($iRow + 0.5) * $aWindow[1] / 14)
            $iBuffer = _GDIPlus_BitmapGetPixel($g_hBitmap, $iX, $iY)
            ; A translucent pixel blends with what lies below it; an opaque
            ; one has to come out as it is
            If BitAND(BitShift($iBuffer, 24), 0xFF) <> 0xFF Then ContinueLoop
            $iOpaque += 1
            $iContext = _GDIPlus_BitmapGetPixel($hDrawn, $iX, $iY)
            If Abs(BitAND($iBuffer, 0xFFFFFF) - BitAND($iContext, 0xFFFFFF)) <= 2 Then $iShown += 1
        Next
    Next
    _GDIPlus_BitmapDispose($hDrawn)
    _WinAPI_SelectObject($hMemoryDC, $hPrevious)
    _WinAPI_DeleteObject($hBitmap)
    _WinAPI_DeleteDC($hMemoryDC)
    _WinAPI_ReleaseDC($g_hVisualizerGUI, $hWindowDC)

    ConsoleWrite("[info] repaint: the handler answered " & $iAnswer & ", " & $iShown & " of " & $iOpaque & _
                 " opaque points of the grid show the back buffer" & @CRLF)
    _TCheck($iOpaque >= 100 And $iShown >= $iOpaque - 14, "live: asked to draw itself again, the visualizer draws the map into the request")
EndFunc
