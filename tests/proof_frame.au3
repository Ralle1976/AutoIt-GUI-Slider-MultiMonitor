#cs ----------------------------------------------------------------------------
 A frame of the visualizer at rest

 The visualizer draws a frame only when the key of the frame changed
 (VisualizationFrame.au3). Before, every update drew one: nearly ten frames
 a second of a picture that stayed the same, 5 to 7 per cent of one core of
 the compiled app at rest.

 Nothing in the picture tells whether a frame was just drawn, so the colour
 of this proof is put into one pixel of both bitmaps - the middle of the
 first monitor. Updates that change nothing have to leave it there, the
 mouse over that monitor has to draw it away, and updates after that have
 to leave it there again.

 Used by capture_proof.au3 (live).
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include "../SliderSystem.au3"
#include "assert.au3"

Global Const $PROOF_REST_COLOR = 0xFFFF00FF     ; a colour the map does not use
Global Const $PROOF_REST_UPDATES = 20

; A pixel of a bitmap of the visualizer, as 0xAARRGGBB; -1 when it was not
; read. A pixel that was not read must not pass for a colour.
Func _ProofBufferPixel($hBitmap, $iX, $iY)
    Local $iColor = _GDIPlus_BitmapGetPixel($hBitmap, $iX, $iY)
    If @error Then Return -1
    Return $iColor
EndFunc

; True when a pixel shows the colour of this proof: red, green and blue
Func _ProofIsRestColor($iColor)
    Return BitAND($iColor, 0xFFFFFF) = 0xFF00FF
EndFunc

; True when a pixel shows the colour of this proof in both bitmaps: the back
; buffer, and the copy the window shows.
Func _ProofDotShown($iX, $iY)
    Return _ProofIsRestColor(_ProofBufferPixel($g_hBitmap, $iX, $iY)) And _
           _ProofIsRestColor(_ProofBufferPixel($g_hPresentBitmap, $iX, $iY))
EndFunc

; PROBE: puts the colour of this proof into a pixel of one bitmap, two ways,
; and logs what each one left in the pixel
Func _ProofDotProbe($hBitmap, $sName, $iX, $iY)
    Local $aSet = DllCall($__g_hGDIPDll, "int", "GdipBitmapSetPixel", "handle", $hBitmap, "int", $iX, "int", $iY, _
                          "uint", $PROOF_REST_COLOR)
    Local $iSetError = @error
    Local $iAfterSet = _ProofBufferPixel($hBitmap, $iX, $iY)

    Local $hGraphics = _GDIPlus_ImageGetGraphicsContext($hBitmap)
    Local $iGraphicsError = @error
    Local $iAfterFill = -2
    If $hGraphics <> 0 Then
        Local $hBrush = _GDIPlus_BrushCreateSolid($PROOF_REST_COLOR)
        _GDIPlus_GraphicsFillRect($hGraphics, $iX, $iY, 1, 1, $hBrush)
        _GDIPlus_BrushDispose($hBrush)
        $iAfterFill = _ProofBufferPixel($hBitmap, $iX, $iY)
        _GDIPlus_GraphicsDispose($hGraphics)
    EndIf

    ConsoleWrite("[info] dot probe, " & $sName & ", at " & $iX & "," & $iY & " of " & _
                 _GDIPlus_ImageGetWidth($hBitmap) & "x" & _GDIPlus_ImageGetHeight($hBitmap) & _
                 ", format " & Hex(_GDIPlus_ImageGetPixelFormat($hBitmap), 8) & _
                 ": set pixel, status " & $aSet[0] & ", error " & $iSetError & ", left " & Hex($iAfterSet, 8) & _
                 "; filled pixel through a graphics of its own, error " & $iGraphicsError & _
                 ", left " & Hex($iAfterFill, 8) & @CRLF)
EndFunc

Func _ProofFrameAtRest()
    ; The picture without a hovered monitor
    _OnVisualizerMouseLeave($g_hVisualizerGUI, 0, 0, 0)

    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return _TCheck(False, "live: the visualizer builds a layout for this desk")

    ; The middle of the first monitor, in pixels of the window
    Local $iX = Int(($aRects[1][0] + $aRects[1][2] / 2) * $g_fVisFactor)
    Local $iY = Int(($aRects[1][1] + $aRects[1][3] / 2) * $g_fVisFactor)

    _ProofDotProbe($g_hBitmap, "back buffer", $iX, $iY)
    _ProofDotProbe($g_hPresentBitmap, "present copy", $iX, $iY)
    _TCheck(_ProofDotShown($iX, $iY), "live: a colour no frame draws is put into both bitmaps of the visualizer")
    For $i = 1 To $PROOF_REST_UPDATES
        _UpdateVisualization()
    Next
    _TCheck(_ProofDotShown($iX, $iY), "live: at rest, " & $PROOF_REST_UPDATES & " updates draw no frame")

    ; The mouse over that monitor: the way Windows tells the window
    _OnVisualizerMouseMove($g_hVisualizerGUI, 0, 0, BitOR($iX, BitShift($iY, -16)))
    _TCheck($g_iHoveredMonitor <> 0 And Not _ProofDotShown($iX, $iY), _
            "live: the mouse over a monitor makes the update draw the pixel away")

    _OnVisualizerMouseLeave($g_hVisualizerGUI, 0, 0, 0)
    _ProofDotProbe($g_hBitmap, "back buffer, again", $iX, $iY)
    _ProofDotProbe($g_hPresentBitmap, "present copy, again", $iX, $iY)
    For $i = 1 To $PROOF_REST_UPDATES
        _UpdateVisualization()
    Next
    _TCheck(_ProofDotShown($iX, $iY), "live: after the change, " & $PROOF_REST_UPDATES & " updates at rest draw no frame")

    ; The pixel of this proof is drawn away: the window is whole again
    _DrawVisualization()
EndFunc
