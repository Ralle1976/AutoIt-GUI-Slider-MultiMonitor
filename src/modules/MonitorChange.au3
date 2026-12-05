#include-once
#include <WindowsConstants.au3>
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "Logging.au3"
#include "MonitorDetection.au3"
#include "SliderLogic.au3"
#include "GUIControl.au3"
#include "Visualization.au3"

; ==========================================
; Monitor Change Module
;
; Erkennt Laufzeit-Aenderungen des Monitor-Layouts - Monitor an- oder
; abgesteckt, umsortiert oder in der Aufloesung geaendert - und bringt
; den internen Zustand wieder in Ordnung.
;
; Ohne diese Logik bleiben Monitor-Geometrie, physisches Mapping und
; Visualizer auf dem Stand des Programmstarts stehen: der Slider faehrt
; dann auf Koordinaten eines Monitors, den es nicht mehr gibt.
;
; Zwei Erkennungswege, weil WM_DISPLAYCHANGE nicht in jeder Umgebung
; ankommt (abgeschirmte Sitzung, entfernte Desktop, some Virtual-Display-
; Treiber):
;   1. WM_DISPLAYCHANGE meldet die Aenderung sofort.
;   2. Der Abgleich der Layout-Signatur in der Hauptschleife ist der
;      garantierte Weg und faengt alles auf, was die Nachricht verpasst.
; ==========================================

; Baut eine stabile Signatur des Monitor-Layouts.
; Enthaelt Anzahl und Rechteck je Monitor - eine Aenderung an Groesse,
; Position oder Anzahl erzeugt eine andere Signatur.
Func _GetMonitorLayoutFingerprint($aMonitors)
    If Not IsArray($aMonitors) Then Return ""
    If $aMonitors[0][0] < 1 Then Return ""

    Local $sFingerprint = "n=" & $aMonitors[0][0]
    For $i = 1 To $aMonitors[0][0]
        $sFingerprint &= "|" & $aMonitors[$i][0] & "x" & $aMonitors[$i][1] & _
                        "@" & $aMonitors[$i][2] & "," & $aMonitors[$i][3]
    Next

    Return $sFingerprint
EndFunc

; Liest das aktuelle Monitor-Layout direkt aus der WinAPI, ohne den
; internen Zustand zu veraendern.
; Wird benutzt, um eine Layout-Aenderung zu erkennen, bevor die globale
; Geometrie ueberschrieben wird - der autoritative Detect-Lauf setzt
; $g_aMonitors, das darf ein reiner Vergleich nicht tun.
Func _ProbeMonitorLayout()
    Local $tData = DllStructCreate("int Count;handle Monitors[12]")

    Local $hCallback = DllCallbackRegister("_MonitorEnumCallback", "bool", "handle;handle;ptr;lparam")
    If $hCallback = 0 Then
        _LogError("DllCallbackRegister fehlgeschlagen - Layout-Aenderung nicht erkennbar")
        Return ""
    EndIf

    Local $aEnum = DllCall("user32.dll", "bool", "EnumDisplayMonitors", "handle", 0, "ptr", 0, _
                           "ptr", DllCallbackGetPtr($hCallback), "lparam", DllStructGetPtr($tData))
    DllCallbackFree($hCallback)

    If @error Then
        _LogError("EnumDisplayMonitors fehlgeschlagen - Layout-Aenderung nicht erkennbar")
        Return ""
    EndIf
    If Not $aEnum[0] Then Return ""

    Local $iCount = DllStructGetData($tData, "Count")
    If $iCount < 1 Then Return ""
    If $iCount > 12 Then $iCount = 12

    ; Gleicher Koordinatenraum wie $g_aMonitors, sonst vergleichen wir
    ; virtualisierte mit physischen Werten.
    Local $aProbe[$iCount + 1][4]
    $aProbe[0][0] = $iCount

    For $i = 1 To $iCount
        Local $hMonitor = DllStructGetData($tData, "Monitors", $i)

        Local $tMonitorInfo = DllStructCreate("dword Size;int Left;int Top;int Right;int Bottom;int WorkLeft;int WorkTop;int WorkRight;int WorkBottom;dword Flags")
        DllStructSetData($tMonitorInfo, "Size", DllStructGetSize($tMonitorInfo))

        Local $aInfo = DllCall("user32.dll", "bool", "GetMonitorInfo", "handle", $hMonitor, "ptr", DllStructGetPtr($tMonitorInfo))
        If @error Then Return ""
        If Not $aInfo[0] Then Return ""

        Local $iLeft = DllStructGetData($tMonitorInfo, "Left")
        Local $iTop = DllStructGetData($tMonitorInfo, "Top")

        $aProbe[$i][0] = Int((DllStructGetData($tMonitorInfo, "Right") - $iLeft) * $g_fMonitorCoordinateScale)
        $aProbe[$i][1] = Int((DllStructGetData($tMonitorInfo, "Bottom") - $iTop) * $g_fMonitorCoordinateScale)
        $aProbe[$i][2] = Int($iLeft * $g_fMonitorCoordinateScale)
        $aProbe[$i][3] = Int($iTop * $g_fMonitorCoordinateScale)
    Next

    Return _GetMonitorLayoutFingerprint($aProbe)
EndFunc

; Registriert die Handler fuer Anzeigeraenderungen.
; GUIRegisterMsg gilt fuer alle AutoIt-GUI-Fenster; $hWnd dient nur als
; Gueltigkeitspruefung der Aufrufstelle. Scheitert die Registrierung,
; bleibt der Abgleich der Layout-Signatur in der Hauptschleife aktiv -
; er ist die garantierte Rueckfallebene.
Func _RegisterMonitorChangeHandler($hWnd)
    If $g_bMonitorChangeHandlerActive Then Return True
    If Not IsHWnd($hWnd) Then Return False

    Local $bRegistered = False

    ; AutoIt-GUI-Fenster erhalten WM_DISPLAYCHANGE/WM_DEVICECHANGE ueber
    ; GUIRegisterMsg; ein WndProc-Hook in fremde Fenster wuerde Subclassing
    ; brauchen und ist fuer diesen Zweck nicht noetig.
    Local $bDisplay = GUIRegisterMsg($WM_DISPLAYCHANGE, "_OnMonitorLayoutChanged")
    If $bDisplay Then $bRegistered = True

    Local $bDevice = GUIRegisterMsg($WM_DEVICECHANGE, "_OnMonitorLayoutChanged")
    If $bDevice Then $bRegistered = True

    $g_bMonitorChangeHandlerActive = $bRegistered
    If $bRegistered Then
        _LogInfo("Handler fuer Anzeigeraenderungen registriert")
    Else
        _LogWarning("Handler fuer Anzeigeraenderungen nicht registrierbar - Layout wird per Abgleich erkannt")
    EndIf

    Return $bRegistered
EndFunc

; Callback fuer WM_DISPLAYCHANGE / WM_DEVICECHANGE.
; Die eigentliche Arbeit passiert hier direkt: eine Layout-Aenderung ist
; selten und die Neuerkennung ist schnell genug.
Func _OnMonitorLayoutChanged($hWnd, $iMsg, $iWParam, $iLParam)
    _LogDebug("Anzeigeraenderung gemeldet (Message " & $iMsg & ")")
    _RefreshMonitorLayout()
    Return 0
EndFunc

; Wird regelmaessig aus der Hauptschleife aufgerufen und loest die
; Neuerkennung aus, wenn sich das Monitor-Layout geaendert hat.
Func _CheckMonitorLayoutChange()
    Local $sCurrent = _ProbeMonitorLayout()
    If $sCurrent = "" Then Return False

    ; Erster Aufruf: aktuelles Layout als Referenz merken
    If $g_sMonitorLayoutFingerprint = "" Then
        $g_sMonitorLayoutFingerprint = $sCurrent
        Return False
    EndIf

    If $sCurrent = $g_sMonitorLayoutFingerprint Then Return False

    _LogInfo("Monitor-Layout hat sich geaendert - Neuerkennung wird ausgefuehrt")
    Return _RefreshMonitorLayout()
EndFunc

; Aktualisiert die Monitor-Geometrie nach einer Layout-Aenderung und
; stellt den internen Zustand wieder her.
Func _RefreshMonitorLayout()
    ; Eine laufende Animation zielt auf alte Koordinaten. Sie wird nicht
    ; abgebrochen, sondern beim naechsten Abgleich neu gestartet.
    If $g_bIsAnimating Then
        _LogDebug("Layout-Aenderung waehrend Animation - wird verzoegert")
        Return False
    EndIf

    ; Zustand vor der Neuerkennung sichern, um den aktiven Monitor wieder
    ; zuzuordnen
    Local $iOldCount = $g_aMonitors[0][0]
    Local $iOldCurrent = $g_iCurrentScreenNumber
    Local $iOldLeft = 0
    Local $iOldTop = 0
    Local $iOldWidth = 0
    Local $iOldHeight = 0
    Local $bHadOld = False

    If $iOldCurrent >= 1 And $iOldCurrent <= $iOldCount Then
        $iOldLeft = $g_aMonitors[$iOldCurrent][2]
        $iOldTop = $g_aMonitors[$iOldCurrent][3]
        $iOldWidth = $g_aMonitors[$iOldCurrent][0]
        $iOldHeight = $g_aMonitors[$iOldCurrent][1]
        $bHadOld = True
    EndIf

    ; Autoritative Neuerkennung - aktualisiert $g_aMonitors und das
    ; physische Mapping
    Local $aNewMonitors = _GetMonitors()
    If Not _IsUsableMonitorArray($aNewMonitors) Then
        _LogError("Neuerkennung fehlgeschlagen - vorheriges Layout bleibt aktiv")
        Return False
    EndIf

    ; Aktiven Monitor zuordnen: zuerst der Monitor mit identischem Rechteck
    ; (der Monitor ist nur umsortiert), dann der Monitor, auf dem das
    ; Fenster liegt, zuletzt der primaere Monitor.
    Local $iNewCurrent = 0
    If $bHadOld Then
        $iNewCurrent = _FindMonitorByRect($aNewMonitors, $iOldLeft, $iOldTop, $iOldWidth, $iOldHeight)
    EndIf

    If $iNewCurrent = 0 And IsHWnd($g_hMainGUI) Then
        Local $aPos = WinGetPos($g_hMainGUI)
        If IsArray($aPos) Then
            $iNewCurrent = _GetMonitorAtPoint($aPos[0] + ($aPos[2] / 2), $aPos[1] + ($aPos[3] / 2))
        EndIf
    EndIf

    If $iNewCurrent < 1 Then $iNewCurrent = _GetPrimaryMonitor()
    If $iNewCurrent < 1 Then $iNewCurrent = 1

    $g_iCurrentScreenNumber = $iNewCurrent
    $g_iMonitorChangeCount += 1

    ; Die Signatur aus der Probe uebernehmen: die Erkennung sortiert die
    ; Monitore unter Umstaenden anders als die Enumeration. Aus der
    ; Monitor-Liste gebaut wuerde der Abgleich jede Sekunde erneut ausloesen.
    $g_sMonitorLayoutFingerprint = _ProbeMonitorLayout()

    _LogInfo("Monitor-Layout geaendert (Nr. " & $g_iMonitorChangeCount & "): " & $iOldCount & " -> " & _
             $aNewMonitors[0][0] & " Monitore, aktiver Monitor " & $iOldCurrent & " -> " & $iNewCurrent)

    ; Skalierung und DPI-Faktoren neu berechnen - sie haengen am Layout
    _CalculateScale()

    ; Visualizer auf das neue Layout zeichnen
    _UpdateVisualization()

    ; Liegt das Fenster ausserhalb des neuen virtuellen Desktops, wird es
    ; auf den aktiven Monitor zurueckgeholt. Ein minimiertes Fenster meldet
    ; -32000/-32000 und wird deshalb ausgelassen.
    If IsHWnd($g_hMainGUI) And BitAND(WinGetState($g_hMainGUI), $WIN_STATE_MINIMIZED) = 0 Then
        Local $aPos = WinGetPos($g_hMainGUI)
        If IsArray($aPos) Then
            If _IsWindowOutOfBounds($aPos[0], $aPos[1], $aPos[2], $aPos[3]) Then
                _LogWarning("GUI liegt nach der Layout-Aenderung ausserhalb - wird zentriert")
                _CenterOnMonitor($g_hMainGUI, $iNewCurrent)
            EndIf
        EndIf
    EndIf

    ; Die Slide-Richtung bleibt unangetastet: sie ist eine Nutzerentscheidung,
    ; und jede Slide-Funktion prueft die aktuelle Geometrie ohnehin neu.

    ; Statusanzeige aktualisieren
    If IsHWnd($g_hMainGUI) Then _UpdateMonitorInfo()

    Return True
EndFunc

; Findet den Monitor mit exakt passendem Rechteck (1-basiert, 0 wenn keiner).
Func _FindMonitorByRect($aMonitors, $iLeft, $iTop, $iWidth, $iHeight)
    If Not IsArray($aMonitors) Then Return 0

    For $i = 1 To $aMonitors[0][0]
        If $aMonitors[$i][2] = $iLeft And $aMonitors[$i][3] = $iTop And _
           $aMonitors[$i][0] = $iWidth And $aMonitors[$i][1] = $iHeight Then
            Return $i
        EndIf
    Next

    Return 0
EndFunc
