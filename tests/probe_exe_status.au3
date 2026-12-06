#cs ----------------------------------------------------------------------------
 Probe: the status line of a copy of the app that runs in its own process

 The smoke reads the status line of the main window in an image that
 PrintWindow makes of a window of another process. That image had no status
 line, and the image of the same window, made in the process of the window
 by probe_status_label.au3, had one in every path of the app. This probe
 stands where the smoke stands. It starts a copy of the app - the compiled
 exe or the script - and reads the status line again and again, on the
 screen and in the two images of PrintWindow, and between two readings it
 does what the smoke does before its image or what could make the line come
 back:

   started   two seconds after the main window appeared
   rested    twelve seconds later, the moment the smoke takes its image
   drawn     after a request to the window to draw itself again
   texted    after the status label got its text from outside
   later     six seconds after that

 A reading is one line: the pixel of the status line that are not the
 background and the green ones among them, on the screen, in the plain image
 and in the image with the full content of the window. Without the word
 brief on the command line the status line is printed as a picture in
 characters at the first two readings, and the whole plain image at the
 second.

 The settings are the ones of the smoke (exe_smoke.au3). They are written
 next to the app when there are none, and taken away at the end.

 It prints PROBE: lines and makes no claim.

     probe_exe_status.au3 <compiled exe | au3 script> [brief]
#ce ----------------------------------------------------------------------------

#include "../src/modules/DpiAwareness.au3"
#include "smoke_tools.au3"
#include "smoke_capture.au3"
#include "probe_pixels.au3"

Global Const $PROBE_MAIN = "Multi-Monitor Slider"
Global Const $PROBE_STATUS = "[CLASS:Static;INSTANCE:3]"
Global Const $PROBE_HOTKEYS[7] = ["SlideLeft", "SlideRight", "SlideUp", "SlideDown", _
                                 "ToggleSlide", "CenterWindow", "RecoverWindow"]
Global Const $PROBE_FILES[4] = ["probe-exe-screen.bmp", "probe-exe-plain.png", "probe-exe-full.png", _
                               "probe-exe-picture.bmp"]

If $CmdLine[0] < 1 Then
    ConsoleWrite("PROBE: usage: probe_exe_status.au3 <compiled exe | au3 script> [brief]" & @CRLF)
    Exit 1
EndIf
Local $sTarget = StringReplace($CmdLine[1], "/", "\")
If Not FileExists($sTarget) Then
    ConsoleWrite("PROBE: the app was not found" & @CRLF)
    Exit 1
EndIf
Local $bBrief = ($CmdLine[0] >= 2 And $CmdLine[2] = "brief")
Local $sFolder = StringLeft($sTarget, StringInStr($sTarget, "\", 0, -1) - 1)
Local $sSettings = _ProbeSettings($sFolder)
Local $iFile = 0
For $iFile = 0 To UBound($PROBE_FILES) - 1
    FileDelete(@TempDir & "\" & $PROBE_FILES[$iFile])
Next

_InitDpiAwareness()
_GDIPlus_Startup()
ConsoleWrite("PROBE: === the status line of a copy of the app in its own process: " & _
             StringTrimLeft($sTarget, StringInStr($sTarget, "\", 0, -1)) & " ===" & @CRLF)

; The exe runs on its own, the script in the interpreter that runs this probe
Local $sCommand = '"' & $sTarget & '"'
If StringRight($sTarget, 4) = ".au3" Then $sCommand = '"' & @AutoItExe & '" ' & $sCommand
Local $iPid = Run($sCommand, $sFolder)
If $iPid = 0 Then
    ConsoleWrite("PROBE: the app did not start" & @CRLF)
    _ProbeClean($sSettings)
    Exit 1
EndIf

Local $hMain = 0
Local $tWait = TimerInit()
While TimerDiff($tWait) < 15000
    $hMain = _SmokeWindow($PROBE_MAIN, $iPid)
    If $hMain <> 0 Then ExitLoop
    Sleep(250)
WEnd
If $hMain = 0 Then
    ConsoleWrite("PROBE: the main window did not appear; windows of the app:" & _SmokeWindows($iPid) & @CRLF)
Else
    Sleep(2000)
    _ProbeSay("started", $hMain)
    _ProbeRead("started", $hMain)
    If Not $bBrief Then _ProbePictures("started", $hMain, True)
    Sleep(10000)
    _ProbeRead("rested", $hMain)
    If Not $bBrief Then
        _ProbePictures("rested", $hMain, False)
        _ProbeWhole($hMain)
    EndIf
    _SmokeRepaint($hMain)
    Sleep(400)
    _ProbeRead("drawn", $hMain)
    ControlSetText($hMain, "", $PROBE_STATUS, "Bereit")
    Sleep(400)
    _ProbeRead("texted", $hMain)
    Sleep(6000)
    _ProbeRead("later", $hMain)
    _ProbeSay("later", $hMain)

    ; The copy does not stay behind
    _SmokeClose($hMain)
EndIf
; The copy gets five seconds to end
Local $tEnd = TimerInit()
While ProcessExists($iPid) <> 0 And TimerDiff($tEnd) < 5000
    Sleep(100)
WEnd
If ProcessExists($iPid) <> 0 Then ProcessClose($iPid)
_ProbeClean($sSettings)
ConsoleWrite("PROBE: === done ===" & @CRLF)
Exit 0

; Writes the settings of the smoke next to the app when it has none. Their
; path, or nothing when there were settings or they were not written.
Func _ProbeSettings($sFolder)
    Local $sPath = $sFolder & "\config\settings.ini"
    If FileExists($sPath) Then Return ""

    DirCreate($sFolder & "\config")
    Local $sText = "[Behavior]" & @CRLF & "AutoSlideMode=0" & @CRLF & "DirectSlideMode=1" & @CRLF
    $sText &= "[Hotkeys]" & @CRLF
    For $i = 0 To UBound($PROBE_HOTKEYS) - 1
        $sText &= $PROBE_HOTKEYS[$i] & "=^!+#{F24}" & @CRLF
    Next
    If Not FileWrite($sPath, $sText) Then Return ""
    Return $sPath
EndFunc

; Takes away what the probe wrote: its images, and the settings when it
; wrote them
Func _ProbeClean($sSettings)
    Local $iFile = 0
    For $iFile = 0 To UBound($PROBE_FILES) - 1
        FileDelete(@TempDir & "\" & $PROBE_FILES[$iFile])
    Next
    If $sSettings <> "" Then
        FileDelete($sSettings)
        DirRemove(StringLeft($sSettings, StringInStr($sSettings, "\", 0, -1) - 1))
    EndIf
    _GDIPlus_Shutdown()
EndFunc

; The position of the window, and where its status label lies in an image of
; it: x, y, width and height. False when one of them has no position.
Func _ProbePlace($hMain, ByRef $aPos, ByRef $iX, ByRef $iY, ByRef $iWidth, ByRef $iHeight)
    $aPos = WinGetPos($hMain)
    Local $aSize = WinGetClientSize($hMain)
    Local $aRect = ControlGetPos($hMain, "", $PROBE_STATUS)
    $iX = 0
    $iY = 0
    $iWidth = 0
    $iHeight = 0
    If Not IsArray($aPos) Then Return False
    If Not IsArray($aSize) Then Return False
    If Not IsArray($aRect) Then Return False

    ; The client area lies in the middle of the two lines of the frame
    $iX = Int(($aPos[2] - $aSize[0]) / 2) + $aRect[0]
    $iY = Int(($aPos[3] - $aSize[1]) / 2) + $aRect[1]
    $iWidth = $aRect[2]
    $iHeight = $aRect[3]
    Return True
EndFunc

; What an image shows in a rectangle of it, in few words for a line
Func _ProbeText($sPath, $iX, $iY, $iWidth, $iHeight)
    If Not FileExists($sPath) Then Return "not read"
    Local $hImage = _GDIPlus_ImageLoadFromFile($sPath)
    If $hImage = 0 Then Return "not read"

    Local $iGreen = 0, $iFirstX = -1, $iFirstY = -1
    Local $iLit = _ProbeCount($hImage, $iX, $iY, $iWidth, $iHeight, $iGreen, $iFirstX, $iFirstY)
    _GDIPlus_BitmapDispose($hImage)
    Return $iLit & " not the background, " & $iGreen & " green, the first at " & $iFirstX & "," & $iFirstY
EndFunc

; One reading of the status line, as one line
Func _ProbeRead($sStep, $hMain)
    Local $aPos = 0, $iX = 0, $iY = 0, $iWidth = 0, $iHeight = 0
    If Not _ProbePlace($hMain, $aPos, $iX, $iY, $iWidth, $iHeight) Then
        ConsoleWrite("PROBE: " & $sStep & ": the window or its status label has no position" & @CRLF)
        Return
    EndIf

    Local $sScreen = @TempDir & "\probe-exe-screen.bmp"
    Local $sPlain = @TempDir & "\probe-exe-plain.png"
    Local $sFull = @TempDir & "\probe-exe-full.png"
    Local $sLine = "PROBE: " & $sStep & ":"
    If _ProbeScreen($sScreen, $aPos[0] + $iX, $aPos[1] + $iY, $iWidth, $iHeight) Then
        $sLine &= " screen " & _ProbeText($sScreen, 0, 0, $iWidth, $iHeight)
    Else
        $sLine &= " screen not read"
    EndIf

    FileDelete($sPlain)
    Local $sWhy = _SmokePrint($hMain, 0, $aPos, $sPlain)
    If $sWhy = "" Then
        $sLine &= " | plain " & _ProbeText($sPlain, $iX, $iY, $iWidth, $iHeight)
    Else
        $sLine &= " | plain: " & $sWhy
    EndIf
    FileDelete($sFull)
    $sWhy = _SmokePrint($hMain, $SMOKE_FULL_CONTENT, $aPos, $sFull)
    If $sWhy = "" Then
        $sLine &= " | full " & _ProbeText($sFull, $iX, $iY, $iWidth, $iHeight)
    Else
        $sLine &= " | full: " & $sWhy
    EndIf
    ConsoleWrite($sLine & @CRLF)
EndFunc

; The status line as a picture in characters, from the plain image of the
; window and, when $bScreen says so, from the screen
Func _ProbePictures($sStep, $hMain, $bScreen)
    Local $aPos = 0, $iX = 0, $iY = 0, $iWidth = 0, $iHeight = 0
    If Not _ProbePlace($hMain, $aPos, $iX, $iY, $iWidth, $iHeight) Then Return

    Local $sPicture = @TempDir & "\probe-exe-picture.bmp"
    If $bScreen Then
        If _ProbeScreen($sPicture, $aPos[0] + $iX, $aPos[1] + $iY, $iWidth, $iHeight) Then
            _ProbeAscii("the status line on the screen, " & $sStep, $sPicture, 0, 0, $iWidth, $iHeight, 8)
        EndIf
    EndIf
    FileDelete($sPicture)
    If _SmokePrint($hMain, 0, $aPos, $sPicture) = "" Then
        _ProbeAscii("the status line in the plain image, " & $sStep, $sPicture, $iX, $iY, $iWidth, $iHeight, 8)
    EndIf
    FileDelete($sPicture)
EndFunc

; The whole window as a picture in characters, from the plain image: its
; buttons and its status line
Func _ProbeWhole($hMain)
    Local $aPos = WinGetPos($hMain)
    If Not IsArray($aPos) Then Return

    Local $sPicture = @TempDir & "\probe-exe-picture.bmp"
    If _SmokePrint($hMain, 0, $aPos, $sPicture) = "" Then
        _ProbeAscii("the whole window in the plain image", $sPicture, 0, 0, $aPos[2], $aPos[3], 25)
    EndIf
    FileDelete($sPicture)
EndFunc

; Where the window and its status label are and what the label says
Func _ProbeSay($sStep, $hMain)
    Local $aPos = WinGetPos($hMain)
    Local $aRect = ControlGetPos($hMain, "", $PROBE_STATUS)
    Local $aCursor = MouseGetPos()
    If Not IsArray($aPos) Then Return
    If Not IsArray($aRect) Then Return
    If Not IsArray($aCursor) Then Return

    Local $bOnWindow = ($aCursor[0] >= $aPos[0] And $aCursor[0] < $aPos[0] + $aPos[2])
    $bOnWindow = ($bOnWindow And $aCursor[1] >= $aPos[1] And $aCursor[1] < $aPos[1] + $aPos[3])
    ConsoleWrite("PROBE: " & $sStep & ": the window at " & $aPos[0] & "," & $aPos[1] & " " & $aPos[2] & "x" & _
                 $aPos[3] & ", state " & WinGetState($hMain) & ", the status label at " & $aRect[0] & "," & _
                 $aRect[1] & " " & $aRect[2] & "x" & $aRect[3] & ", visible " & _
                 ControlCommand($hMain, "", $PROBE_STATUS, "IsVisible") & ", says '" & _
                 ControlGetText($hMain, "", $PROBE_STATUS) & "', the cursor on the window: " & _
                 _SmokeYesNo($bOnWindow) & @CRLF)
EndFunc
