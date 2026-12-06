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

 The pixels are compared channel by channel. A colour read from a bitmap
 comes back as 4294902015 (Int64), the literal 0xFFFF00FF is -65281 (Int32)
 in AutoIt 3.3.18: compared as whole values, they are never equal. The
 first version of this proof compared them whole and failed on the machine
 of the gate with the colour in the pixel.

 Used by capture_proof.au3 (live).
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include "../SliderSystem.au3"
#include "assert.au3"

Global Const $PROOF_REST_COLOR = 0xFFFF00FF     ; a colour the map does not use
Global Const $PROOF_REST_UPDATES = 20

; A pixel of a bitmap of the visualizer; -1 when it was not read. A pixel
; that was not read must not pass for a colour.
Func _ProofBufferPixel($hBitmap, $iX, $iY)
    Local $iColor = _GDIPlus_BitmapGetPixel($hBitmap, $iX, $iY)
    If @error Then Return -1
    Return $iColor
EndFunc

; A pixel as text, for a line that explains a failed check
Func _ProofColorText($iColor)
    If $iColor = -1 Then Return "not read"
    Return Hex($iColor, 8)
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

; Puts the colour of this proof into a pixel of both bitmaps. The UDF has no
; function for that, so GdipBitmapSetPixel is called directly. True when both
; calls went through and both pixels show the colour afterwards.
Func _ProofDotPut($iX, $iY)
    Local $aBack = DllCall($__g_hGDIPDll, "int", "GdipBitmapSetPixel", "handle", $g_hBitmap, "int", $iX, "int", $iY, _
                          "uint", $PROOF_REST_COLOR)
    Local $iBackError = @error
    Local $aPresent = DllCall($__g_hGDIPDll, "int", "GdipBitmapSetPixel", "handle", $g_hPresentBitmap, "int", $iX, _
                              "int", $iY, "uint", $PROOF_REST_COLOR)
    Local $iPresentError = @error

    ; -1: the call did not go through, there is no status to read
    Local $iBackStatus = -1, $iPresentStatus = -1
    If $iBackError = 0 Then $iBackStatus = $aBack[0]
    If $iPresentError = 0 Then $iPresentStatus = $aPresent[0]

    Local $bSet = ($iBackError = 0 And $iPresentError = 0 And $iBackStatus = 0 And $iPresentStatus = 0)
    If Not $bSet Then
        ConsoleWrite("[info] dot: set pixel, back buffer status " & $iBackStatus & " error " & $iBackError & _
                     ", present copy status " & $iPresentStatus & " error " & $iPresentError & @CRLF)
    EndIf
    Return $bSet And _ProofDotShown($iX, $iY)
EndFunc

; Says what both bitmaps show at a pixel, for a check that failed
Func _ProofDotInfo($iX, $iY)
    ConsoleWrite("[info] dot at " & $iX & "," & $iY & " of " & _GDIPlus_ImageGetWidth($g_hBitmap) & "x" & _
                 _GDIPlus_ImageGetHeight($g_hBitmap) & ": back buffer " & _
                 _ProofColorText(_ProofBufferPixel($g_hBitmap, $iX, $iY)) & ", present copy " & _
                 _ProofColorText(_ProofBufferPixel($g_hPresentBitmap, $iX, $iY)) & @CRLF)
EndFunc

; A check on the pixel of this proof. When it fails, a line before it says
; what both bitmaps show there.
Func _ProofCheckDot($bCondition, $sName, $iX, $iY)
    If Not $bCondition Then _ProofDotInfo($iX, $iY)
    Return _TCheck($bCondition, $sName)
EndFunc

Func _ProofFrameAtRest()
    ; The picture without a hovered monitor
    _OnVisualizerMouseLeave($g_hVisualizerGUI, 0, 0, 0)

    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return _TCheck(False, "live: the visualizer builds a layout for this desk")

    ; The middle of the first monitor, in pixels of the window
    Local $iX = Int(($aRects[1][0] + $aRects[1][2] / 2) * $g_fVisFactor)
    Local $iY = Int(($aRects[1][1] + $aRects[1][3] / 2) * $g_fVisFactor)

    _ProofCheckDot(_ProofDotPut($iX, $iY), "live: a colour no frame draws is put into both bitmaps of the visualizer", _
                   $iX, $iY)
    For $i = 1 To $PROOF_REST_UPDATES
        _UpdateVisualization()
    Next
    _ProofCheckDot(_ProofDotShown($iX, $iY), "live: at rest, " & $PROOF_REST_UPDATES & " updates draw no frame", $iX, $iY)

    ; The mouse over that monitor: the way Windows tells the window
    _OnVisualizerMouseMove($g_hVisualizerGUI, 0, 0, BitOR($iX, BitShift($iY, -16)))
    _ProofCheckDot($g_iHoveredMonitor <> 0 And Not _ProofDotShown($iX, $iY), _
                   "live: the mouse over a monitor makes the update draw the pixel away", $iX, $iY)

    _OnVisualizerMouseLeave($g_hVisualizerGUI, 0, 0, 0)
    _ProofDotPut($iX, $iY)
    For $i = 1 To $PROOF_REST_UPDATES
        _UpdateVisualization()
    Next
    _ProofCheckDot(_ProofDotShown($iX, $iY), _
                   "live: after the change, " & $PROOF_REST_UPDATES & " updates at rest draw no frame", $iX, $iY)

    ; The pixel of this proof is drawn away: the window is whole again
    _DrawVisualization()
EndFunc
