#cs ----------------------------------------------------------------------------
 Text fit of real controls

 Measures what a text takes in the font of its control - the way Windows
 measures it, with GetTextExtentPoint32 - and compares it with the size of
 the control. The main window and the configuration dialog of the app carry
 their sizes in units of 100 % display scaling and grow with _ScaleGui();
 a font in points grows on its own. This is the check that every text of
 those windows still fits, on any display scaling.

 The window has to belong to this process. In the smoke of the gate, which
 measures the compiled app, no text came out higher than 16 pixel - too
 little for the title of the main window, set in 16 point. So nothing is
 measured across processes. A text whose font is not selected into the
 device context counts as not measured, and a window with too few measured
 texts proves nothing.

 Used by proof_windows.au3 (capture_proof.au3, live).
#ce ----------------------------------------------------------------------------

#include-once
#include <WinAPI.au3>

; Size of a text in the font of a control, in pixel: width and height.
; False when Windows did not measure - or measured with another font.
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

    ; Only a text measured with the font of its control says something about
    ; the control: a context that kept another font proves nothing
    Local $hPrevious = _WinAPI_SelectObject($hDC, $hFont)
    Local $bSelected = False
    Local $aCurrent = DllCall("gdi32.dll", "handle", "GetCurrentObject", "handle", $hDC, "uint", 6)
    If Not @error Then $bSelected = ($aCurrent[0] = $hFont)

    Local $bMeasured = False
    If $bSelected Then
        Local $tSize = DllStructCreate("long cx; long cy")
        Local $aExtent = DllCall("gdi32.dll", "int", "GetTextExtentPoint32W", "handle", $hDC, "wstr", $sText, _
                                 "int", StringLen($sText), "ptr", DllStructGetPtr($tSize))
        If Not @error Then $bMeasured = ($aExtent[0] <> 0)
        If $bMeasured Then
            $iWidth = DllStructGetData($tSize, "cx")
            $iHeight = DllStructGetData($tSize, "cy")
        EndIf
    EndIf
    _WinAPI_SelectObject($hDC, $hPrevious)
    _WinAPI_ReleaseDC($hControl, $hDC)
    Return $bMeasured
EndFunc

; Number of texts of the labels and buttons of a window that do not fit
; their control. $iTallest gets the height of the tallest of them, in pixel.
; -1 when fewer than $iMinimum texts were measured: nothing is proven then -
; the window is not the one asked for, or one of another process.
Func _ControlTextsFit($hWnd, $sTag, $iMinimum, ByRef $iTallest)
    Local $sClasses[2] = ["Static", "Button"]
    Local $iFound = 0
    Local $iMeasured = 0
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
                $iMeasured += 1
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

    If $iMeasured < $iMinimum Then
        ConsoleWrite("[info] " & $sTag & ": " & $iMeasured & " of " & $iFound & " text(s) measured, " & _
                     $iMinimum & " needed" & @CRLF)
        Return -1
    EndIf
    Return $iMisfits
EndFunc
