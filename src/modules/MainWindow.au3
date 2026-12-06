#include-once
#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include <StaticConstants.au3>
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "DpiAwareness.au3"
#include "WindowFont.au3"

; ==========================================
; Hauptfenster
;
; Baut das Haupt-GUI: Titel, Monitor-Info, die fuenf Tasten und die
; Statuszeile. Die Masse stehen in Einheiten von 100 % Anzeigeskalierung
; und wachsen mit der Anzeigeskalierung des Monitors, auf dem das Fenster
; steht (_ScaleGui in DpiAwareness.au3) - so wie eine Schrift in Punkt. Die
; Ereignisse verbindet main.au3 mit den Funktionen in GUIControl.au3: Hier
; drinnen waeren sie fuer AutoIt undefiniert, das jede Datei fuer sich prueft.
;
; Die Lage der Controls steht in denselben Einheiten - sie wird beim Wechsel
; des Monitors mit dem Faktor des neuen Monitors neu angelegt.
;
; Die Schriften entstehen hier selbst, mit der Hoehe in Pixeln, die der
; Monitor verlangt: AutoIt rechnet eine Schrift in Punkt mit dem Bildschirm
; des Prozesses um - nicht mit dem Monitor, auf dem das Fenster steht. Auf
; dem Gate-Rechner gemessen: eine Schrift in Punkt bleibt auf allen drei
; Monitoren gleich gross (193x24 Pixel), auch wenn der Monitor die doppelte
; DPI hat. Mit der eigenen Schrift wächst sie mit dem Monitor.
; ==========================================

; Die Controls des Hauptfensters: ihre Lage in Einheiten von 100 %
; Anzeigeskalierung, ihre Schrift und das Control selbst.
; [x, y, Breite, Hoehe, Schrift, Control]
Global $g_aMainGuiLayout[8][6]

; Die Schriften des Hauptfensters: Punkte, Gewicht und die erzeugte Schrift.
; 0 = der Titel, 1 = die Monitor-Info, 2 = die Statuszeile und die Tasten.
Global $g_aMainGuiFonts[3][3]

; Die DPI, mit der die Schriften zuletzt entstanden sind. Eine andere DPI
; bedeutet: das Fenster steht auf einem anderen Monitor.
Global $g_iMainGuiFontDpi = 0

; Das Fenster der App - nicht das Fenster eines Hosts, der die UDF
; einbindet. In $g_hMainGUI steht das Fenster, das der Schieber fährt; bei
; einem Host ist das sein Fenster, und seine Anzeigeskalierung zu setzen
; waere nicht die Aufgabe dieses Programms.
Global $g_bAppMainGui = False

; Erstellt das Haupt-GUI
Func _CreateMainGUI()
    ; Die Masse der Schriften in Punkt
    $g_aMainGuiFonts[0][0] = 16
    $g_aMainGuiFonts[0][1] = 800
    $g_aMainGuiFonts[1][0] = 10
    $g_aMainGuiFonts[1][1] = 400
    $g_aMainGuiFonts[2][0] = 9
    $g_aMainGuiFonts[2][1] = 400

    ; GUI erstellen
    $g_hMainGUI = GUICreate("Multi-Monitor Slider", _ScaleGui($g_iGUIWidth), _ScaleGui($g_iGUIHeight), -1, -1, _
                            BitOR($WS_POPUP, $WS_BORDER), BitOR($WS_EX_TOOLWINDOW, $WS_EX_TOPMOST))

    If Not IsHWnd($g_hMainGUI) Then
        MsgBox(16, "Fehler", "GUI konnte nicht erstellt werden!")
        Return False
    EndIf

    ; GUI-Hintergrund
    GUISetBkColor(0x2B2B2B, $g_hMainGUI)

    ; Titel-Label
    Local $lblTitle = _MainGuiLabel(0, "Multi-Monitor Slider", 10, 10, _
                                     $g_iGUIWidth - 20, 30, $SS_CENTER, 0)
    GUICtrlSetColor($lblTitle, 0xFFFFFF)

    ; Monitor-Info Label
    Local $lblMonitorInfo = _MainGuiLabel(1, "Monitor: " & $g_iCurrentScreenNumber, 10, 50, _
                                          $g_iGUIWidth - 20, 20, $SS_CENTER, 1)
    GUICtrlSetColor($lblMonitorInfo, 0xAAAAAA)

    ; Kontroll-Buttons
    Local $btnLeft = _MainGuiButton(2, "◄", 10, 80, 60, 40)
    Local $btnRight = _MainGuiButton(3, "►", $g_iGUIWidth - 70, 80, 60, 40)
    Local $btnUp = _MainGuiButton(4, "▲", ($g_iGUIWidth - 60) / 2, 80, 60, 40)
    Local $btnDown = _MainGuiButton(5, "▼", ($g_iGUIWidth - 60) / 2, 130, 60, 40)

    ; Center Button
    Local $btnCenter = _MainGuiButton(6, "Center", ($g_iGUIWidth - 100) / 2, 190, 100, 30)

    ; Status-Label
    Local $lblStatus = _MainGuiLabel(7, "Bereit", 10, $g_iGUIHeight - 30, _
                                     $g_iGUIWidth - 20, 20, $SS_CENTER, 2)
    GUICtrlSetColor($lblStatus, 0x00FF00)

    ; Speichere Control-IDs global für späteren Zugriff
    $g_idLblMonitorInfo = $lblMonitorInfo
    $g_idLblStatus = $lblStatus
    $g_idBtnLeft = $btnLeft
    $g_idBtnRight = $btnRight
    $g_idBtnUp = $btnUp
    $g_idBtnDown = $btnDown
    $g_idBtnCenter = $btnCenter

    ; Die Schriften sind mit der DPI des Monitors entstanden, auf dem das
    ; Fenster jetzt steht.
    $g_iMainGuiFontDpi = _GetWindowDpi($g_hMainGUI)
    $g_bAppMainGui = True

    Return True
EndFunc

; Legt ein Label an und merkt sich seine Lage in Einheiten von 100 %
; Anzeigeskalierung - die Lage wird beim Wechsel des Monitors mit dem
; Faktor des neuen Monitors neu angelegt.
Func _MainGuiLabel($iIndex, $sText, $iX, $iY, $iWidth, $iHeight, $iStyle, $iFont)
    $g_aMainGuiLayout[$iIndex][0] = $iX
    $g_aMainGuiLayout[$iIndex][1] = $iY
    $g_aMainGuiLayout[$iIndex][2] = $iWidth
    $g_aMainGuiLayout[$iIndex][3] = $iHeight
    $g_aMainGuiLayout[$iIndex][4] = $iFont
    $g_aMainGuiLayout[$iIndex][5] = GUICtrlCreateLabel($sText, _ScaleGui($iX), _ScaleGui($iY), _
                                                       _ScaleGui($iWidth), _ScaleGui($iHeight), $iStyle)
    _SetMainGuiFont($iIndex)
    Return $g_aMainGuiLayout[$iIndex][5]
EndFunc

; Legt eine Taste an und merkt sich ihre Lage in Einheiten von 100 %
; Anzeigeskalierung.
Func _MainGuiButton($iIndex, $sText, $iX, $iY, $iWidth, $iHeight)
    $g_aMainGuiLayout[$iIndex][0] = $iX
    $g_aMainGuiLayout[$iIndex][1] = $iY
    $g_aMainGuiLayout[$iIndex][2] = $iWidth
    $g_aMainGuiLayout[$iIndex][3] = $iHeight
    $g_aMainGuiLayout[$iIndex][4] = 2
    $g_aMainGuiLayout[$iIndex][5] = GUICtrlCreateButton($sText, _ScaleGui($iX), _ScaleGui($iY), _
                                                        _ScaleGui($iWidth), _ScaleGui($iHeight))
    _SetMainGuiFont($iIndex)
    Return $g_aMainGuiLayout[$iIndex][5]
EndFunc

; Das Fenster eines Controls: AutoIt gibt dem Control eine Nummer, Windows
; ein Fenster. ControlGetHandle findet es ueber die Nummer.
Func _ControlWindow($hWnd, $iControl)
    If $iControl = 0 Then Return 0
    Local $hControl = ControlGetHandle($hWnd, "", $iControl)
    Return $hControl
EndFunc

; Setzt die Lage und die Groesse eines Controls: SetWindowPos stellt beides,
; ohne den Z-Order zu aendern (SWP_NOZORDER).
Func _MoveControl($hControl, $iX, $iY, $iWidth, $iHeight)
    If $hControl = 0 Then Return False
    DllCall("user32.dll", "bool", "SetWindowPos", "hwnd", $hControl, "hwnd", 0, _
            "int", $iX, "int", $iY, "int", $iWidth, "int", $iHeight, "uint", 0x0004)
    Return True
EndFunc

; Die Schrift eines Controls: ihre Hoehe in Pixeln, aus den Punkten und der
; DPI des Monitors, auf dem das Fenster steht.
Func _CreateMainGuiFont($iPoints, $iWeight)
    Return _CreateWindowFont($iPoints, $iWeight, _GetWindowDpi($g_hMainGUI))
EndFunc

; Setzt die Schrift eines Controls: die Schrift des Monitors, auf dem das
; Fenster steht.
Func _SetMainGuiFont($iIndex)
    Local $iFont = $g_aMainGuiLayout[$iIndex][4]
    If $iFont < 0 Then Return False
    Local $iControl = $g_aMainGuiLayout[$iIndex][5]
    If $iControl = 0 Then Return False
    If $g_aMainGuiFonts[$iFont][2] = 0 Then
        $g_aMainGuiFonts[$iFont][2] = _CreateMainGuiFont($g_aMainGuiFonts[$iFont][0], $g_aMainGuiFonts[$iFont][1])
    EndIf
    If $g_aMainGuiFonts[$iFont][2] = 0 Then Return False

    ; WM_SETFONT: die Schrift, mit der das Control zeichnet
    Local $hControl = _ControlWindow($g_hMainGUI, $iControl)
    If $hControl = 0 Then Return False
    Return _SetControlFont($hControl, $g_aMainGuiFonts[$iFont][2])
EndFunc

; Setzt die Schriften aller Controls neu: das Fenster steht jetzt auf einem
; anderen Monitor, und die Schriften entstehen mit dessen DPI. Solange die
; DPI des Fensters dieselbe ist, bleiben die Schriften stehen.
Func _RefreshMainGuiFonts()
    Local $iDpi = _GetWindowDpi($g_hMainGUI)
    If $iDpi <= 0 Then Return False
    If $iDpi = $g_iMainGuiFontDpi Then Return False

    ; Die neuen Schriften zuerst, die alten danach weg: ein Control zeichnet
    ; mit der Schrift, die es hat.
    Local $aOld[3]
    For $i = 0 To UBound($g_aMainGuiFonts) - 1
        $aOld[$i] = $g_aMainGuiFonts[$i][2]
        $g_aMainGuiFonts[$i][2] = _CreateMainGuiFont($g_aMainGuiFonts[$i][0], $g_aMainGuiFonts[$i][1])
    Next
    For $i = 0 To UBound($g_aMainGuiLayout) - 1
        _SetMainGuiFont($i)
    Next
    For $i = 0 To UBound($aOld) - 1
        _DeleteWindowFont($aOld[$i])
    Next
    $g_iMainGuiFontDpi = $iDpi
    Return True
EndFunc

; Gibt die Schriften des Hauptfensters frei - sie gehoeren dem Prozess, nicht
; dem Fenster.
Func _DeleteMainGuiFonts()
    For $i = 0 To UBound($g_aMainGuiFonts) - 1
        If $g_aMainGuiFonts[$i][2] <> 0 Then
            _DeleteWindowFont($g_aMainGuiFonts[$i][2])
            $g_aMainGuiFonts[$i][2] = 0
        EndIf
    Next
    $g_iMainGuiFontDpi = 0
    Return True
EndFunc

; Legt das Hauptfenster und seine Controls fuer einen Faktor an: die
; Fenster der App wachsen mit der Anzeigeskalierung des Monitors, auf dem
; sie stehen. Das Fenster waechst um seine Mitte - so bleibt es, wo der
; Nutzer es hingestellt hat.
Func _LayoutMainGui($fScale)
    If $fScale <= 0 Then $fScale = _GetGuiScale()

    For $i = 0 To UBound($g_aMainGuiLayout) - 1
        Local $iControl = $g_aMainGuiLayout[$i][5]
        If $iControl = 0 Then ContinueLoop
        Local $hControl = _ControlWindow($g_hMainGUI, $iControl)
        If $hControl = 0 Then ContinueLoop
        _MoveControl($hControl, _
                     Int($g_aMainGuiLayout[$i][0] * $fScale + 0.5), _
                     Int($g_aMainGuiLayout[$i][1] * $fScale + 0.5), _
                     Int($g_aMainGuiLayout[$i][2] * $fScale + 0.5), _
                     Int($g_aMainGuiLayout[$i][3] * $fScale + 0.5))
    Next

    ; Das Fenster selbst: Breite und Hoehe stehen in Einheiten, die Position
    ; bleibt in der Mitte des Fensters.
    If IsHWnd($g_hMainGUI) Then
        Local $aPos = WinGetPos($g_hMainGUI)
        Local $aClient = WinGetClientSize($g_hMainGUI)
        If IsArray($aPos) And IsArray($aClient) Then
            Local $iWidth = Int($g_iGUIWidth * $fScale + 0.5)
            Local $iHeight = Int($g_iGUIHeight * $fScale + 0.5)
            ; Der Rahmen des Fensters gehoert nicht zum Inhalt - er wird
            ; gemessen, damit der Inhalt die gewuenschte Groesse bekommt.
            Local $iFrameW = $aPos[2] - $aClient[0]
            Local $iFrameH = $aPos[3] - $aClient[1]
            Local $iLeft = $aPos[0] + Int(($aClient[0] - $iWidth) / 2)
            Local $iTop = $aPos[1] + Int(($aClient[1] - $iHeight) / 2)
            WinMove($g_hMainGUI, "", $iLeft, $iTop, $iWidth + $iFrameW, $iHeight + $iFrameH)
        EndIf
    EndIf

    Return True
EndFunc

; Setzt die Anzeigeskalierung der Fenster und legt das Hauptfenster neu an.
; Wird vor der Fahrt zu einem anderen Monitor aufgerufen: das Parkziel
; haengt an der Groesse des Fensters. Ein geparktes Fenster behaelt seine
; Groesse - es wurde mit dem Faktor des Monitors geparkt, auf dem es steht,
; und es wird neu gemessen, wenn es wieder einfährt.
; True, wenn sich der Faktor geaendert hat.
Func _ScaleMainGuiTo($iMonitor)
    If Not $g_bAppMainGui Then Return False
    If $iMonitor < 1 Then Return False
    Local $fScale = _GetMonitorScale($iMonitor)
    If $fScale <= 0 Then Return False
    If Not _SetGuiScale($fScale) Then Return False

    ; Der sichtbare Rand am Monitor ist so breit wie die uebrigen Masse der
    ; App - sonst waere er auf einem Monitor mit grosser Skalierung kaum
    ; noch zu greifen.
    $g_iVisibleEdgePixels = Int(8 * $fScale + 0.5)
    If $g_iVisibleEdgePixels < 1 Then $g_iVisibleEdgePixels = 1

    If $g_bWindowIsOut Then Return True
    _LayoutMainGui($fScale)
    Return True
EndFunc

; Legt das Hauptfenster neu an: seine Groesse, die Lage seiner Controls und
; die Schriften. Wird aufgerufen, wenn das Fenster auf dem Monitor steht,
; fuer den der Faktor gesetzt wurde - etwa nachdem es wieder eingefahren
; ist.
Func _ApplyMainGuiScale()
    If Not $g_bAppMainGui Then Return False
    If Not IsHWnd($g_hMainGUI) Then Return False
    If $g_bWindowIsOut Then Return False
    _LayoutMainGui($g_fGuiScale)
    _RefreshMainGuiFonts()
    Return True
EndFunc
