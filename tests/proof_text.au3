#cs ----------------------------------------------------------------------------
 Checks that the texts of the visualizer fit their places

 The layout gives every text a box in units of the layout. A font in points
 grew with the DPI of the process instead: at 200 % display scaling every
 text was twice its box - the title ran off the top, the legend off the
 side. So the texts are measured the way the visualizer draws them - with
 the font in pixels of the image, without the world transformation - and
 the sizes are divided by the factor: units of the layout, on any scaling.

 Used by capture_proof.au3.
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include "../SliderSystem.au3"
#include "assert.au3"

; Size of a text in units of the layout: what the visualizer's font takes.
; Measured the way the visualizer draws - the font in pixels of the image,
; no world transformation - on a small bitmap of its own. False when GDI+
; did not measure.
Func _ProofTextSize($sText, $iPoints, $iStyle, ByRef $fWidth, ByRef $fHeight)
    $fWidth = 0
    $fHeight = 0
    If $g_hBackBuffer = 0 Or $g_fVisFactor <= 0 Then Return False

    Local $hBitmap = _GDIPlus_BitmapCreateFromGraphics(16, 16, $g_hBackBuffer)
    If $hBitmap = 0 Then Return False
    Local $hGraphic = _GDIPlus_ImageGetGraphicsContext($hBitmap)
    Local $hFont = _CreateVisualizerFont($iPoints * $g_fVisFactor, $iStyle)
    Local $hFormat = _GDIPlus_StringFormatCreate()

    Local $aBox = 0
    If $hGraphic <> 0 And $hFont <> 0 And $hFormat <> 0 Then
        ; A box far wider than any text: the text stays on one line
        Local $tRoom = _GDIPlus_RectFCreate(0, 0, 10000 * $g_fVisFactor, 10000 * $g_fVisFactor)
        $aBox = _GDIPlus_GraphicsMeasureString($hGraphic, $sText, $hFont, $tRoom, $hFormat)
    EndIf

    If $hFormat <> 0 Then _GDIPlus_StringFormatDispose($hFormat)
    If $hFont <> 0 Then _GDIPlus_FontDispose($hFont)
    If $hGraphic <> 0 Then _GDIPlus_GraphicsDispose($hGraphic)
    _GDIPlus_BitmapDispose($hBitmap)

    ; The UDF returns an array - the box of the text, the characters and the
    ; lines that fit - or False
    If Not IsArray($aBox) Then Return False
    If Not IsDllStruct($aBox[0]) Then Return False
    $fWidth = DllStructGetData($aBox[0], "Width") / $g_fVisFactor
    $fHeight = DllStructGetData($aBox[0], "Height") / $g_fVisFactor
    Return True
EndFunc

; A check that a text fits a box of the layout, in its units. The height
; gets a quarter of slack: a row is a little taller than its line, not twice.
Func _ProofTextFits($sText, $iPoints, $iStyle, $iMaxWidth, $iMaxHeight, $sName)
    Local $fWidth = 0, $fHeight = 0
    Local $bMeasured = _ProofTextSize($sText, $iPoints, $iStyle, $fWidth, $fHeight)
    If Not $bMeasured Or $fWidth <= 0 Or $fHeight <= 0 Then
        ConsoleWrite("[text] not measured: " & $sText & @CRLF)
        Return _TCheck(False, $sName)
    EndIf

    If $fWidth > $iMaxWidth Or $fHeight > $iMaxHeight * 1.25 Then
        ConsoleWrite("[text] " & $sText & ": " & Round($fWidth, 1) & "x" & Round($fHeight, 1) & " in a box of " & _
                     $iMaxWidth & "x" & $iMaxHeight & @CRLF)
        Return _TCheck(False, $sName)
    EndIf
    Return _TCheck(True, $sName)
EndFunc

; Checks the texts of the panel against their boxes: title, subtitle, the
; hint line and the legend of every monitor of the desk in use. The texts
; and the boxes are the ones VisualizationDraw.au3 draws.
Func _ProofCheckTexts($sTag)
    Local $aInfo = _GetInfoButtonRect()
    Local $iTitleRoom = $aInfo[0] - $VIS_MARGIN - 12
    Local $iTextWidth = $g_iVisWidth - 2 * $VIS_MARGIN

    ; What the measurement saw: the title, at the factor in use
    Local $fWidth = 0, $fHeight = 0
    If _ProofTextSize("Anzeigeeinstellungen", 14, 0, $fWidth, $fHeight) Then
        ConsoleWrite("[info] " & $sTag & ": the title takes " & Round($fWidth, 1) & "x" & Round($fHeight, 1) & _
                     " units of " & $iTitleRoom & "x30, factor " & $g_fVisFactor & @CRLF)
    EndIf

    _ProofTextFits("Anzeigeeinstellungen", 14, 0, $iTitleRoom, 30, $sTag & ": the title fits its row")
    _ProofTextFits("Monitor-Layout", 11, 0, $iTitleRoom, 20, $sTag & ": the subtitle fits its row")
    _ProofTextFits("Grüner Rahmen: Slider-Fenster   ·   orange mit gelbem Rand: ausgefahren", 8, 0, _
                   $iTextWidth, $VIS_HINT_HEIGHT, $sTag & ": the hint line fits its row")

    Local $fColumn = $iTextWidth / $VIS_LEGEND_COLUMNS
    For $i = 1 To $g_aMonitors[0][0]
        Local $sText = $i & "   " & $g_aMonitors[$i][0] & " × " & $g_aMonitors[$i][1] & " · " & _GetScaleText($i)
        Local $iStyle = 0
        If $i = $g_iCurrentScreenNumber Then $iStyle = 1
        _ProofTextFits($sText, 9, $iStyle, $fColumn, $VIS_LEGEND_ROW_HEIGHT, _
                       $sTag & ": the legend of monitor " & $i & " fits its column")
    Next
EndFunc
