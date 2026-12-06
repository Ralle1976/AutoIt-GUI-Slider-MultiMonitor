#cs ----------------------------------------------------------------------------
 Visual proof of the monitor visualizer

 Writes PNG images of what the visualizer draws - the back buffer of the
 real visualizer window, filled by the same functions the app uses - and
 checks the drawn pixels against the window they describe (proof_pixels.au3).

 capture_proof.au3          render: ten desk layouts drawn from synthetic
                            monitor data, the same images on every machine
                            (the default; part of the gate) - and three of
                            them again at a forced display scaling of 200 %
 capture_proof.au3 live     live: the real desk of this machine, the window
                            moved through the public _SliderSystem_* functions,
                            and the windows of the app - the configuration
                            dialog and the main window - measured while they
                            belong to this script (proof_windows.au3) - and
                            the visualizer asked to draw itself again, after
                            a frame and in the middle of one
                            (proof_repaint.au3) - and what it does at rest:
                            nothing, as long as its picture does not change
                            (proof_frame.au3)

 The images go to tests/output/proof/. Nothing but the windows of this
 script is drawn or read.

 Exit code 1 and an [ERROR] line when a check fails.
#ce ----------------------------------------------------------------------------

#include "../SliderSystem.au3"
#include "assert.au3"
#include "proof_pixels.au3"
#include "proof_text.au3"
#include "proof_windows.au3"
#include "proof_repaint.au3"
#include "proof_frame.au3"

Func _ProofRenderMode()
    Local $aTwo[2] = [1.0, 1.0]
    Local $aMixed[2] = [1.0, 1.5]

    ; Two monitors with a desk-wide gap between them
    Local $aFlatGap[8] = [1920, 1080, 0, 0, 1920, 1080, 3000, 0]
    Local $aGap = _ProofDesk($aFlatGap)

    ; A wide monitor below a small one, no gap - the upper one has the higher
    ; number, so it is drawn after the lower one
    Local $aFlatStack[8] = [2560, 1440, 0, 1080, 1920, 1080, 320, 0]
    Local $aStack = _ProofDesk($aFlatStack)

    ; Two monitors sharing an edge
    Local $aFlatSeam[8] = [1920, 1080, 0, 0, 1920, 1080, 1920, 0]
    Local $aSeam = _ProofDesk($aFlatSeam)

    ; A small monitor to the left of a wide one, no gap: the left one has the
    ; higher number, so its shadow falls on the wide one
    Local $aFlatWest[8] = [2560, 1440, 1920, 0, 1920, 1080, 0, 0]
    Local $aWest = _ProofDesk($aFlatWest)

    ; Twelve in a row: four rows of legend
    Local $aTwelve[12] = [1.0, 1.25, 1.5, 2.0, 1.0, 1.25, 1.5, 2.0, 1.0, 1.25, 1.5, 2.0]
    Local $aFlatRow[48]
    For $i = 0 To 11
        $aFlatRow[$i * 4] = 1920
        $aFlatRow[$i * 4 + 1] = 1080
        $aFlatRow[$i * 4 + 2] = $i * 1940
        $aFlatRow[$i * 4 + 3] = 0
    Next
    Local $aRow = _ProofDesk($aFlatRow)

    Local $aFlatOne[4] = [3840, 2160, 0, 0]
    Local $aSingle = _ProofDesk($aFlatOne)
    Local $aOne[1] = [2.0]

    ; A desk of three: a wide one, a portrait one to its right, one more
    ; across a gap to the left
    Local $aFlatDesk[12] = [2560, 1440, 0, 0, 1440, 2560, 2560, -1200, 1920, 1200, -2600, 120]
    Local $aDesk = _ProofDesk($aFlatDesk)
    Local $aThree[3] = [1.0, 1.5, 1.0]

    ; The real visualizer; the slider window is a stand-in that stays hidden
    Local $hWindow = GUICreate("", $g_iGUIWidth, $g_iGUIHeight, 0, 0, BitOR($WS_POPUP, $WS_BORDER))
    $g_hMainGUI = $hWindow
    _ProofUseDesk($aGap, $aTwo)

    If Not _InitVisualization() Then
        ConsoleWrite("[ERROR] the visualizer did not initialize" & @CRLF)
        GUIDelete($hWindow)
        Exit 1
    EndIf
    GUISetState(@SW_HIDE, $g_hVisualizerGUI)

    _ProofRender("render-gap", $aGap, $aTwo, 2, 3300, 300, "")
    _ProofCheckJoin(1, 2, True)

    _ProofRender("render-stacked", $aStack, $aMixed, 2, 1000, 400, "")
    _ProofCheckJoin(1, 2, False)
    _ProofCheckSeam(1, $POS_TOP)

    _ProofRender("render-west-neighbour", $aWest, $aTwo, 1, 1920 + 700, 300, "")
    _ProofCheckJoin(1, 2, False)
    _ProofCheckSeam(1, $POS_LEFT)

    ; Parked at the edge the second monitor shares with the first: the body of
    ; the window hangs over the first, the visible edge lies on the second
    _ProofRender("render-seam-left", $aSeam, $aTwo, 2, 0, 0, $POS_LEFT)

    _ProofRender("render-row12", $aRow, $aTwelve, 10, 0, 0, $POS_BOTTOM)

    _ProofRender("render-single", $aSingle, $aOne, 1, 1500, 900, "")

    ; The window in the corner of the number: the number gives way to it
    _ProofRender("render-corner", $aSingle, $aOne, 1, 0, 0, "")

    _ProofRender("render-desk-in", $aDesk, $aThree, 1, 1070, 600, "")
    _ProofRender("render-desk-left", $aDesk, $aThree, 1, 0, 0, $POS_LEFT)
    _ProofRender("render-desk-right", $aDesk, $aThree, 2, 0, 0, $POS_RIGHT)
    _ProofFrameInfo("render")
    _ProofCheckTexts("render")

    ; A machine with 200 % display scaling, forced: The visualizer starts
    ; again and takes the factor instead of measuring it
    _CloseVisualization()
    $g_fVisFactor = 2
    If Not _InitVisualization() Then
        ConsoleWrite("[ERROR] the visualizer did not initialize at 200 percent" & @CRLF)
        GUIDelete($hWindow)
        Exit 1
    EndIf
    GUISetState(@SW_HIDE, $g_hVisualizerGUI)
    _ProofScaleMode($aSingle, $aOne, $aDesk, $aThree)

    GUIDelete($hWindow)
    $g_hMainGUI = 0
    _CloseVisualization()
    _TFinish()
EndFunc

; The drawing at 200 % display scaling, forced: The window and the image are
; twice as large, the pixels are read in the units of the layout, the mouse
; and the click come in pixels of the window, and the texts still fit.
Func _ProofScaleMode($aSingle, $aOne, $aDesk, $aThree)
    Local $iWidth = _GDIPlus_ImageGetWidth($g_hBitmap)
    Local $iHeight = _GDIPlus_ImageGetHeight($g_hBitmap)
    Local $sWindow = "unknown"
    Local $aWindow = WinGetClientSize($g_hVisualizerGUI)
    If IsArray($aWindow) Then $sWindow = $aWindow[0] & "x" & $aWindow[1]
    ConsoleWrite("[info] visualizer factor " & $g_fVisFactor & ": image " & $iWidth & "x" & $iHeight & _
                 " pixel, window " & $sWindow & @CRLF)
    _TCheck($iWidth = 2 * $g_iVisWidth And $iHeight = 2 * $g_iVisHeight, "scale 2: the image is twice the layout")

    _ProofRender("render2x-corner", $aSingle, $aOne, 1, 0, 0, "")
    _ProofRender("render2x-desk-in", $aDesk, $aThree, 1, 1070, 600, "")
    _ProofRender("render2x-desk-left", $aDesk, $aThree, 1, 0, 0, $POS_LEFT)
    _ProofCheckJoin(1, 2, False)
    _ProofCheckTexts("scale 2")

    ; The mouse and a click on the desk of three, in pixels of the window
    Local $aRects = 0
    If Not _BuildVisualLayout($aRects) Then Return _TCheck(False, "the visualizer builds a layout")

    $g_iHoveredMonitor = 0
    $g_iLastHoveredMonitor = 0
    _ProofMouseTo($aRects, 2)
    _TCheck($g_iHoveredMonitor = 2, "scale 2: the mouse over monitor 2 hovers monitor 2")
    _ProofMouseTo($aRects, 3)
    _TCheck($g_iHoveredMonitor = 3, "scale 2: the mouse over monitor 3 hovers monitor 3")

    ; The middle of the gap between monitor 3 and monitor 1
    _ProofMouseAt(Int((($aRects[3][0] + $aRects[3][2]) + $aRects[1][0]) / 2 * $g_fVisFactor), _
                  Int(($aRects[3][1] + $aRects[3][3] / 2) * $g_fVisFactor))
    _TCheck($g_iHoveredMonitor = 0, "scale 2: the gap between monitor 3 and monitor 1 hovers nothing")

    ; A click on another monitor brings the window there, in pixels of the
    ; window. Only the number of the monitor used to change; the update read
    ; the monitor of the window back, and the click changed nothing.
    Local $iX = Int(($aRects[3][0] + $aRects[3][2] / 2) * $g_fVisFactor)
    Local $iY = Int(($aRects[3][1] + $aRects[3][3] / 2) * $g_fVisFactor)
    _OnVisualizerClick($g_hVisualizerGUI, 0, 0, BitOR($iX, BitShift($iY, -16)))
    _TCheck($g_iCurrentScreenNumber = 3, "scale 2: a click on monitor 3 makes it the current monitor")
    Local $bOnMonitor = False
    Local $aMain = WinGetPos($g_hMainGUI)
    If IsArray($aMain) Then
        $iX = Int($aMain[0] + $aMain[2] / 2)
        $iY = Int($aMain[1] + $aMain[3] / 2)
        $bOnMonitor = ($iX >= $g_aMonitors[3][2] And $iX < $g_aMonitors[3][2] + $g_aMonitors[3][0] And _
                       $iY >= $g_aMonitors[3][3] And $iY < $g_aMonitors[3][3] + $g_aMonitors[3][1])
    Else
        ConsoleWrite("[info] the stand-in window has no position" & @CRLF)
    EndIf
    _TCheck($bOnMonitor, "scale 2: the click brought the window to monitor 3")
    _ProofSave("render2x-click")
    _ProofFrameInfo("scale 2")
EndFunc

; A mouse move to the middle of a drawn monitor, in pixels of the window
Func _ProofMouseTo($aRects, $iMonitor)
    _ProofMouseAt(Int(($aRects[$iMonitor][0] + $aRects[$iMonitor][2] / 2) * $g_fVisFactor), _
                  Int(($aRects[$iMonitor][1] + $aRects[$iMonitor][3] / 2) * $g_fVisFactor))
EndFunc

; A mouse move to a point of the window, the way Windows tells it to the visualizer
Func _ProofMouseAt($iX, $iY)
    _OnVisualizerMouseMove($g_hVisualizerGUI, 0, 0, BitOR($iX, BitShift($iY, -16)))
EndFunc

; What a frame costs: twenty draws of the visualizer, timed. The number
; tells whether the drawing stays quick at a display scaling - the slider
; draws the map again at every step of its way.
Func _ProofFrameInfo($sTag)
    Local $iTimer = TimerInit()
    For $i = 1 To 20
        _DrawVisualization()
    Next
    ConsoleWrite("[info] " & $sTag & ": " & Round(TimerDiff($iTimer) / 20, 1) & " ms per frame at factor " & $g_fVisFactor & @CRLF)
EndFunc

; Parks the window at one side, through the public function of the direction.
Func _ProofSlideOut($sSide)
    Switch $sSide
        Case $POS_LEFT
            _SliderSystem_SlideLeft()
        Case $POS_RIGHT
            _SliderSystem_SlideRight()
        Case $POS_TOP
            _SliderSystem_SlideUp()
        Case Else
            _SliderSystem_SlideDown()
    EndSwitch
EndFunc

Func _ProofLiveMode()
    ; The facade opens the log itself: the file goes to the temp directory
    Local $sLogFile = @TempDir & "\gui-slider-proof.log"
    $g_sLogFilePath = $sLogFile

    Local $hGUI = GUICreate("Slider System Proof", $g_iGUIWidth, $g_iGUIHeight)
    GUISetState(@SW_SHOW, $hGUI)
    $g_iAnimationSpeed = 1     ; keep the proof short - the animation takes both
    $g_iSlideSteps = 4

    If Not _SliderSystem_Init($hGUI) Then
        ConsoleWrite("[ERROR] live: the slider system did not initialize" & @CRLF)
        GUIDelete($hGUI)
        Exit 1
    EndIf
    _SliderSystem_EnableVisualizer(True)
    _SliderSystem_SetMode("Direct")     ; every direction parks the window

    Local $sWindow = "unknown"
    Local $aWindow = WinGetClientSize($g_hVisualizerGUI)
    If IsArray($aWindow) Then $sWindow = $aWindow[0] & "x" & $aWindow[1]
    ConsoleWrite("[info] visualizer factor " & $g_fVisFactor & ": image " & _GDIPlus_ImageGetWidth($g_hBitmap) & _
                 "x" & _GDIPlus_ImageGetHeight($g_hBitmap) & " pixel, window " & $sWindow & @CRLF)
    _ProofFrameAtRest()

    Local $iCount = $g_aMonitors[0][0]
    Local $iStart = _SliderSystem_GetCurrentMonitor()

    ; The window on every monitor of this desk, one after the other
    For $i = 1 To $iCount
        _CenterOnMonitor($hGUI, $i)
        $g_iHoveredMonitor = 0
        _SliderSystem_UpdateVisualizer()
        _TCheck(_SliderSystem_GetCurrentMonitor() = $i, "live: the window on monitor " & $i & " makes it the current monitor")
        _ProofCheckMonitors($i)
        _ProofCheckMarker($i, "")
        _ProofCheckMarkerHides($i, $i)
        _ProofSave("live-monitor-" & $i)
    Next
    _ProofFrameInfo("live")
    _ProofCheckTexts("live")
    _ProofRepaint("after a frame", False)
    _ProofRepaint("in the middle of a frame", True)

    ; Parked at every edge, and back in after each
    Local $aSides[4] = [$POS_LEFT, $POS_RIGHT, $POS_TOP, $POS_BOTTOM]
    For $i = 0 To 3
        _CenterOnMonitor($hGUI, $iStart)
        _ProofSlideOut($aSides[$i])
        Local $bOut = _SliderSystem_IsSlideOut()
        Local $sAt = _SliderSystem_GetSlidePosition()
        _TCheck($bOut And $sAt = $aSides[$i], "live: the window is parked at " & $aSides[$i])
        $g_iHoveredMonitor = 0
        _SliderSystem_UpdateVisualizer()
        _ProofCheckMarker($iStart, $aSides[$i])
        _ProofSave("live-parked-" & StringLower($aSides[$i]))
        _SliderSystem_SlideIn()
        _TCheck(_SliderSystem_IsSlideOut() = False, "live: the window is back in from " & $aSides[$i])
    Next

    _ProofConfigDialog()

    _SliderSystem_EnableVisualizer(False)
    _SliderSystem_Cleanup()
    GUIDelete($hGUI)
    _ProofMonitorNumber()
    _ProofMainWindow()
    FileDelete($sLogFile)
    _TFinish()
EndFunc

DirCreate($g_sProofDir)

Local $sMode = "render"
If $CmdLine[0] >= 1 Then $sMode = $CmdLine[1]

If $sMode = "live" Then
    ConsoleWrite("=== Proof: the visualizer on this desk ===" & @CRLF)
    _InitDpiAwareness()
    _ProofLiveMode()
EndIf

ConsoleWrite("=== Proof: the visualizer on ten desk layouts, and again at 200 % ===" & @CRLF)
_ProofRenderMode()
