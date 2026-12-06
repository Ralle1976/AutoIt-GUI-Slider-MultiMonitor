#cs ----------------------------------------------------------------------------
 Repaint of the visualizer, asked in this process

 Windows asks a window to draw its background again when another window
 stopped covering it: WM_ERASEBKGND, with the device context to draw into.
 The visualizer keeps no image of its own in its window - what it shows is
 a copy of its back buffer, made at the end of every frame - so it answers
 the request by drawing that copy into that context
 (_OnVisualizerEraseBkgnd in Visualization.au3).

 Here the handler gets a memory context the size of the window, filled with
 a colour the map does not use: an image of the window has to be in it
 afterwards. The handler is called directly, so nothing depends on timing.
 The image of the compiled app does: it is taken after its request, and it
 showed the map in a gate although the app had no handler - the window had
 been drawn again by then (smoke_capture.au3).

 The second call comes in the middle of a frame: the back buffer is cleared
 first, as every frame begins. An image of the compiled app from a gate
 showed such a half frame - title and monitors, no marker, no legend, no
 info button - the handler had drawn the back buffer while it was being
 drawn. The last complete frame has to come out instead.

 Used by capture_proof.au3 (live).
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include <WinAPI.au3>
#include "../SliderSystem.au3"
#include "assert.au3"

; Asks the visualizer to draw itself again, the way Windows does, into a
; memory context - and reads what came into it: at a grid of 20 by 14 points
; an image of the window and the context. $sWhen names the moment in the log.
; $bMidFrame clears the back buffer first, as at the start of every frame:
; the context has to show the last complete frame then, not the empty buffer.
Func _ProofRepaint($sWhen, $bMidFrame)
    Local $aWindow = WinGetClientSize($g_hVisualizerGUI)
    If Not IsArray($aWindow) Then Return _TCheck(False, "live: the visualizer window has a size")

    ; The image the context has to show, and what the check is called
    Local $hExpected = $g_hBitmap
    Local $sShown = "the back buffer"
    Local $sCheck = "live: asked to draw itself again, the visualizer draws the map into the request"
    If $bMidFrame Then
        _GDIPlus_GraphicsClear($g_hBackBuffer, $COLOR_WIN11_BG)
        $hExpected = $g_hPresentBitmap
        $sShown = "the last complete frame"
        $sCheck = "live: asked to draw itself again in the middle of a frame, the visualizer shows its last complete frame"
    EndIf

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
    Local $iOpaque = 0, $iShown = 0, $iCleared = 0, $iX = 0, $iY = 0, $iBuffer = 0, $iContext = 0
    Local $iRow = 0, $iColumn = 0
    For $iRow = 0 To 13
        For $iColumn = 0 To 19
            $iX = Int(($iColumn + 0.5) * $aWindow[0] / 20)
            $iY = Int(($iRow + 0.5) * $aWindow[1] / 14)
            $iBuffer = _GDIPlus_BitmapGetPixel($hExpected, $iX, $iY)
            ; A translucent pixel blends with what lies below it; an opaque
            ; one has to come out as it is
            If BitAND(BitShift($iBuffer, 24), 0xFF) <> 0xFF Then ContinueLoop
            $iOpaque += 1
            $iContext = _GDIPlus_BitmapGetPixel($hDrawn, $iX, $iY)
            If Abs(BitAND($iBuffer, 0xFFFFFF) - BitAND($iContext, 0xFFFFFF)) <= 2 Then $iShown += 1
            ; In the middle of a frame: how much of the frame the back buffer
            ; lacks - it says that the empty buffer was really asked for
            If $bMidFrame And _GDIPlus_BitmapGetPixel($g_hBitmap, $iX, $iY) <> $iBuffer Then $iCleared += 1
        Next
    Next
    _GDIPlus_BitmapDispose($hDrawn)
    _WinAPI_SelectObject($hMemoryDC, $hPrevious)
    _WinAPI_DeleteObject($hBitmap)
    _WinAPI_DeleteDC($hMemoryDC)
    _WinAPI_ReleaseDC($g_hVisualizerGUI, $hWindowDC)

    ; The frame is drawn again - directly, not through the update: nothing
    ; changed since the last frame, and the update leaves a picture it drew
    ; before. So back buffer and window are whole
    If $bMidFrame Then _DrawVisualization()

    Local $sInfo = "[info] repaint " & $sWhen & ": the handler answered " & $iAnswer & ", " & $iShown & " of " & $iOpaque & _
                   " opaque points of the grid show " & $sShown
    If $bMidFrame Then $sInfo &= ", the back buffer differs from it at " & $iCleared & " points"
    ConsoleWrite($sInfo & @CRLF)

    Local $bWhole = $iOpaque >= 100 And $iShown >= $iOpaque - 14
    If $bMidFrame And $iCleared < 10 Then $bWhole = False
    _TCheck($bWhole, $sCheck)
EndFunc
