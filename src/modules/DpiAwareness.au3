#include-once
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "Logging.au3"

; ==========================================
; DPI Awareness Module
;
; Verwaltet die DPI-Awareness des Prozesses und haelt den Koordinatenraum
; der Fenster-APIs mit dem Monitor-Raster in Sync.
;
; Warum das noetig ist:
; - GetMonitorInfo liefert physische Pixel.
; - WinGetPos/MouseGetPos liefern in einem DPI-unaware Prozess virtualisierte
;   Koordinaten. Beide Werte direkt zu vergleichen fuehrt in gemischten
;   DPI-Setups zu falschen Slide-Zielen und einem verfehlten Visible-Edge.
;
; Warum die Awareness nicht blind gesetzt wird:
; Eine eingebettete UDF darf die Awareness des Host-Prozesses nicht
; eigenmaechtig umstellen - das veraendert das Layout des Hosts.
; _InitDpiAwareness() setzt sie deshalb nur in der eigenstaendigen App;
; die UDF stellt sie als optionale Funktion bereit.
; ==========================================

; Aktiviert die bestmoegliche DPI-Awareness fuer den Prozess.
; Idempotent - ein zweiter Aufruf aendert nichts.
Func _InitDpiAwareness()
    If $g_bDpiAwarenessInitialized Then Return $g_iDpiAwarenessMode

    ; Windows 10 1703+: DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 (-4).
    ; Die API meldet FALSE, wenn der Prozess bereits aware ist - dann hat
    ; ein Manifest oder der Host die Awareness vorgegeben.
    Local $hPerMonitorV2 = Ptr(-4)
    Local $aV2 = DllCall("user32.dll", "bool", "SetProcessDpiAwarenessContext", "ptr", $hPerMonitorV2)
    If Not @error Then
        If $aV2[0] Then $g_iDpiAwarenessMode = $DPI_AWARENESS_PER_MONITOR_V2
    EndIf

    ; Windows 8.1+: PROCESS_PER_MONITOR_DPI_AWARE (2) ueber Shcore.dll.
    ; S_OK ist 0, jeder andere HRESULT bedeutet Ablehnung.
    If $g_iDpiAwarenessMode = $DPI_AWARENESS_UNAWARE Then
        Local $aPerMonitor = DllCall("Shcore.dll", "int", "SetProcessDpiAwareness", "int", 2)
        If Not @error Then
            If $aPerMonitor[0] = 0 Then $g_iDpiAwarenessMode = $DPI_AWARENESS_PER_MONITOR
        EndIf
    EndIf

    ; Ab Windows Vista: system-DPI-aware
    If $g_iDpiAwarenessMode = $DPI_AWARENESS_UNAWARE Then
        Local $aSystem = DllCall("user32.dll", "bool", "SetProcessDPIAware")
        If Not @error Then
            If $aSystem[0] Then $g_iDpiAwarenessMode = $DPI_AWARENESS_SYSTEM
        EndIf
    EndIf

    ; Der effektive Modus wird gemessen statt angenommen: ein Manifest oder
    ; der Host-Prozess kann die Awareness bereits vorgegeben haben. Der
    ; gemessene Modus beschreibt die Wirklichkeit und gewinnt.
    Local $iDetected = _GetDpiAwarenessMode()
    If $iDetected > $g_iDpiAwarenessMode Then $g_iDpiAwarenessMode = $iDetected

    $g_bDpiAwarenessInitialized = True

    _LogInfo("DPI-Awareness: " & _GetDpiAwarenessName($g_iDpiAwarenessMode))
    If $g_iDpiAwarenessMode = $DPI_AWARENESS_UNAWARE Then
        _LogWarning("Prozess bleibt DPI-unaware - Fenster-Koordinaten werden von Windows virtualisiert")
    EndIf

    Return $g_iDpiAwarenessMode
EndFunc

; Ermittelt den effektiven DPI-Modus des Prozesses.
; 0 = unaware, 1 = system, 2 = per-monitor (v1/v2 werden zusammengefasst).
Func _GetDpiAwarenessMode()
    ; GetThreadDpiAwarenessContext hat keine Parameter und liefert den
    ; Context als Rueckgabewert (ab Windows 10 1607).
    Local $aThread = DllCall("user32.dll", "ptr", "GetThreadDpiAwarenessContext")
    If Not @error Then
        Local $hContext = $aThread[0]
        If $hContext <> 0 Then
            Local $aAwareness = DllCall("user32.dll", "int", "GetAwarenessFromDpiAwarenessContext", "ptr", $hContext)
            If Not @error Then
                If $aAwareness[0] = 2 Then Return $DPI_AWARENESS_PER_MONITOR
                If $aAwareness[0] = 1 Then Return $DPI_AWARENESS_SYSTEM
                If $aAwareness[0] = 0 Then Return $DPI_AWARENESS_UNAWARE
            EndIf
        EndIf
    EndIf

    ; Fallback ab Windows Vista: GetProcessDPIAware kennt nur unaware/aware
    Local $aAware = DllCall("user32.dll", "bool", "GetProcessDPIAware")
    If Not @error Then
        If $aAware[0] Then Return $DPI_AWARENESS_SYSTEM
        Return $DPI_AWARENESS_UNAWARE
    EndIf

    Return $DPI_AWARENESS_UNAWARE
EndFunc

; Liefert einen lesbaren Namen fuer den DPI-Modus.
Func _GetDpiAwarenessName($iMode)
    Switch $iMode
        Case $DPI_AWARENESS_PER_MONITOR_V2
            Return "PER_MONITOR_AWARE_V2"
        Case $DPI_AWARENESS_PER_MONITOR
            Return "PER_MONITOR_AWARE"
        Case $DPI_AWARENESS_SYSTEM
            Return "SYSTEM_DPI_AWARE"
        Case Else
            Return "DPI_UNAWARE"
    EndSwitch
EndFunc

; Liefert den DPI, mit dem dieser Prozess den Monitor sieht (96 = 100%).
; 0 bedeutet "nicht ermittelbar" - dann greifen die Aufrufer auf ihre
; Heuristik zurueck.
; GetDpiForMonitor antwortet abhaengig von der Awareness des Prozesses:
; per-monitor-aware die echte DPI des Monitors, system-aware die System-DPI
; fuer jeden Monitor, unaware immer 96. Erst nach _InitDpiAwareness() sind
; die Werte also pro Monitor aussagekraeftig.
Func _GetMonitorDpi($iMonitor)
    ; Das Handle-Array ist 1-basiert und hat ohne gesammelte Handles nur die
    ; Zeile 0 - der letzte gueltige Index liegt vor UBound.
    If $iMonitor < 1 Or $iMonitor >= UBound($g_aMonitorHandles) Then Return 0

    Local $hMonitor = $g_aMonitorHandles[$iMonitor]
    If $hMonitor = 0 Then Return 0

    ; AutoIt schreibt einen Ausgabeparameter nicht in die uebergebene
    ; Variable zurueck - der Wert steht nur im Rueckgabe-Array, an der
    ; Position seines Parameters. Ohne Shcore.dll (vor Windows 8.1) setzt
    ; der Aufruf @error; eine Ablehnung der Funktion selbst nur das HRESULT.
    Local $aDpi = DllCall("Shcore.dll", "int", "GetDpiForMonitor", "handle", $hMonitor, "int", 0, "uint*", 0, "uint*", 0)
    If @error Then Return 0

    If $aDpi[0] <> 0 Then Return 0
    Return $aDpi[3]
EndFunc


; Ermittelt den Faktor, mit dem die Monitor-Rechtecke aus GetMonitorInfo in
; den Koordinatenraum der Fenster-APIs umzurechnen sind.
;
; Der Faktor wird nicht angenommen, sondern gemessen: virtueller Desktop
; aus den System-Metriken gegen die Union der Monitor-Rechtecke. Beide
; messen dieselbe Sache - stimmen die Breiten ueberein, sind beide Raeume
; identisch (Faktor 1.0), sonst ist der Quotient genau der Umrechnungs-
; faktor.
Func _GetMonitorCoordinateScale($aRawMonitors)
    ; In einem per-monitor-aware Prozess sind beide Raeume identisch.
    If $g_iDpiAwarenessMode = $DPI_AWARENESS_PER_MONITOR Then Return 1.0
    If $g_iDpiAwarenessMode = $DPI_AWARENESS_PER_MONITOR_V2 Then Return 1.0

    ; System-DPI-aware Prozesse skalieren die Fenster selbst - die
    ; Rechtecke werden bewusst nicht umgerechnet.
    If $g_iDpiAwarenessMode = $DPI_AWARENESS_SYSTEM Then
        _LogWarning("Prozess ist nur system-DPI-aware - Fenster-Koordinaten koennen vom Monitor-Raster abweichen")
        Return 1.0
    EndIf

    If Not IsArray($aRawMonitors) Then Return 1.0
    If $aRawMonitors[0][0] < 1 Then Return 1.0

    ; Physische Breite des virtuellen Desktops aus den Monitor-Rechtecken
    Local $iLeft = 2147483647
    Local $iRight = -2147483647
    For $i = 1 To $aRawMonitors[0][0]
        If $aRawMonitors[$i][2] < $iLeft Then $iLeft = $aRawMonitors[$i][2]
        If $aRawMonitors[$i][2] + $aRawMonitors[$i][0] > $iRight Then $iRight = $aRawMonitors[$i][2] + $aRawMonitors[$i][0]
    Next
    Local $iPhysicalWidth = $iRight - $iLeft
    If $iPhysicalWidth <= 0 Then Return 1.0

    ; Virtualisierte Breite aus den System-Metriken (SM_CXVIRTUALSCREEN)
    Local $aMetrics = DllCall("user32.dll", "int", "GetSystemMetrics", "int", 78)
    If @error Then Return 1.0
    Local $iLogicalWidth = $aMetrics[0]
    If $iLogicalWidth <= 0 Then Return 1.0

    ; Nur plausible Anzeigeskalierungen uebernehmen - ein Quotient ausserhalb
    ; des Bereichs bedeutet, dass die beiden Messungen nicht zusammenpassen.
    Local $fScale = $iLogicalWidth / $iPhysicalWidth
    If $fScale <= 0.25 Or $fScale > 1.0 Then Return 1.0

    Return $fScale
EndFunc

; Die Anzeigeskalierung fuer die Maesse der Fenster
;
; Warum das noetig ist:
; Die Maesse der Fenster des Sliders stehen in Einheiten von 100 %
; Anzeigeskalierung. AutoIt rechnet eine Schrift in Punkt mit dem DPI des
; Prozesses um, eine Massangabe aber nicht: Bei 200 % war jeder Text doppelt
; so gross wie sein Platz - der Titel des Hauptfensters lief in die Tasten,
; die Tasten in den Rand. _ScaleGui() rechnet jede Massangabe um, an der
; das Fenster sie benutzt. In einem DPI-unaware Prozess bleibt alles beim
; Alten.

Global $g_fGuiScale = 0

; Eine Massangabe in Einheiten von 100 % Anzeigeskalierung, in Pixel.
Func _ScaleGui($iUnits)
    If $g_fGuiScale = 0 Then $g_fGuiScale = _GetGuiScale()
    Return Int($iUnits * $g_fGuiScale + 0.5)
EndFunc

; Die DPI, mit der Windows das Fenster selbst sieht: sie folgt dem Monitor,
; auf dem es steht - gemessen, nicht angenommen. 0, wenn die API fehlt.
Func _GetWindowDpi($hWnd)
    If Not IsHWnd($hWnd) Then Return 0
    Local $aDpi = DllCall("user32.dll", "uint", "GetDpiForWindow", "hwnd", $hWnd)
    If @error Then Return 0
    Return $aDpi[0]
EndFunc

; Die Anzeigeskalierung eines Monitors, so wie die Fenster der App sie
; brauchen.
;
; In einem per-monitor-aware Prozess entscheidet die DPI des Monitors, wie
; gross die Fenster dort sind: eine Schrift in Punkt waechst mit dem Monitor,
; und die Masse der Controls muessen mitwachsen, sonst laeuft der Text aus
; seiner Zeile. In einem system-aware Prozess skaliert Windows den ganzen
; Prozess mit der System-Skalierung - dort muessen die Fenster bei der
; System-Skalierung bleiben, sonst passen ihre Texte nicht mehr in ihre
; Controls.
Func _GetMonitorScale($iMonitor)
    If $g_iDpiAwarenessMode = $DPI_AWARENESS_PER_MONITOR Or _
       $g_iDpiAwarenessMode = $DPI_AWARENESS_PER_MONITOR_V2 Then
        Local $iDpi = _GetMonitorDpi($iMonitor)
        If $iDpi > 0 Then Return $iDpi / $DPI_DEFAULT
    EndIf
    Return _GetGuiScale()
EndFunc

; Setzt die Anzeigeskalierung, mit der die Fenster der App gemessen werden.
; True, wenn sich der Faktor geaendert hat.
Func _SetGuiScale($fScale)
    If $fScale <= 0 Then Return False
    If Abs($fScale - $g_fGuiScale) < 0.001 Then Return False
    $g_fGuiScale = $fScale
    Return True
EndFunc

; Die Anzeigeskalierung, wie sie dieser Prozess sieht: die Pixel pro Zoll
; des Bildschirms, durch 96. 1 bei 100 %, 2 bei 200 % - und 1, wenn Windows
; keinen Wert sagt.
Func _GetGuiScale()
    Local $hDC = 0
    Local $aDC = DllCall("user32.dll", "handle", "GetDC", "hwnd", 0)
    If Not @error Then $hDC = $aDC[0]
    If $hDC = 0 Then Return 1.0

    Local $iDpi = 0
    Local $aDpi = DllCall("gdi32.dll", "int", "GetDeviceCaps", "handle", $hDC, "int", 90)     ; LOGPIXELSX
    If Not @error Then $iDpi = $aDpi[0]
    DllCall("user32.dll", "int", "ReleaseDC", "hwnd", 0, "handle", $hDC)

    If $iDpi <= 0 Then Return 1.0
    Return $iDpi / $DPI_DEFAULT
EndFunc

