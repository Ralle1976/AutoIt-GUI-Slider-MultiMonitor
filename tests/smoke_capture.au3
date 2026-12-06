#cs ----------------------------------------------------------------------------
 Images of the smoke test

 Writes the content of a window to an image - through PrintWindow, so the
 screen behind it never gets into the image - and checks that the image
 shows more than black. Before the visualizer is put into an image the
 smoke asks it to draw itself again (_SmokeRepaint): the window gets its
 map by being drawn into, and it must not be left without it. The image is
 taken right after the request, so it shows the map as well when the main
 loop of the app drew again by then - who answered the request is checked
 in the process of the live proof (proof_repaint.au3). _SmokeCheckMap then
 reads the map in the image, and _SmokeOnScreen compares a point of it with
 the screen. _SmokeCheckFrame reads the info button in it, the last thing a
frame draws: an image without it shows a frame half drawn.

PrintWindow is called with one of two flags. The visualizer is taken with
the one for the full content first, as it always was; the main window the
plain way first (smoke_main.au3 says why).

Used by exe_smoke.au3.
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include <WinAPI.au3>
#include "assert.au3"
#include "smoke_tools.au3"

Global Const $SMOKE_PROOF_DIR = @ScriptDir & "\output\proof"
Global Const $SMOKE_FULL_CONTENT = 2             ; PW_RENDERFULLCONTENT
; RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN | RDW_UPDATENOW
Global Const $SMOKE_REDRAW = 0x0185
Global Const $SMOKE_MAP_MIN = 10                 ; per cent of the image the map takes at least
; A point in the flat right part of the info button, as a share of the image:
; the button lies at 460 to 560 of 600 units and 14 to 44 of 400
; (VisualizationLayout.au3), its text in its middle. Its fill: E5E5E5
Global Const $SMOKE_BUTTON[2] = [0.9167, 0.075]
; Where an image of a window must show more than black: the share of its
; width and height of five points away from the buttons
Global $SMOKE_POINTS[5][2] = [[0.2, 0.2], [0.4, 0.4], [0.8, 0.4], [0.4, 0.8], [0.8, 0.8]]

; Writes an image of a window as it is on screen: its own content only.
; $iFlag is the way of PrintWindow the image is tried first; the other
; one is the fallback.
Func _SmokeCapture($hWnd, $sName, $iFlag = $SMOKE_FULL_CONTENT)
    Local $sPath = $SMOKE_PROOF_DIR & "\" & $sName & ".png"
    Local $sWhy = "the window has no position"
    Local $sFlag = ""
    FileDelete($sPath)

    Local $aPos = WinGetPos($hWnd)
    If IsArray($aPos) Then
        $sWhy = "the window does not answer"
        ; PrintWindow waits for the window; the first way can fail on a
        ; system - the full-content flag gave a black image on some - so
        ; the other one is tried next
        If _SmokeAwake($hWnd) Then
            Local $iOther = 0
            If $iFlag = 0 Then $iOther = $SMOKE_FULL_CONTENT
            Local $aFlags[2] = [$iFlag, $iOther]
            For $i = 0 To 1
                $sFlag = "plain"
                If $aFlags[$i] = $SMOKE_FULL_CONTENT Then $sFlag = "full content"
                $sWhy = _SmokePrint($hWnd, $aFlags[$i], $aPos, $sPath)
                If $sWhy = "" Then ExitLoop
            Next
        EndIf
    EndIf
    If $sWhy <> "" Then
        ConsoleWrite("[info] " & $sName & ".png: " & $sWhy & @CRLF)
    Else
        ConsoleWrite("[info] " & $sName & ".png: drawn by PrintWindow with the " & $sFlag & " flag" & @CRLF)
    EndIf
    Return _TCheck($sWhy = "", "image written: " & $sName & ".png")
EndFunc

; Asks a window to draw itself again from nothing - what Windows asks of it
; when another window stopped covering it: background and content at once.
; True when Windows took the request.
Func _SmokeRepaint($hWnd)
    Local $aDrawn = DllCall("user32.dll", "int", "RedrawWindow", "hwnd", $hWnd, "ptr", 0, "ptr", 0, _
                            "uint", $SMOKE_REDRAW)
    If @error Then Return False
    Return $aDrawn[0] <> 0
EndFunc

; A colour: an array of its red, green and blue part, 0 to 255 each.
Func _SmokeColor($iRed, $iGreen, $iBlue)
    Local $aColor[3] = [$iRed, $iGreen, $iBlue]
    Return $aColor
EndFunc

; A pixel of an image, as a colour. 0 when the pixel was not read.
; GdipBitmapGetPixel is called directly: its value is 0xAARRGGBB by
; definition, whatever order a UDF hands it on in.
Func _SmokeImagePixel($hImage, $iX, $iY)
    Local $aPixel = DllCall($__g_hGDIPDll, "int", "GdipBitmapGetPixel", "handle", $hImage, _
                            "int", $iX, "int", $iY, "uint*", 0)
    If @error Then Return 0
    If $aPixel[0] <> 0 Then Return 0
    Return _SmokeColor(BitAND(BitShift($aPixel[4], 16), 0xFF), BitAND(BitShift($aPixel[4], 8), 0xFF), _
                       BitAND($aPixel[4], 0xFF))
EndFunc

; A pixel of the screen, as a colour. 0 when the screen could not be read.
; PixelGetColor gives its colour as 0xBBGGRR.
Func _SmokeScreenPixel($iX, $iY)
    Local $iColor = PixelGetColor($iX, $iY)
    If $iColor = -1 Then Return 0
    Return _SmokeColor(BitAND(BitShift($iColor, 16), 0xFF), BitAND(BitShift($iColor, 8), 0xFF), _
                       BitAND($iColor, 0xFF))
EndFunc

; A colour as text, RRGGBB.
Func _SmokeColorText($aColor)
    If Not IsArray($aColor) Then Return "an unknown colour"
    Return Hex($aColor[0] * 65536 + $aColor[1] * 256 + $aColor[2], 6)
EndFunc

; True for the colour of a drawn monitor - Windows blue, hovered, selected
; or not. False for a colour that was not read.
Func _SmokeIsMap($aColor)
    If Not IsArray($aColor) Then Return False
    Return $aColor[2] > 150 And $aColor[2] - $aColor[0] > 100 And $aColor[1] >= 60 And $aColor[1] <= 170
EndFunc

; What an image of the visualizer window shows: the share of its area that
; is the monitor map, and a point of the image that lies on the map. Reads
; a grid of 20 by 14 points. False when the image could not be read.
Func _SmokeMapInImage($sPath, ByRef $iShare, ByRef $iX, ByRef $iY)
    $iShare = -1
    $iX = -1
    $iY = -1
    Local $hImage = _GDIPlus_ImageLoadFromFile($sPath)
    If $hImage = 0 Then Return False

    Local $iWidth = _GDIPlus_ImageGetWidth($hImage)
    Local $iHeight = _GDIPlus_ImageGetHeight($hImage)
    Local $iMap = 0
    Local $iPointX = 0, $iPointY = 0, $aColor = 0
    For $iRow = 0 To 13
        For $iColumn = 0 To 19
            $iPointX = Int(($iColumn + 0.5) * $iWidth / 20)
            $iPointY = Int(($iRow + 0.5) * $iHeight / 14)
            $aColor = _SmokeImagePixel($hImage, $iPointX, $iPointY)
            If _SmokeIsMap($aColor) Then
                $iMap += 1
                If $iX < 0 Then
                    $iX = $iPointX
                    $iY = $iPointY
                EndIf
            EndIf
        Next
    Next
    _GDIPlus_BitmapDispose($hImage)

    $iShare = Int(100 * $iMap / 280)
    Return True
EndFunc

; A check that an image of the visualizer window shows the monitor map.
Func _SmokeCheckMap($sName)
    Local $iShare = -1, $iX = -1, $iY = -1
    If Not _SmokeMapInImage($SMOKE_PROOF_DIR & "\" & $sName & ".png", $iShare, $iX, $iY) Then
        Return _TCheck(False, $sName & ": the image could not be read")
    EndIf
    ConsoleWrite("[info] " & $sName & ".png: the monitor map takes " & $iShare & " % of the image" & @CRLF)
    Return _TCheck($iShare >= $SMOKE_MAP_MIN, $sName & ": the image shows the monitor map")
EndFunc

; A check that an image of the visualizer window is a whole frame: its info
; button is there, the last thing a frame draws. An image from a gate
; showed title and monitors and nothing else - a frame half drawn.
Func _SmokeCheckFrame($sName)
    Local $hImage = _GDIPlus_ImageLoadFromFile($SMOKE_PROOF_DIR & "\" & $sName & ".png")
    If $hImage = 0 Then Return _TCheck(False, $sName & ": the image could not be read")

    Local $iX = Int($SMOKE_BUTTON[0] * _GDIPlus_ImageGetWidth($hImage))
    Local $iY = Int($SMOKE_BUTTON[1] * _GDIPlus_ImageGetHeight($hImage))
    Local $aColor = _SmokeImagePixel($hImage, $iX, $iY)
    _GDIPlus_BitmapDispose($hImage)

    ConsoleWrite("[info] " & $sName & ".png: the point " & $iX & "," & $iY & " of the info button shows " & _
                 _SmokeColorText($aColor) & @CRLF)
    Return _TCheck(_SmokeSameColor($aColor, _SmokeColor(0xE5, 0xE5, 0xE5)), $sName & ": the image shows the info button")
EndFunc

; True for the grey of a GUI window of AutoIt that shows nothing but its
; background (0xF0F0F0) or its border (0x646464).
Func _SmokeBareWindow($aColor)
    If Not IsArray($aColor) Then Return False
    If Abs($aColor[0] - $aColor[1]) > 4 Or Abs($aColor[1] - $aColor[2]) > 4 Then Return False
    Return ($aColor[0] >= 0xEC And $aColor[0] <= 0xF4) Or ($aColor[0] >= 0x60 And $aColor[0] <= 0x68)
EndFunc

; True when two colours are equal to the eye.
Func _SmokeSameColor($aFirst, $aSecond)
    If Not IsArray($aFirst) Or Not IsArray($aSecond) Then Return False
    For $i = 0 To 2
        If Abs($aFirst[$i] - $aSecond[$i]) > 8 Then Return False
    Next
    Return True
EndFunc

; What the screen shows where an image of the visualizer window shows the
; map. A check that passes when both agree; one that fails when the screen
; shows the bare grey of a window that drew nothing; a line of information
; when the screen shows something else there - a window in front of it, or
; a screen this process cannot read.
Func _SmokeOnScreen($hWnd, $sName)
    Local $iShare = -1, $iX = -1, $iY = -1
    Local $sPath = $SMOKE_PROOF_DIR & "\" & $sName & ".png"
    If Not _SmokeMapInImage($sPath, $iShare, $iX, $iY) Then Return
    If $iX < 0 Then Return

    Local $aPos = WinGetPos($hWnd)
    If Not IsArray($aPos) Then Return
    Local $hImage = _GDIPlus_ImageLoadFromFile($sPath)
    If $hImage = 0 Then Return
    Local $aInImage = _SmokeImagePixel($hImage, $iX, $iY)
    _GDIPlus_BitmapDispose($hImage)
    If Not IsArray($aInImage) Then Return

    Local $aOnScreen = _SmokeScreenPixel($aPos[0] + $iX, $aPos[1] + $iY)
    Local $sSeen = "the map point " & $iX & "," & $iY & ": the image shows " & _SmokeColorText($aInImage) & _
                  ", the screen " & _SmokeColorText($aOnScreen)
    If _SmokeSameColor($aInImage, $aOnScreen) Then
        Return _TCheck(True, $sName & ": the visualizer window shows the map on screen (" & $sSeen & ")")
    EndIf
    If _SmokeBareWindow($aOnScreen) Then
        Return _TCheck(False, $sName & ": the visualizer window is empty on screen (" & $sSeen & ")")
    EndIf
    ConsoleWrite("[info] " & $sName & ": the screen was not compared - " & $sSeen & @CRLF)
EndFunc

; Draws a window into an image file, with one flag of PrintWindow. Nothing
; when the image shows the window; otherwise why it does not.
Func _SmokePrint($hWnd, $iFlag, $aPos, $sPath)
    Local $hWindowDC = _WinAPI_GetDC($hWnd)
    If $hWindowDC = 0 Then Return "the window gave no device context"

    Local $sWhy = "Windows gave no memory device context"
    Local $hMemoryDC = _WinAPI_CreateCompatibleDC($hWindowDC)
    If $hMemoryDC <> 0 Then
        $sWhy = _SmokeDraw($hWnd, $iFlag, $aPos, $sPath, $hWindowDC, $hMemoryDC)
        _WinAPI_DeleteDC($hMemoryDC)
    EndIf
    _WinAPI_ReleaseDC($hWnd, $hWindowDC)
    Return $sWhy
EndFunc

; Draws a window into a memory device context and on into an image file.
Func _SmokeDraw($hWnd, $iFlag, $aPos, $sPath, $hWindowDC, $hMemoryDC)
    Local $sWhy = "PrintWindow drew nothing"
    Local $hBitmap = _WinAPI_CreateCompatibleBitmap($hWindowDC, $aPos[2], $aPos[3])
    Local $hPrevious = _WinAPI_SelectObject($hMemoryDC, $hBitmap)

    ; No UDF wraps PrintWindow
    Local $aPrint = DllCall("user32.dll", "int", "PrintWindow", "hwnd", $hWnd, _
                            "handle", $hMemoryDC, "uint", $iFlag)
    Local $bPrinted = False
    If Not @error Then $bPrinted = ($aPrint[0] <> 0)
    If $bPrinted Then $sWhy = _SmokeSave($hBitmap, $aPos, $sPath)

    _WinAPI_SelectObject($hMemoryDC, $hPrevious)
    _WinAPI_DeleteObject($hBitmap)
    Return $sWhy
EndFunc

; Turns a drawn bitmap into an image file. Nothing when the file is there
; and shows more than black; otherwise why it is not.
Func _SmokeSave($hBitmap, $aPos, $sPath)
    Local $hImage = _GDIPlus_BitmapCreateFromHBITMAP($hBitmap)
    If $hImage = 0 Then Return "the bitmap made no image"

    Local $iLit = 0
    For $i = 0 To UBound($SMOKE_POINTS) - 1
        $iLit += _SmokeLit($hImage, Int($aPos[2] * $SMOKE_POINTS[$i][0]), _
                           Int($aPos[3] * $SMOKE_POINTS[$i][1]))
    Next

    ; Written even when it stayed black: the image tells where the look went
    _GDIPlus_ImageSaveToFile($hImage, $sPath)
    _GDIPlus_BitmapDispose($hImage)

    Local $sWhy = ""
    If Not FileExists($sPath) Then $sWhy = "the image file was not written"
    If $sWhy = "" And $iLit = 0 Then $sWhy = "the image stayed black"
    Return $sWhy
EndFunc

; 1 when a pixel of an image is anything but black.
Func _SmokeLit($hImage, $iX, $iY)
    Local $iColor = _GDIPlus_BitmapGetPixel($hImage, $iX, $iY)
    If $iColor < 0 Then Return 0
    For $i = 0 To 2
        If BitAND(BitShift($iColor, $i * 8), 0xFF) > 0x10 Then Return 1
    Next
    Return 0
EndFunc
