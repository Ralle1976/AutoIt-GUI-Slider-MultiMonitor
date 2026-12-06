#cs ----------------------------------------------------------------------------
 Test: monitor DPI and the geometry of the visualizer

 AutoIt does not write an out-parameter of DllCall back into the variable
 that was passed in - the value is only in the returned array. Read the
 wrong way the DPI was 0 for every monitor, and the visualizer drew every
 WQHD monitor as "150%, native 3840x2160" even at 100%.

 This script reads the DPI straight from the API and compares it with the
 module, and checks that the visualizer draws every monitor by one common
 factor: in a per-monitor aware process the rectangles are physical.

 Exit code 1 and an [ERROR] line when a check fails.
#ce ----------------------------------------------------------------------------

#include "../src/includes/GlobalVars.au3"
#include "../src/includes/Constants.au3"
#include "../src/modules/MonitorDetection.au3"
#include "../src/modules/DpiAwareness.au3"
#include "../src/modules/VisualizationLayout.au3"
#include "assert.au3"

; The DPI of a monitor straight from the API, independent of the module.
; -1 when the API is missing or rejects the monitor.
Func _RawMonitorDpi($iMonitor)
    Local $aDpi = DllCall("Shcore.dll", "int", "GetDpiForMonitor", "handle", $g_aMonitorHandles[$iMonitor], "int", 0, "uint*", 0, "uint*", 0)
    If @error Then Return -1
    If $aDpi[0] <> 0 Then Return -1
    Return $aDpi[3]
EndFunc

ConsoleWrite("=== Test: monitor DPI and visualizer geometry ===" & @CRLF)

; Same order as the app: awareness first, then the monitors.
Local $iMode = _InitDpiAwareness()
Local $aMonitors = _GetMonitors()
If Not _IsUsableMonitorArray($aMonitors) Then
    ConsoleWrite("[ERROR] no usable monitors detected" & @CRLF)
    Exit 1
EndIf

Local $iRaw = -1
If UBound($g_aMonitorHandles) > 1 Then $iRaw = _RawMonitorDpi(1)
If $iRaw = -1 Then
    ConsoleWrite("[SKIP] GetDpiForMonitor is not available here - the DPI checks are skipped" & @CRLF)
Else
    _TCheck(_GetMonitorDpi(1) > 0, "the module returns a DPI for the first monitor")
    _TCheck(_GetMonitorDpi(1) = $iRaw, "the module returns the value of the API (" & $iRaw & ")")
    _TCheck(_GetMonitorDpi(0) = 0 And _GetMonitorDpi($aMonitors[0][0] + 1) = 0, "a monitor number without a handle returns 0")
EndIf

_CalculateMonitorScaling()

Local $aRects = 0
If Not _BuildVisualLayout($aRects) Then
    ConsoleWrite("[ERROR] the visualizer builds no layout for " & $aMonitors[0][0] & " monitor(s)" & @CRLF)
    Exit 1
EndIf

; The size a monitor is expected to be drawn at, per rectangle unit. A
; per-monitor aware process works on physical rectangles - its DPI scale
; belongs in the label only. Outside that mode every monitor is reported
; with the same DPI, so the factor is common to the whole layout.
Local $bPerMonitor = ($iMode = $DPI_AWARENESS_PER_MONITOR Or $iMode = $DPI_AWARENESS_PER_MONITOR_V2)
Local $fRatio = 0     ; drawn width per expected width, taken from monitor 1

For $i = 1 To $aRects[0][0]
    Local $iDpi = _GetMonitorDpi($i)
    If $iDpi > 0 Then
        _TCheck(Abs($g_aMonitorScaling[$i] - $iDpi / $DPI_DEFAULT) <= 0.05, "monitor " & $i & ": the label scale follows the DPI of the API")
        If $iMode = $DPI_AWARENESS_UNAWARE Then
            _TCheck($g_aMonitorScaling[$i] = 1.0, "monitor " & $i & ": an unaware process sees no scaling")
        EndIf
    EndIf

    Local $fUnit = $g_aMonitorScaling[$i]
    If $bPerMonitor Or $fUnit <= 0 Then $fUnit = 1.0

    ; Drawn width and height per expected size: one factor for every monitor.
    Local $fWidth = $aRects[$i][2] / ($g_aMonitors[$i][0] * $fUnit)
    Local $fHeight = $aRects[$i][3] / ($g_aMonitors[$i][1] * $fUnit)
    If $i = 1 Then $fRatio = $fWidth
    _TCheck(Abs($fWidth - $fRatio) <= 0.005 And Abs($fHeight - $fRatio) <= 0.005, _
            "monitor " & $i & ": drawn by the same factor as every other monitor")

    ; The hit test has to use the layout that was drawn.
    _TCheck(_GetMonitorAtVisualizerPoint(Int($aRects[$i][0] + $aRects[$i][2] / 2), _
                                         Int($aRects[$i][1] + $aRects[$i][3] / 2)) = $i, _
            "monitor " & $i & ": the centre of its rectangle hits it")

    ConsoleWrite("monitor " & $i & ": " & $g_aMonitors[$i][0] & "x" & $g_aMonitors[$i][1] & _
                 " dpi=" & $iDpi & " scale=" & $g_aMonitorScaling[$i] & _
                 " drawn=" & Int($aRects[$i][2]) & "x" & Int($aRects[$i][3]) & @CRLF)
Next

ConsoleWrite("mode=" & _GetDpiAwarenessName($iMode) & " monitors=" & $aMonitors[0][0] & _
             " dpi1=" & _GetMonitorDpi(1) & " scale1=" & $g_aMonitorScaling[1] & @CRLF)
_TFinish()
