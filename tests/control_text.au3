#cs ----------------------------------------------------------------------------
 Text fit of real controls

 Measures what a text takes in the font of its control - the way Windows
 measures it, with GetTextExtentPoint32 - and compares it with the size of
 the control. The main window and the configuration dialog of the app carry
 their sizes in units of 100 % display scaling and grow with _ScaleGui();
 a font in points grows on its own. This is the check that every text of
 those windows still fits, on any display scaling.

 Used by capture_proof.au3 (live) and exe_smoke.au3.
#ce ----------------------------------------------------------------------------

#include-once
#include <WinAPI.au3>

; Size of a text in the font of a control, in pixel: width and height.
; False when Windows did not measure.
Func _ControlTextSize($hControl, $sText, ByRef $iWidth, ByRef $iHeight)
    $iWidth = 0
    $iHeight = 0

    ; WM_GETFONT: the font the control draws its text with
    Local $hFont = 0
    Local $aFont = DllCall("user32.dll", "ptr", "SendMessageW", "hwnd", $hControl, "uint", 0x0031, _
                           "wparam", 0, "lparam", 0)
    If Not @error Then $hFont = $aFont[0]
    If $hFont = 0 Then Return False

    Local $hDC = _WinAPI_GetDC($hControl)
    If $hDC = 0 Then Return False

    Local $tSize = DllStructCreate("long cx; long cy")
    Local $hPrevious = _WinAPI_SelectObject($hDC, $hFont)
    Local $aExtent = DllCall("gdi32.dll", "int", "GetTextExtentPoint32W", "handle", $hDC, "wstr", $sText, _
                             "int", StringLen($sText), "ptr", DllStructGetPtr($tSize))
    Local $bMeasured = False
    If Not @error Then $bMeasured = ($aExtent[0] <> 0)
    _WinAPI_SelectObject($hDC, $hPrevious)
    _WinAPI_ReleaseDC($hControl, $hDC)

    If Not $bMeasured Then Return False
    $iWidth = DllStructGetData($tSize, "cx")
    $iHeight = DllStructGetData($tSize, "cy")
    Return True
EndFunc

; Number of texts of the labels and buttons of a window that do not fit
; their control. $iTallest gets the height of the tallest of them, in pixel.
; -1 when the window has fewer texts than $iMinimum: nothing was measured
; then - a window that is not the one asked for.
Func _ControlTextsFit($hWnd, $sTag, $iMinimum, ByRef $iTallest)
    Local $sClasses[2] = ["Static", "Button"]
    Local $iFound = 0
    Local $iMisfits = 0
    $iTallest = 0
    Local $sID = ""
    Local $aSize = 0
    Local $sText = ""
    Local $hControl = 0
    Local $iWidth = 0, $iHeight = 0

    For $c = 0 To UBound($sClasses) - 1
        ; The controls of a class in the order Windows lists them: the first
        ; number without a control ends the class (twenty is more than any
        ; window of the app has)
        For $i = 1 To 20
            $sID = "[CLASS:" & $sClasses[$c] & ";INSTANCE:" & $i & "]"
            $aSize = ControlGetPos($hWnd, "", $sID)
            If Not IsArray($aSize) Then ExitLoop
            $sText = ControlGetText($hWnd, "", $sID)
            $hControl = ControlGetHandle($hWnd, "", $sID)
            If $hControl = 0 Or $sText = "" Then ContinueLoop
            $iFound += 1

            If _ControlTextSize($hControl, $sText, $iWidth, $iHeight) Then
                If $iHeight > $iTallest Then $iTallest = $iHeight
                ; A label is one line high with room for the font's lead, a
                ; button adds its border
                If $iWidth > $aSize[2] + 1 Or $iHeight > $aSize[3] + 3 Then
                    $iMisfits += 1
                    ConsoleWrite("[text] " & $sTag & ": """ & $sText & """ takes " & $iWidth & "x" & $iHeight & _
                                 " pixel, its control is " & $aSize[2] & "x" & $aSize[3] & @CRLF)
                EndIf
            EndIf
        Next
    Next

    If $iFound < $iMinimum Then
        ConsoleWrite("[info] " & $sTag & ": " & $iFound & " text(s) found, " & $iMinimum & " expected" & @CRLF)
        Return -1
    EndIf
    Return $iMisfits
EndFunc
