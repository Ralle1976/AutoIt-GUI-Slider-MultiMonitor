#cs ----------------------------------------------------------------------------
 Checks that the texts of the visualizer fit their places

 The layout gives every text a box in units of the layout. A font in points
 grew with the DPI of the process instead: at 200 % display scaling every
 text was twice its box - the title ran off the top, the legend off the
 side. So the texts are measured with the fonts the visualizer creates, on
 an image without transformation. The sizes that come out are units of the
 layout, on any display scaling.

 Used by capture_proof.au3.
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include "../SliderSystem.au3"
#include "assert.au3"

; Size of a text in units of the layout: what the font of the visualizer
; takes. False when Windows did not measure.
Func _ProofTextSize($sText, $iPoints, $iStyle, ByRef $fWidth, ByRef $fHeight)
    $fWidth = 0
    $fHeight = 0

    Local $hBitmap = _GDIPlus_BitmapCreateFromGraphics(64, 64, $g_hGraphics)
    If $hBitmap = 0 Then Return False
    Local $hGraphic = _GDIPlus_ImageGetGraphicsContext($hBitmap)
    Local $hFont = _CreateVisualizerFont($iPoints, $iStyle)
    Local $hFormat = _GDIPlus_StringFormatCreate()

    ; A box far wider than any text: the text stays on one line
    Local $tRoom = _GDIPlus_RectFCreate(0, 0, 10000, 10000)
    Local $tBox = _GDIPlus_GraphicsMeasureString($hGraphic, $sText, $hFont, $tRoom, $hFormat)
    Local $bMeasured = IsStruct($tBox)
    If $bMeasured Then
        $fWidth = Int(DllStructGetData($tBox, "Width"))
        $fHeight = Int(DllStructGetData($tBox, "Height"))
    EndIf

    _GDIPlus_StringFormatDispose($hFormat)
    If $hFont <> 0 Then _GDIPlus_FontDispose($hFont)
    _GDIPlus_GraphicsDispose($hGraphic)
    _GDIPlus_BitmapDispose($hBitmap)
    Return $bMeasured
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
        ConsoleWrite("[text] " & $sText & ": " & $fWidth & "x" & $fHeight & " in a box of " & _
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
