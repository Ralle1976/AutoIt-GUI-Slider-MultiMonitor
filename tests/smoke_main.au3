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

 The third label is the status line, "Bereit" in green once the app has
 started. An image of the window had every button and no status line, and
 the smoke said nothing - it had only looked for buttons. The line is read
 for its green pixel now; some of them are compared with the screen.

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
; The status line, the third label of the window (MainWindow.au3)
Global Const $SMOKE_MAIN_STATUS[4] = [0.025, 0.9, 0.95, 0.0667]
Global Const $SMOKE_STATUS_GREEN = 30       ; green pixel the status line needs at least
Global Const $SMOKE_STATUS_POINTS = 5       ; green pixel of the image that are compared with the screen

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

; True for a pixel of the status line in its green: the colour of "Bereit"
; and of every shade of it on the background of the window. Not the grey
; of the labels above, not the white of a button, not the yellow and the
; blue of the other states of the line.
Func _SmokeIsGreen($aColor)
    If Not IsArray($aColor) Then Return False
    Return $aColor[1] >= 0x70 And $aColor[1] - $aColor[0] >= 0x40 And $aColor[1] - $aColor[2] >= 0x40
EndFunc

; What an image of the main window shows in its status line: $iGreen gets
; the number of green pixel in the rectangle of the label. Returns
; $SMOKE_STATUS_POINTS of them, x and y in the image, spread over the
; line - or one point at -1,-1 when the image could not be read or has
; another size than the window.
Func _SmokeStatusInImage($hWnd, $sName, ByRef $iGreen)
    Local $aNone[1][2] = [[-1, -1]]
    $iGreen = 0
    Local $hImage = _GDIPlus_ImageLoadFromFile($SMOKE_PROOF_DIR & "\" & $sName & ".png")
    If $hImage = 0 Then Return $aNone
    Local $aClient = _SmokeMainClient($hWnd, _GDIPlus_ImageGetWidth($hImage), _GDIPlus_ImageGetHeight($hImage))
    If $aClient[2] = 0 Then
        _GDIPlus_BitmapDispose($hImage)
        Return $aNone
    EndIf

    Local $iLeft = Int($aClient[0] + $SMOKE_MAIN_STATUS[0] * $aClient[2])
    Local $iTop = Int($aClient[1] + $SMOKE_MAIN_STATUS[1] * $aClient[3])
    Local $iRight = Int($aClient[0] + ($SMOKE_MAIN_STATUS[0] + $SMOKE_MAIN_STATUS[2]) * $aClient[2])
    Local $iBottom = Int($aClient[1] + ($SMOKE_MAIN_STATUS[1] + $SMOKE_MAIN_STATUS[3]) * $aClient[3])

    ; The green pixel, each as one number: x times 100000 plus y
    Local $aGreen[256]
    Local $iColumn = 0, $iRow = 0
    For $iRow = $iTop To $iBottom - 1
        For $iColumn = $iLeft To $iRight - 1
            If _SmokeIsGreen(_SmokeImagePixel($hImage, $iColumn, $iRow)) Then
                If $iGreen >= UBound($aGreen) Then ReDim $aGreen[UBound($aGreen) + 256]
                $aGreen[$iGreen] = $iColumn * 100000 + $iRow
                $iGreen += 1
            EndIf
        Next
    Next
    _GDIPlus_BitmapDispose($hImage)
    If $iGreen = 0 Then Return $aNone

    Local $aPoints[$SMOKE_STATUS_POINTS][2]
    Local $iValue = 0, $i = 0
    For $i = 0 To $SMOKE_STATUS_POINTS - 1
        $iValue = $aGreen[Int($i * $iGreen / $SMOKE_STATUS_POINTS)]
        $aPoints[$i][0] = Int($iValue / 100000)
        $aPoints[$i][1] = $iValue - $aPoints[$i][0] * 100000
    Next
    Return $aPoints
EndFunc

; A check that an image of the main window shows its status line: enough
; green pixel in the rectangle of the label. Says where the label lies
; and what it says - for the case the line is missing.
Func _SmokeCheckStatus($hWnd, $sName, $iGreen, $aPoints)
    Local $sID = "[CLASS:Static;INSTANCE:3]"
    Local $aRect = ControlGetPos($hWnd, "", $sID)
    If IsArray($aRect) Then
        ConsoleWrite("[info] " & $sName & ".png: the status label lies at " & $aRect[0] & "," & $aRect[1] & " " & _
                     $aRect[2] & "x" & $aRect[3] & " in the window and says '" & ControlGetText($hWnd, "", $sID) & "'" & @CRLF)
    EndIf
    If Not IsArray($aPoints) Then Return _TCheck(False, $sName & ": the status line could not be read in the image")
    If $aPoints[0][0] < 0 Then Return _TCheck(False, $sName & ": the status line could not be read in the image")

    ConsoleWrite("[info] " & $sName & ".png: " & $iGreen & " green pixel in the status line, " & $SMOKE_STATUS_GREEN & " needed" & @CRLF)
    Return _TCheck($iGreen >= $SMOKE_STATUS_GREEN, $sName & ": the image shows the status line of the main window")
EndFunc

; What the screen shows where the image of the main window shows green
; pixel of its status line. A check that passes when the screen is green
; at most of the points; one that fails when the screen shows the
; background of the window at most of them; a line of information
; otherwise.
Func _SmokeStatusOnScreen($hWnd, $sName, $aPoints)
    If Not IsArray($aPoints) Then Return
    If $aPoints[0][0] < 0 Then Return
    Local $aPos = WinGetPos($hWnd)
    If Not IsArray($aPos) Then Return

    Local $iTotal = UBound($aPoints)
    Local $iSame = 0, $iBare = 0, $i = 0, $aColor = 0
    For $i = 0 To $iTotal - 1
        $aColor = _SmokeScreenPixel($aPos[0] + $aPoints[$i][0], $aPos[1] + $aPoints[$i][1])
        If _SmokeIsGreen($aColor) Then
            $iSame += 1
        ElseIf _SmokeSameColor($aColor, _SmokeColor(0x2B, 0x2B, 0x2B)) Then
            $iBare += 1
        EndIf
    Next

    Local $sSeen = "the screen is green at " & $iSame & " of " & $iTotal & " points that are green in the image, the background at " & $iBare
    If $iSame * 2 > $iTotal Then Return _TCheck(True, $sName & ": the main window shows its status line on screen (" & $sSeen & ")")
    If $iBare * 2 > $iTotal Then Return _TCheck(False, $sName & ": the main window shows no status line on screen (" & $sSeen & ")")
    ConsoleWrite("[info] " & $sName & ": the screen was not compared - " & $sSeen & @CRLF)
EndFunc

; What the screen shows under the status line of a window: green,
; background and other pixel, read at every fourth pixel. A line of
; information, no check.
Func _SmokeStatusUnder($hWnd, $sName)
    Local $aPos = WinGetPos($hWnd)
    If Not IsArray($aPos) Then Return

    Local $iLeft = Int($aPos[0] + 0.02 * $aPos[2]), $iRight = Int($aPos[0] + 0.98 * $aPos[2])
    Local $iTop = Int($aPos[1] + 0.89 * $aPos[3]), $iBottom = Int($aPos[1] + 0.98 * $aPos[3])
    Local $iGreen = 0, $iBare = 0, $iOther = 0, $iNone = 0, $iX = 0, $iY = 0, $aColor = 0
    For $iY = $iTop To $iBottom Step 4
        For $iX = $iLeft To $iRight Step 4
            $aColor = _SmokeScreenPixel($iX, $iY)
            If Not IsArray($aColor) Then
                $iNone += 1
            ElseIf _SmokeIsGreen($aColor) Then
                $iGreen += 1
            ElseIf _SmokeSameColor($aColor, _SmokeColor(0x2B, 0x2B, 0x2B)) Then
                $iBare += 1
            Else
                $iOther += 1
            EndIf
        Next
    Next
    ConsoleWrite("[info] " & $sName & ": the screen under the status line: " & $iGreen & " green, " & $iBare & _
                 " background, " & $iOther & " other, " & $iNone & " unread pixel" & @CRLF)
EndFunc

; Why an image shows no status line: whether the label is visible and
; enabled, and what the screen shows under the line - as the app made it,
; after the line got its text from outside, and after the window was asked
; to draw again. Lines of information, no check.
Func _SmokeStatusWhy($hWnd, $sName)
    Local $sID = "[CLASS:Static;INSTANCE:3]"
    ConsoleWrite("[info] " & $sName & ": the status label is visible " & ControlCommand($hWnd, "", $sID, "IsVisible") & _
                 ", enabled " & ControlCommand($hWnd, "", $sID, "IsEnabled") & @CRLF)
    _SmokeStatusUnder($hWnd, $sName & ", as the app made it")
    ControlSetText($hWnd, "", $sID, "Bereit")
    Sleep(400)
    _SmokeStatusUnder($hWnd, $sName & ", text set from outside")
    _SmokeRepaint($hWnd)
    Sleep(400)
    _SmokeStatusUnder($hWnd, $sName & ", after the request to draw again")
EndFunc
