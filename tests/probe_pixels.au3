#cs ----------------------------------------------------------------------------
 Pixels for a probe

 A part of the screen as an image file, what an image shows in a rectangle
 of it, and the rectangle as a picture in characters. The green of the
 status line is the same test as in smoke_main.au3; a probe has it here of
 its own because it reads no image of the smoke.

 Used by probe_status_label.au3.
#ce ----------------------------------------------------------------------------

#include-once
#include <WindowsConstants.au3>
#include <GDIPlus.au3>
#include "smoke_capture.au3"

; A part of the screen as an image file. True when it was written.
Func _ProbeScreen($sPath, $iX, $iY, $iWidth, $iHeight)
    Local $bWritten = False
    Local $hScreenDC = _WinAPI_GetDC(0)
    If $hScreenDC = 0 Then Return False

    Local $hMemoryDC = _WinAPI_CreateCompatibleDC($hScreenDC)
    If $hMemoryDC <> 0 Then
        Local $hBitmap = _WinAPI_CreateCompatibleBitmap($hScreenDC, $iWidth, $iHeight)
        Local $hPrevious = _WinAPI_SelectObject($hMemoryDC, $hBitmap)
        If _WinAPI_BitBlt($hMemoryDC, 0, 0, $iWidth, $iHeight, $hScreenDC, $iX, $iY, $SRCCOPY) Then
            Local $hImage = _GDIPlus_BitmapCreateFromHBITMAP($hBitmap)
            If $hImage <> 0 Then
                $bWritten = _GDIPlus_ImageSaveToFile($hImage, $sPath)
                _GDIPlus_BitmapDispose($hImage)
            EndIf
        EndIf
        _WinAPI_SelectObject($hMemoryDC, $hPrevious)
        _WinAPI_DeleteObject($hBitmap)
        _WinAPI_DeleteDC($hMemoryDC)
    EndIf
    _WinAPI_ReleaseDC(0, $hScreenDC)
    Return $bWritten
EndFunc

; True for the background of the window
Func _ProbeIsBackground($aColor)
    If Not IsArray($aColor) Then Return False
    Return Abs($aColor[0] - 0x2B) <= 6 And Abs($aColor[1] - 0x2B) <= 6 And Abs($aColor[2] - 0x2B) <= 6
EndFunc

; True for the green of the status line and every shade of it
Func _ProbeIsGreen($aColor)
    If Not IsArray($aColor) Then Return False
    Return $aColor[1] >= 0x70 And $aColor[1] - $aColor[0] >= 0x40 And $aColor[1] - $aColor[2] >= 0x40
EndFunc

; One line on what an image shows in a rectangle of it
Func _ProbeLine($sName, $sPath, $iX, $iY, $iWidth, $iHeight)
    If Not FileExists($sPath) Then
        ConsoleWrite("PROBE: " & $sName & ": no image" & @CRLF)
        Return
    EndIf
    Local $hImage = _GDIPlus_ImageLoadFromFile($sPath)
    If $hImage = 0 Then
        ConsoleWrite("PROBE: " & $sName & ": the image could not be read" & @CRLF)
        Return
    EndIf

    Local $iGreen = 0, $iFirstX = -1, $iFirstY = -1
    Local $iLit = _ProbeCount($hImage, $iX, $iY, $iWidth, $iHeight, $iGreen, $iFirstX, $iFirstY)
    _GDIPlus_BitmapDispose($hImage)
    ConsoleWrite("PROBE: " & $sName & ": " & $iLit & " pixel not the background, " & $iGreen & " green, the first at " & _
                 $iFirstX & "," & $iFirstY & " (" & $iWidth & "x" & $iHeight & " at " & $iX & "," & $iY & ")" & @CRLF)
EndFunc

; What an image shows in a rectangle: the number of pixel that are not
; the background of the window. $iGreen gets those of them that are
; green, $iFirstX and $iFirstY the first green one, -1 when there is none.
Func _ProbeCount($hImage, $iX, $iY, $iWidth, $iHeight, ByRef $iGreen, ByRef $iFirstX, ByRef $iFirstY)
    Local $iLit = 0
    $iGreen = 0
    $iFirstX = -1
    $iFirstY = -1
    Local $aColor = 0
    For $iRow = $iY To $iY + $iHeight - 1
        For $iColumn = $iX To $iX + $iWidth - 1
            $aColor = _SmokeImagePixel($hImage, $iColumn, $iRow)
            If _ProbeIsBackground($aColor) Then ContinueLoop
            If Not IsArray($aColor) Then ContinueLoop
            $iLit += 1
            If _ProbeIsGreen($aColor) Then
                $iGreen += 1
                If $iFirstX < 0 Then
                    $iFirstX = $iColumn
                    $iFirstY = $iRow
                EndIf
            EndIf
        Next
    Next
    Return $iLit
EndFunc

; A picture of an image in characters: one character for a block of
; $iStep pixel, read at sixteen points of the block. # for green, + for
; another colour than the background, . for the background.
Func _ProbeAscii($sName, $sPath, $iX, $iY, $iWidth, $iHeight, $iStep)
    Local $hImage = _GDIPlus_ImageLoadFromFile($sPath)
    If $hImage = 0 Then Return
    ConsoleWrite("PROBE: " & $sName & ": " & Int($iWidth / $iStep) & " by " & Int($iHeight / $iStep) & _
                 " blocks of " & $iStep & " pixel" & @CRLF)

    Local $sLine = "", $sBlock = "", $aColor = 0
    For $iTop = $iY To $iY + $iHeight - $iStep Step $iStep
        $sLine = ""
        For $iLeft = $iX To $iX + $iWidth - $iStep Step $iStep
            $sBlock = "."
            For $iDown = 0 To 3
                For $iAcross = 0 To 3
                    $aColor = _SmokeImagePixel($hImage, $iLeft + Int(($iAcross + 0.5) * $iStep / 4), _
                                               $iTop + Int(($iDown + 0.5) * $iStep / 4))
                    If _ProbeIsBackground($aColor) Then ContinueLoop
                    If Not IsArray($aColor) Then ContinueLoop
                    If _ProbeIsGreen($aColor) Then
                        $sBlock = "#"
                    ElseIf $sBlock <> "#" Then
                        $sBlock = "+"
                    EndIf
                Next
            Next
            $sLine &= $sBlock
        Next
        ConsoleWrite("PROBE:   " & $sLine & @CRLF)
    Next
    _GDIPlus_BitmapDispose($hImage)
EndFunc
