#cs ----------------------------------------------------------------------------
 Probe: the status label of the main window

 The image of the main window of the compiled app (exe-main.png) has no
 green status line, and no look at the controls said why: the label is
 there, keeps its text and gets a font that fits. The title and the line
 with the monitor come into the image by the same code. So the probe reads
 pixels.

 It walks the way of the app as far as the variant says and counts the
 pixels of the status line on the screen and in two images of the window,
 taken the two ways of PrintWindow. It also prints the status line as a
 picture in characters, from the screen and from the plain image.

 One variant per process, its name on the command line. All of them open
 the window with the factor of the monitor it starts on and show it on
 monitor 1:

   app            the window, shown; then the fonts for the monitor
   app-handlers   app, and between the window and its showing the handlers
                  of the events and of Windows, as main.au3 does
   app-loop       app-handlers, then three seconds of the main loop
   app-vis        the visualizer before the window, as the app makes it
   app-main       the start of the app up to the loop: logging, the
                  settings of the smoke, the visualizer, the handlers,
                  three seconds of the loop - without hotkeys and tray
   app-norefresh  the window without the fonts for the monitor
   1x             the factor 1 and no fonts for the monitor: the window
                  as it was before the fonts followed the monitor

 What only the label changes, each on the way of app:

   app-arial      the label in Arial
   app-small      the label in 9 point
   app-tall       the label 20 pixel higher up and 20 pixel taller
   app-white      the label in white instead of green
   app-again      text and colour set once more
   app-new        a second label of the same kind above the status line
   app-move       the label moved up, between the Center button and its
                  place

 The whole window is printed as a picture for app and app-main only.
 Every variant ends with a request to draw the window again and reads
 the screen once more.

 It prints PROBE: lines and makes no claim.
#ce ----------------------------------------------------------------------------

#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include "../src/includes/GlobalVars.au3"
#include "../src/includes/Constants.au3"
#include "../src/modules/MonitorDetection.au3"
#include "../src/modules/SliderLogic.au3"
#include "../src/modules/ConfigManager.au3"
#include "../src/modules/GUIControl.au3"
#include "../src/modules/MainWindow.au3"
#include "../src/modules/Logging.au3"
#include "../src/modules/Visualization.au3"
#include "../src/modules/AutoSlideMode.au3"
#include "../src/modules/DpiAwareness.au3"
#include "../src/modules/MonitorChange.au3"
#include "../src/modules/CloseRequest.au3"
#include "../src/modules/WindowPlacement.au3"
#include "control_text.au3"
#include "probe_pixels.au3"

Local $sVariant = "app"
If $CmdLine[0] >= 1 Then $sVariant = $CmdLine[1]
ConsoleWrite("PROBE: === the status label of the main window: " & $sVariant & " ===" & @CRLF)

Opt("GUIOnEventMode", 1)
Opt("GUICloseOnESC", 0)
Opt("TrayMenuMode", 3)
Opt("TrayOnEventMode", 1)

Local $bSystem = ($sVariant = "app-main")
Local $bHandlers = ($sVariant = "app-handlers" Or $sVariant = "app-loop" Or $bSystem)
Local $iLoopMs = 0
If $sVariant = "app-loop" Or $bSystem Then $iLoopMs = 3000

If $bSystem Then
    If Not _ProbeSystem() Then Exit 1
Else
    _InitDpiAwareness()
    _GetMonitors()
    _GDIPlus_Startup()
    If $sVariant = "app-vis" Then _InitVisualization()
    _SetGuiScale(_GetMonitorScale($g_iCurrentScreenNumber))
EndIf
If $sVariant = "1x" Then _SetGuiScale(1)

; The way of the app: the factor of the monitor before the window exists,
; and the window shown on that monitor
If Not _CreateMainGUI() Then
    ConsoleWrite("PROBE: the window did not open" & @CRLF)
    Exit 1
EndIf

If $bHandlers Then
    GUISetOnEvent($GUI_EVENT_CLOSE, "_OnClose", $g_hMainGUI)
    GUISetOnEvent($GUI_EVENT_PRIMARYDOWN, "_OnPrimaryDown", $g_hMainGUI)
    GUICtrlSetOnEvent($g_idBtnLeft, "_OnButtonLeft")
    GUICtrlSetOnEvent($g_idBtnRight, "_OnButtonRight")
    GUICtrlSetOnEvent($g_idBtnUp, "_OnButtonUp")
    GUICtrlSetOnEvent($g_idBtnDown, "_OnButtonDown")
    GUICtrlSetOnEvent($g_idBtnCenter, "_OnButtonCenter")
    _RegisterMonitorChangeHandler($g_hMainGUI)
    _RegisterCloseRequestHandler()
EndIf

; The smoke lets the app start on monitor 1
$g_iLastMonitor = 1
_ShowGUI()
Sleep(500)
If $sVariant <> "app-norefresh" And $sVariant <> "1x" Then _RefreshMainGuiFonts()
Sleep(300)

; The main loop of main.au3, as long as the variant says
If $iLoopMs > 0 Then
    Local $tLoop = TimerInit(), $tMonitor = TimerInit(), $tVisual = TimerInit(), $tLayout = TimerInit()
    While TimerDiff($tLoop) < $iLoopMs
        Sleep(50)
        If _CloseRequested() Then ExitLoop
        If TimerDiff($tMonitor) > 500 Then
            _UpdateCurrentMonitor()
            $tMonitor = TimerInit()
        EndIf
        If TimerDiff($tLayout) > 1000 Then
            _CheckMonitorLayoutChange()
            $tLayout = TimerInit()
        EndIf
        If TimerDiff($tVisual) > 100 Then
            _UpdateVisualization()
            _CheckAutoSlide($g_hMainGUI)
            $tVisual = TimerInit()
        EndIf
    WEnd
EndIf

; The children of the window, by class and number
Local $sID = "[CLASS:Static;INSTANCE:3]"
Local $hStatus = ControlGetHandle($g_hMainGUI, "", $sID)
Local $aPos = WinGetPos($g_hMainGUI)
Local $aSize = WinGetClientSize($g_hMainGUI)
Local $iFrameX = Int(($aPos[2] - $aSize[0]) / 2)
Local $iFrameY = Int(($aPos[3] - $aSize[1]) / 2)
ConsoleWrite("PROBE: factor " & $g_fGuiScale & ", window " & $aPos[2] & "x" & $aPos[3] & " at " & $aPos[0] & "," & $aPos[1] & _
             ", client " & $aSize[0] & "x" & $aSize[1] & ", window dpi " & _GetWindowDpi($g_hMainGUI) & _
             ", screen scale " & _GetGuiScale() & @CRLF)

Local $aClasses[2] = ["Static", "Button"]
Local $aRect = 0, $hOne = 0, $aVisible = 0, $aStyle = 0, $sOne = ""
For $iClass = 0 To 1
    For $iInstance = 1 To 6
        $sOne = "[CLASS:" & $aClasses[$iClass] & ";INSTANCE:" & $iInstance & "]"
        $hOne = ControlGetHandle($g_hMainGUI, "", $sOne)
        If $hOne = 0 Then ExitLoop
        $aRect = ControlGetPos($g_hMainGUI, "", $sOne)
        $aVisible = DllCall("user32.dll", "int", "IsWindowVisible", "hwnd", $hOne)
        $aStyle = DllCall("user32.dll", "long", "GetWindowLongW", "hwnd", $hOne, "int", -16)
        ConsoleWrite("PROBE: " & $aClasses[$iClass] & " " & $iInstance & ": " & $aRect[0] & "," & $aRect[1] & " " & _
                     $aRect[2] & "x" & $aRect[3] & " visible " & $aVisible[0] & " style " & Hex($aStyle[0], 8) & " '" & _
                     ControlGetText($g_hMainGUI, "", $sOne) & "'" & @CRLF)
    Next
Next

Local $iTextWidth = 0, $iTextHeight = 0
Local $bMeasured = _ControlTextSize($hStatus, ControlGetText($g_hMainGUI, "", $sID), $iTextWidth, $iTextHeight)
ConsoleWrite("PROBE: the text of the status label measures " & $iTextWidth & "x" & $iTextHeight & " (" & $bMeasured & ")" & @CRLF)

; What the variant changes
$aRect = ControlGetPos($g_hMainGUI, "", $sID)
Switch $sVariant
    Case "app-arial"
        GUICtrlSetFont($g_idLblStatus, 9 * $g_fGuiScale, 400, 0, "Arial")
    Case "app-small"
        GUICtrlSetFont($g_idLblStatus, 9, 400, 0, "Segoe UI")
    Case "app-tall"
        _MoveControl($hStatus, $aRect[0], $aRect[1] - 20, $aRect[2], $aRect[3] + 20)
    Case "app-white"
        GUICtrlSetColor($g_idLblStatus, 0xFFFFFF)
    Case "app-again"
        _UpdateStatus("Bereit", 0x00FF00)
    Case "app-new"
        GUISwitch($g_hMainGUI)
        Local $iProbeLabel = GUICtrlCreateLabel("Bereit", 20 * $g_fGuiScale, 230 * $g_fGuiScale, _
                                                380 * $g_fGuiScale, 20 * $g_fGuiScale, BitOR($SS_CENTER, $WS_VISIBLE))
        GUICtrlSetColor($iProbeLabel, 0x00FF00)
        GUICtrlSetFont($iProbeLabel, 9 * $g_fGuiScale, 400, 0, "Segoe UI")
    Case "app-move"
        _MoveControl($hStatus, $aRect[0], 230 * $g_fGuiScale, $aRect[2], $aRect[3])
EndSwitch
Sleep(600)

Local $sScreen = @TempDir & "\probe-status-screen.bmp"
Local $sWhole = @TempDir & "\probe-status-whole.bmp"
Local $sPlain = @TempDir & "\probe-status-plain.png"
Local $sFull = @TempDir & "\probe-status-full.png"
Local $sWhy = ""

$aRect = ControlGetPos($g_hMainGUI, "", $sID)
Local $iInImageX = $iFrameX + $aRect[0], $iInImageY = $iFrameY + $aRect[1]
Local $iLabelWidth = $aRect[2], $iLabelHeight = $aRect[3]

_ProbeScreen($sScreen, $aPos[0] + $iInImageX, $aPos[1] + $iInImageY, $iLabelWidth, $iLabelHeight)
_ProbeLine("screen", $sScreen, 0, 0, $iLabelWidth, $iLabelHeight)
_ProbeAscii("the status line on the screen", $sScreen, 0, 0, $iLabelWidth, $iLabelHeight, 8)
$sWhy = _SmokePrint($g_hMainGUI, 0, $aPos, $sPlain)
If $sWhy <> "" Then ConsoleWrite("PROBE: plain: " & $sWhy & @CRLF)
_ProbeLine("plain", $sPlain, $iInImageX, $iInImageY, $iLabelWidth, $iLabelHeight)
_ProbeAscii("the status line in the plain image", $sPlain, $iInImageX, $iInImageY, $iLabelWidth, $iLabelHeight, 8)
$sWhy = _SmokePrint($g_hMainGUI, $SMOKE_FULL_CONTENT, $aPos, $sFull)
If $sWhy <> "" Then ConsoleWrite("PROBE: full: " & $sWhy & @CRLF)
_ProbeLine("full", $sFull, $iInImageX, $iInImageY, $iLabelWidth, $iLabelHeight)
If $sVariant = "app-new" Then
    _ProbeScreen($sScreen, $aPos[0] + $iFrameX + 20 * $g_fGuiScale, $aPos[1] + $iFrameY + 230 * $g_fGuiScale, _
                 380 * $g_fGuiScale, 20 * $g_fGuiScale)
    _ProbeLine("screen, the new label", $sScreen, 0, 0, 380 * $g_fGuiScale, 20 * $g_fGuiScale)
    _ProbeLine("plain, the new label", $sPlain, $iFrameX + 20 * $g_fGuiScale, $iFrameY + 230 * $g_fGuiScale, _
               380 * $g_fGuiScale, 20 * $g_fGuiScale)
EndIf
If $sVariant = "app" Or $sVariant = "app-main" Then
    _ProbeScreen($sWhole, $aPos[0], $aPos[1], $aPos[2], $aPos[3])
    _ProbeAscii("the whole window on the screen", $sWhole, 0, 0, $aPos[2], $aPos[3], 20)
EndIf

; And once more after Windows asked the window to draw itself again
_SmokeRepaint($g_hMainGUI)
Sleep(400)
_ProbeScreen($sScreen, $aPos[0] + $iInImageX, $aPos[1] + $iInImageY, $iLabelWidth, $iLabelHeight)
_ProbeLine("screen after the request to draw again", $sScreen, 0, 0, $iLabelWidth, $iLabelHeight)
$sWhy = _SmokePrint($g_hMainGUI, 0, $aPos, $sPlain)
_ProbeLine("plain after the request to draw again", $sPlain, $iInImageX, $iInImageY, $iLabelWidth, $iLabelHeight)

GUIDelete($g_hMainGUI)
$g_hMainGUI = 0
_GDIPlus_Shutdown()
FileDelete($sScreen)
FileDelete($sWhole)
FileDelete($sPlain)
FileDelete($sFull)
ConsoleWrite("PROBE: === done ===" & @CRLF)

; The start of the system as main.au3 does it (_InitializeSystem), without
; its message boxes, and with the settings of the smoke. True when it is up.
Func _ProbeSystem()
    If Not _InitLogging() Then Return False
    _InitDpiAwareness()
    Local $aMonitors = _GetMonitors()
    If Not _IsUsableMonitorArray($aMonitors) Then Return False

    DirCreate(StringLeft($g_sConfigFile, StringInStr($g_sConfigFile, "\", 0, -1) - 1))
    Local $hConfig = FileOpen($g_sConfigFile, 2)
    If $hConfig = -1 Then Return False
    FileWrite($hConfig, "[Behavior]" & @CRLF & "AutoSlideMode=0" & @CRLF & "DirectSlideMode=1" & @CRLF)
    FileClose($hConfig)
    If Not _LoadConfig() Then Return False

    If $g_iCurrentScreenNumber < 1 Or $g_iCurrentScreenNumber > $aMonitors[0][0] Then
        $g_iCurrentScreenNumber = 1
        $g_iLastMonitor = 1
    EndIf
    _SetGuiScale(_GetMonitorScale($g_iCurrentScreenNumber))
    _InitVisualization()
    Return True
EndFunc
