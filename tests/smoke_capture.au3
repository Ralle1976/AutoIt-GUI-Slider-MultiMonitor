#cs ----------------------------------------------------------------------------
 Images of the smoke test

 Writes the content of a window to an image - through PrintWindow, so the
 screen behind it never gets into the image - and checks that the image
 shows more than black.

 Used by exe_smoke.au3.
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include <WinAPI.au3>
#include "assert.au3"
#include "smoke_tools.au3"

Global Const $SMOKE_PROOF_DIR = @ScriptDir & "\output\proof"
Global Const $SMOKE_FULL_CONTENT = 2             ; PW_RENDERFULLCONTENT
; Where an image of a window must show more than black: the share of its
; width and height of five points away from the buttons
Global $SMOKE_POINTS[5][2] = [[0.2, 0.2], [0.4, 0.4], [0.8, 0.4], [0.4, 0.8], [0.8, 0.8]]

; Writes an image of a window as it is on screen: its own content only.
Func _SmokeCapture($hWnd, $sName)
    Local $sPath = $SMOKE_PROOF_DIR & "\" & $sName & ".png"
    Local $sWhy = "the window has no position"
    FileDelete($sPath)

    Local $aPos = WinGetPos($hWnd)
    If IsArray($aPos) Then
        $sWhy = "the window does not answer"
        ; PrintWindow waits for the window; the full-content flag gives a
        ; black image on some systems, so the plain call is the fallback
        If _SmokeAwake($hWnd) Then
            Local $aFlags[2] = [$SMOKE_FULL_CONTENT, 0]
            For $i = 0 To 1
                $sWhy = _SmokePrint($hWnd, $aFlags[$i], $aPos, $sPath)
                If $sWhy = "" Then ExitLoop
            Next
        EndIf
    EndIf
    If $sWhy <> "" Then ConsoleWrite("[info] " & $sName & ".png: " & $sWhy & @CRLF)
    Return _TCheck($sWhy = "", "image written: " & $sName & ".png")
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
