#cs ----------------------------------------------------------------------------
 Helpers of the smoke test: processes, windows and images

 Starts and ends the copy of the app the smoke started - by its process
 handle, nothing else -, finds the windows of a process, clicks into them
 with a time limit and writes the content of a window to an image. No wait
 here runs without an end: a hung copy of the app must not hang the smoke.

 Used by exe_smoke.au3.
#ce ----------------------------------------------------------------------------

#include-once
#include <GDIPlus.au3>
#include <WinAPI.au3>
#include "assert.au3"

Global Const $SMOKE_PROOF_DIR = @ScriptDir & "\output\proof"
Global Const $SMOKE_RIGHT_BUTTON = "►"
Global Const $SMOKE_CLICK = 0x00F5               ; BM_CLICK
Global Const $SMOKE_CLICK_TIMEOUT = 8000
Global Const $SMOKE_BLOCK = 3                    ; SMTO_BLOCK | SMTO_ABORTIFHUNG
Global Const $SMOKE_FULL_CONTENT = 2             ; PW_RENDERFULLCONTENT
Global Const $SMOKE_EXECUTE_MASK = 0x0140        ; SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC
Global Const $SMOKE_EXECUTE_INFO = "dword cbSize; ulong fMask; hwnd hwnd; ptr lpVerb; ptr lpFile;" & _
                                    "ptr lpParameters; ptr lpDirectory; int nShow; ptr hInstApp;" & _
                                    "ptr lpIDList; ptr lpClass; ptr hkeyClass; dword dwHotKey;" & _
                                    "ptr hIconMonitor; ptr hProcess"
Global Const $SMOKE_ENDED = 0                    ; WAIT_OBJECT_0
Global Const $SMOKE_QUERY_LIMITED = 0x1000       ; PROCESS_QUERY_LIMITED_INFORMATION
; Where an image of a window must show more than black: the share of its
; width and height of five points away from the buttons
Global $SMOKE_POINTS[5][2] = [[0.2, 0.2], [0.4, 0.4], [0.8, 0.4], [0.4, 0.8], [0.8, 0.8]]

; Starts an exe and returns the handle of its process, or nothing when
; Windows did not start it.
Func _SmokeStart($sExe)
    Local $tFile = DllStructCreate("wchar path[" & (StringLen($sExe) + 1) & "]")
    DllStructSetData($tFile, "path", $sExe)
    Local $tInfo = DllStructCreate($SMOKE_EXECUTE_INFO)
    DllStructSetData($tInfo, "cbSize", DllStructGetSize($tInfo))
    DllStructSetData($tInfo, "fMask", $SMOKE_EXECUTE_MASK)
    DllStructSetData($tInfo, "lpFile", DllStructGetPtr($tFile))
    DllStructSetData($tInfo, "nShow", 1)     ; SW_SHOWNORMAL

    Local $aDone = DllCall("shell32.dll", "int", "ShellExecuteExW", "ptr", DllStructGetPtr($tInfo))
    If @error Then Return 0
    If $aDone[0] = 0 Then Return 0
    Return DllStructGetData($tInfo, "hProcess")
EndFunc

; Id of the process behind a handle; 0 when Windows does not tell.
Func _SmokeProcessId($hProcess)
    Local $aId = DllCall("kernel32.dll", "dword", "GetProcessId", "handle", $hProcess)
    If @error Then Return 0
    Return $aId[0]
EndFunc

; Waits for the process behind a handle to end: $SMOKE_ENDED when it did,
; 258 when it still ran when the time was over, -1 when Windows did not wait.
Func _SmokeWaitEnded($hProcess, $iMilliseconds)
    Local $aWait = DllCall("kernel32.dll", "dword", "WaitForSingleObject", "handle", $hProcess, _
                           "dword", $iMilliseconds)
    If @error Then Return -1
    Return $aWait[0]
EndFunc

; True while the process behind a handle runs.
Func _SmokeIsRunning($hProcess)
    Return _SmokeWaitEnded($hProcess, 0) = 258
EndFunc

; Ends the process behind a handle when it still runs - the copy the smoke
; started, and nothing else. True when it is gone afterwards.
Func _SmokeEndApp($hProcess)
    If Not _SmokeIsRunning($hProcess) Then Return True

    Local $aEnded = DllCall("kernel32.dll", "int", "TerminateProcess", "handle", $hProcess, "uint", 0)
    If @error Then Return False
    If $aEnded[0] = 0 Then Return False
    Return _SmokeWaitEnded($hProcess, 3000) = $SMOKE_ENDED
EndFunc

; The ids of the processes that run the exe file itself; the number of the
; processes that run a file of the same name elsewhere goes to $iOthers.
Func _SmokeCopies($sExe, ByRef $iOthers)
    Local $sCopies = ""
    $iOthers = 0
    Local $aList = ProcessList(StringTrimLeft($sExe, StringInStr($sExe, "\", 0, -1)))
    For $i = 1 To $aList[0][0]
        If _SmokeRunsExe($aList[$i][1], $sExe) Then
            $sCopies &= " " & $aList[$i][1]
        Else
            $iOthers += 1
        EndIf
    Next
    Return $sCopies
EndFunc

; True when a process runs this very file. Both paths go through their long
; form, and the full path decides: a copy the user runs from a folder with
; a like name is not this build.
Func _SmokeRunsExe($iPid, $sExe)
    Local $hProcess = _WinAPI_OpenProcess($SMOKE_QUERY_LIMITED, 0, $iPid)
    If $hProcess = 0 Then Return False

    Local $sImage = _SmokeImageName($hProcess)
    Local $bSame = ($sImage <> "")
    If $bSame Then $bSame = (_SmokeLong($sImage) = _SmokeLong($sExe))
    _WinAPI_CloseHandle($hProcess)
    Return $bSame
EndFunc

; The path of the file a process runs, with its drive letter; nothing when
; Windows does not tell.
Func _SmokeImageName($hProcess)
    Local $tPath = DllStructCreate("wchar Text[1024]")
    Local $aQuery = DllCall("kernel32.dll", "int", "QueryFullProcessImageNameW", "handle", $hProcess, _
                            "dword", 0, "ptr", DllStructGetPtr($tPath), "dword*", 1024)
    If @error Then Return ""
    If $aQuery[0] = 0 Then Return ""
    Return DllStructGetData($tPath, "Text")
EndFunc

; The long form of a path, so a short form and a long one compare equal.
Func _SmokeLong($sPath)
    Local $sLong = _WinAPI_GetLongPathName($sPath)
    If $sLong = "" Then Return $sPath
    Return $sLong
EndFunc

; The visible window with a title that belongs to a process; 0 when there is none.
Func _SmokeWindow($sTitle, $iPid)
    Local $aList = WinList($sTitle)
    For $i = 1 To $aList[0][0]
        Local $hWnd = $aList[$i][1]
        If WinGetProcess($hWnd) = $iPid And BitAND(WinGetState($hWnd), 2) Then Return $hWnd
    Next
    Return 0
EndFunc

; The visible windows of a process as " [class] title;": " none" when it
; shows no window.
Func _SmokeWindows($iPid)
    Local $aList = WinList()
    Local $sWindows = ""
    For $i = 1 To $aList[0][0]
        Local $hWnd = $aList[$i][1]
        If WinGetProcess($hWnd) = $iPid Then
            If BitAND(WinGetState($hWnd), 2) Then
                $sWindows &= " [" & _WinAPI_GetClassName($hWnd) & "] " & $aList[$i][0] & ";"
            EndIf
        EndIf
    Next
    If $sWindows = "" Then Return " none"
    Return $sWindows
EndFunc

; Clicks a button of another window. The app handles the click while the
; call waits, and the call ends whether the app did or hung: True when the
; click reached the app.
Func _SmokeClick($hButton)
    Local $aSent = DllCall("user32.dll", "ulong_ptr", "SendMessageTimeoutW", "hwnd", $hButton, _
                           "uint", $SMOKE_CLICK, "ptr", 0, "ptr", 0, "uint", $SMOKE_BLOCK, _
                           "uint", $SMOKE_CLICK_TIMEOUT, "ulong_ptr*", 0)
    If @error Then Return False
    Return $aSent[0] <> 0
EndFunc

; Writes an image of a window as it is on screen: its own content only.
Func _SmokeCapture($hWnd, $sName)
    Local $sPath = $SMOKE_PROOF_DIR & "\" & $sName & ".png"
    Local $sWhy = "the window has no position"
    FileDelete($sPath)

    Local $aPos = WinGetPos($hWnd)
    If IsArray($aPos) Then
        ; The full-content flag gives a black image on some systems; the
        ; plain call is the fallback
        Local $aFlags[2] = [$SMOKE_FULL_CONTENT, 0]
        For $i = 0 To 1
            $sWhy = _SmokePrint($hWnd, $aFlags[$i], $aPos, $sPath)
            If $sWhy = "" Then ExitLoop
        Next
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

; Prints what the app wrote to its log last - its way from the start to the
; end -, twelve lines at most and without any path in it.
Func _SmokeLog($sExe)
    Local $sLog = StringLeft($sExe, StringInStr($sExe, "\", 0, -1) - 1) & "\logs\gui-slider.log"
    Local $sText = FileRead($sLog)
    If $sText = "" Then Return

    Local $aLines = StringSplit(StringStripCR($sText), @LF)
    Local $sKeep = ""
    For $i = 1 To $aLines[0]
        If StringRegExp($aLines[$i], "gestartet|beendet|Beende Programm|Schlie|WARNING|ERROR|Modus") Then
            $sKeep &= $aLines[$i] & @LF
        EndIf
    Next
    If $sKeep = "" Then Return

    Local $aKeep = StringSplit(StringTrimRight($sKeep, 1), @LF)
    Local $iFrom = $aKeep[0] - 11
    If $iFrom < 1 Then $iFrom = 1
    For $i = $iFrom To $aKeep[0]
        ConsoleWrite("[log] " & StringRegExpReplace($aKeep[$i], "[A-Za-z]:\\.*", "<path>") & @CRLF)
    Next
EndFunc
