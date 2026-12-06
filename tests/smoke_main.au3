#cs ----------------------------------------------------------------------------
 The image of the main window, read

 The main window of the app has five buttons on a dark background. An
 image of it is read for them: the face of a button is light, the
 background is not. A gate once pushed an image of this window that had
 its two labels and not one button, and the smoke said nothing - it had
 only looked whether the image was black.

 The window is put into the image the plain way (the flag of
 _SmokeCapture): in thirty images of five starts of the app on one
 machine, the flag for the full content showed not all of the buttons in
 nine, the plain way in none, and the screen showed the left button in
 all thirty. Why that flag does so was not found.

 The share of the face a button needs leaves room for its text: measured
 on images of the whole window, 84 to 96 of the 100 points were face.

 Used by exe_smoke.au3.
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include "assert.au3"
#include "smoke_capture.au3"

; The five buttons of the main window, in the order it builds them: x, y,
; width and height as a share of its client area (MainWindow.au3)
Global Const $SMOKE_MAIN_BUTTONS[5][4] = [[0.025, 0.2667, 0.15, 0.1333], _
                                          [0.425, 0.2667, 0.15, 0.1333], _
                                          [0.825, 0.2667, 0.15, 0.1333], _
                                          [0.425, 0.4333, 0.15, 0.1333], _
                                          [0.375, 0.6333, 0.25, 0.1]]
Global Const $SMOKE_FACE_MIN = 0xC0       ; every part of the face of a button is at least this
Global Const $SMOKE_FACE_POINTS = 50      ; of 100 points of a button have to be face
; A point on the face of the left button, away from its glyph
Global Const $SMOKE_MAIN_POINT[2] = [0.04, 0.28]

; True for the face of a button: a light colour.
Func _SmokeIsFace($aColor)
    If Not IsArray($aColor) Then Return False
    Return $aColor[0] >= $SMOKE_FACE_MIN And $aColor[1] >= $SMOKE_FACE_MIN And $aColor[2] >= $SMOKE_FACE_MIN
EndFunc

; Where the client area of a window lies in its image: x, y, width and
; height. Width 0 when the window has no position, or when the image has
; another size than the window.
Func _SmokeMainClient($hWnd, $iWidth, $iHeight)
    Local $aClient[4] = [0, 0, 0, 0]
    Local $aPos = WinGetPos($hWnd)
    Local $aSize = WinGetClientSize($hWnd)
    If Not IsArray($aPos) Then Return $aClient
    If Not IsArray($aSize) Then Return $aClient
    If $aPos[2] <> $iWidth Or $aPos[3] <> $iHeight Then Return $aClient

    $aClient[0] = Int(($iWidth - $aSize[0]) / 2)
    $aClient[1] = Int(($iHeight - $aSize[1]) / 2)
    $aClient[2] = $aSize[0]
    $aClient[3] = $aSize[1]
    Return $aClient
EndFunc

; How many of 100 points of an image lie on the face of a button: a grid
; of 10 by 10 over the rectangle of the button.
Func _SmokeFacePoints($hImage, $aClient, $iButton)
    Local $iLeft = $aClient[0] + $SMOKE_MAIN_BUTTONS[$iButton][0] * $aClient[2]
    Local $iTop = $aClient[1] + $SMOKE_MAIN_BUTTONS[$iButton][1] * $aClient[3]
    Local $iWidth = $SMOKE_MAIN_BUTTONS[$iButton][2] * $aClient[2]
    Local $iHeight = $SMOKE_MAIN_BUTTONS[$iButton][3] * $aClient[3]

    Local $iLight = 0, $aColor = 0
    For $iRow = 0 To 9
        For $iColumn = 0 To 9
            $aColor = _SmokeImagePixel($hImage, Int($iLeft + ($iColumn + 0.5) * $iWidth / 10), _
                                       Int($iTop + ($iRow + 0.5) * $iHeight / 10))
            If _SmokeIsFace($aColor) Then $iLight += 1
        Next
    Next
    Return $iLight
EndFunc

; A check that an image of the main window shows its five buttons: every
; one of them has a light face on a share of its rectangle.
Func _SmokeCheckButtons($hWnd, $sName)
    Local $sPath = $SMOKE_PROOF_DIR & "\" & $sName & ".png"
    Local $hImage = _GDIPlus_ImageLoadFromFile($sPath)
    If $hImage = 0 Then Return _TCheck(False, $sName & ": the image could not be read")

    Local $aClient = _SmokeMainClient($hWnd, _GDIPlus_ImageGetWidth($hImage), _GDIPlus_ImageGetHeight($hImage))
    Local $sPoints = ""
    Local $iMissing = 0
    Local $iLight = 0
    For $i = 0 To UBound($SMOKE_MAIN_BUTTONS) - 1
        $iLight = 0
        If $aClient[2] > 0 Then $iLight = _SmokeFacePoints($hImage, $aClient, $i)
        If $iLight < $SMOKE_FACE_POINTS Then $iMissing += 1
        If $i > 0 Then $sPoints &= " "
        $sPoints &= $iLight
    Next
    _GDIPlus_BitmapDispose($hImage)

    If $aClient[2] = 0 Then ConsoleWrite("[info] " & $sName & ".png: the image has another size than the window" & @CRLF)
    ConsoleWrite("[info] " & $sName & ".png: face points of the five buttons, " & $SMOKE_FACE_POINTS & _
                 " of 100 needed: " & $sPoints & @CRLF)
    Return _TCheck($iMissing = 0, $sName & ": the image shows the buttons of the main window")
EndFunc

; What the screen shows where the image of the main window shows the face
; of its left button. A check that passes when both agree; one that fails
; when the screen shows the background of the window there; a line of
; information when the screen shows something else there - and when the
; image shows no face of a button, which the check of the buttons said.
Func _SmokeMainOnScreen($hWnd, $sName)
    Local $sPath = $SMOKE_PROOF_DIR & "\" & $sName & ".png"
    Local $hImage = _GDIPlus_ImageLoadFromFile($sPath)
    If $hImage = 0 Then Return
    Local $aClient = _SmokeMainClient($hWnd, _GDIPlus_ImageGetWidth($hImage), _GDIPlus_ImageGetHeight($hImage))
    If $aClient[2] = 0 Then
        _GDIPlus_BitmapDispose($hImage)
        Return
    EndIf

    Local $iX = Int($aClient[0] + $SMOKE_MAIN_POINT[0] * $aClient[2])
    Local $iY = Int($aClient[1] + $SMOKE_MAIN_POINT[1] * $aClient[3])
    Local $aInImage = _SmokeImagePixel($hImage, $iX, $iY)
    _GDIPlus_BitmapDispose($hImage)
    If Not _SmokeIsFace($aInImage) Then
        ConsoleWrite("[info] " & $sName & ": the screen was not compared - the image shows " & _SmokeColorText($aInImage) & _
                     " at " & $iX & "," & $iY & ", no face of a button" & @CRLF)
        Return
    EndIf

    Local $aPos = WinGetPos($hWnd)
    If Not IsArray($aPos) Then Return
    Local $aOnScreen = _SmokeScreenPixel($aPos[0] + $iX, $aPos[1] + $iY)
    Local $sSeen = "the point " & $iX & "," & $iY & " of the left button: the image shows " & _SmokeColorText($aInImage) & _
                  ", the screen " & _SmokeColorText($aOnScreen)
    If _SmokeSameColor($aInImage, $aOnScreen) Then
        Return _TCheck(True, $sName & ": the main window shows its buttons on screen (" & $sSeen & ")")
    EndIf
    If _SmokeSameColor($aOnScreen, _SmokeColor(0x2B, 0x2B, 0x2B)) Then
        Return _TCheck(False, $sName & ": the main window shows no button on screen where the left button belongs (" & $sSeen & ")")
    EndIf
    ConsoleWrite("[info] " & $sName & ": the screen was not compared - " & $sSeen & @CRLF)
EndFunc
