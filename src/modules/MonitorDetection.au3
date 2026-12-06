#include-once
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "Logging.au3"
#include "DpiAwareness.au3"

; ==========================================
; Monitor Detection Module
; ==========================================

; Struktur für erweiterte Monitor-Informationen
Global $g_aMonitorDetails[1][6] ; [Index][DeviceName, Left, Top, Width, Height, Primary]

; Erstellt eine DEVMODEW-Struktur mit dem korrekten Windows-Layout (220 Bytes).
; Wichtig: dmPosition ist die Display-Variante der Union und liegt direkt nach
; dmFields - als SIGNIERTER Long. Monitore links von/oberhalb des primären
; Monitors haben negative Koordinaten und würden als dword als riesige
; positive Zahlen gelesen. Ein angehängtes dmPosition am Struktur-Ende ist
; zudem falsch und lässt EnumDisplaySettingsW wegen falscher dmSize scheitern.
Func _DevModeStruct()
    Return DllStructCreate("wchar dmDeviceName[32];word dmSpecVersion;word dmDriverVersion;word dmSize;word dmDriverExtra;dword dmFields;" & _
                           "long dmPositionX;long dmPositionY;dword dmDisplayOrientation;dword dmDisplayFixedOutput;" & _
                           "short dmColor;short dmDuplex;short dmYResolution;short dmTTOption;short dmCollate;" & _
                           "wchar dmFormName[32];word dmLogPixels;dword dmBitsPerPel;dword dmPelsWidth;dword dmPelsHeight;" & _
                           "dword dmDisplayFlags;dword dmDisplayFrequency;dword dmICMMethod;dword dmICMIntent;dword dmMediaType;" & _
                           "dword dmDitherType;dword dmReserved1;dword dmReserved2;dword dmPanningWidth;dword dmPanningHeight")
EndFunc

; Hauptfunktion zur Monitor-Erkennung
Func _GetMonitors()
    _LogInfo("Starte Monitor-Erkennung...")
    
    ; Versuche zuerst die Basis-Methode (funktioniert zuverlässig)
    ; WICHTIG: AutoIt wertet "Or" nicht kurzschließend aus - deshalb wird das
    ; Ergebnis erst über _IsUsableMonitorArray() geprüft, bevor indiziert wird.
    Local $aMonitors = _GetMonitorsBasic()
    If Not _IsUsableMonitorArray($aMonitors) Then
        _LogWarning("Basis-Monitor-Erkennung fehlgeschlagen oder ungültige Positionen, versuche erweiterte Methode")
        $aMonitors = _GetMonitorsExtended()
        If Not _IsUsableMonitorArray($aMonitors) Then
            _LogWarning("Erweiterte Monitor-Erkennung fehlgeschlagen, verwende einfache Methode")
            $aMonitors = _GetMonitorsSimple()
            If Not _IsUsableMonitorArray($aMonitors) Then
                _LogError("Alle Monitor-Erkennungsmethoden fehlgeschlagen, verwende Notfall-Fallback")
                $aMonitors = _GetMonitorsFallback()
                If Not _IsUsableMonitorArray($aMonitors) Then
                    _LogError("Monitor-Erkennung komplett fehlgeschlagen!")
                    Return SetError($ERR_NO_MONITORS, 0, 0)
                EndIf
            EndIf
        EndIf
    EndIf
    
    ; Erstelle physisches Monitor-Mapping (Windows-Nummer -> Physische Position)
    _CreatePhysicalMapping($aMonitors)
    
    ; Debug-Ausgabe
    _LogInfo("Monitor-Erkennung erfolgreich: " & $aMonitors[0][0] & " Monitore")
    _LogInfo("Monitore in Windows-Nummerierung (originale Reihenfolge):")
    _LogInfo("=== Monitor-Konfiguration ===")
    _LogInfo("Anzahl Monitore: " & $aMonitors[0][0])
    
    For $i = 1 To $aMonitors[0][0]
        _LogInfo("Monitor " & $i & ":")
        _LogInfo("  - Auflösung: " & $aMonitors[$i][0] & "x" & $aMonitors[$i][1])
        _LogInfo("  - Position: X=" & $aMonitors[$i][2] & ", Y=" & $aMonitors[$i][3])
        _LogInfo("  - Bereich: " & $aMonitors[$i][2] & "," & $aMonitors[$i][3] & " bis " & _
                 ($aMonitors[$i][2] + $aMonitors[$i][0]) & "," & ($aMonitors[$i][3] + $aMonitors[$i][1]))
    Next
    _LogInfo("=============================")
    
    Return $aMonitors
EndFunc

; Fallback wenn gar keine Monitore erkannt werden
Func _GetMonitorsFallback()
    _LogWarning("Verwende Notfall-Fallback mit Desktop-Dimensionen")
    
    Local $aMonitors[2][4]
    $aMonitors[0][0] = 1  ; Ein Monitor
    $aMonitors[1][0] = @DesktopWidth
    $aMonitors[1][1] = @DesktopHeight
    $aMonitors[1][2] = 0  ; X-Position
    $aMonitors[1][3] = 0  ; Y-Position
    
    $g_iMonitorCount = 1
    $g_aMonitors = $aMonitors
    
    ; Die Werte kommen aus @DesktopWidth - sie liegen bereits im
    ; Koordinatenraum der Fenster-APIs, eine Umrechnung entfaellt.
    $g_fMonitorCoordinateScale = 1.0

    _LogInfo("Fallback: 1 Monitor mit " & @DesktopWidth & "x" & @DesktopHeight & " @ 0,0")
    
    Return $aMonitors
EndFunc

; Einfache Monitor-Erkennung mit SystemMetrics (Alternative)
Func _GetMonitorsSimple()
    _LogDebug("Verwende einfache Monitor-Erkennung mit SystemMetrics")
    
    ; Hole Display-Anzahl direkt
    Local $iMonitorCount = DllCall("user32.dll", "int", "GetSystemMetrics", "int", 80)[0]  ; SM_CMONITORS
    
    If $iMonitorCount <= 0 Then $iMonitorCount = 1  ; Mindestens 1 Monitor
    
    Local $aMonitors[$iMonitorCount + 1][4]
    $aMonitors[0][0] = $iMonitorCount
    
    ; Für jeden Monitor Desktop-Informationen sammeln
    Local $iOffsetX = 0
    For $i = 1 To $iMonitorCount
        ; Es liegen keine echten Koordinaten vor: alle Monitore werden mit der
        ; Desktop-Größe angenommen und lückenlos nebeneinander gelegt.
        $aMonitors[$i][0] = @DesktopWidth
        $aMonitors[$i][1] = @DesktopHeight
        $aMonitors[$i][2] = $iOffsetX
        $aMonitors[$i][3] = 0
        $iOffsetX += @DesktopWidth
        
        _LogDebug("Monitor " & $i & " (Simple): " & $aMonitors[$i][0] & "x" & $aMonitors[$i][1] & " @ " & $aMonitors[$i][2] & "," & $aMonitors[$i][3])
    Next
    
    $g_iMonitorCount = $iMonitorCount
    $g_aMonitors = $aMonitors
    
    ; Die Werte kommen aus @DesktopWidth - sie liegen bereits im
    ; Koordinatenraum der Fenster-APIs, eine Umrechnung entfaellt.
    $g_fMonitorCoordinateScale = 1.0

    Return $aMonitors
EndFunc

; Basis Monitor-Erkennung (Fallback)
Func _GetMonitorsBasic()
_LogDebug("Verwende alternative Monitor-Erkennung mit @DesktopWidth/Height")

; Alternative Methode: Verwende @DesktopWidth/Height und Desktop-Metriken
Local $iMonitorCount = 0
Local $aMonitors[13][4] ; Max 12 Monitore + Header

; Hole virtuelle Desktop-Dimensionen
Local $iVirtualWidth = DllCall("user32.dll", "int", "GetSystemMetrics", "int", 78)[0]  ; SM_CXVIRTUALSCREEN
Local $iVirtualHeight = DllCall("user32.dll", "int", "GetSystemMetrics", "int", 79)[0] ; SM_CYVIRTUALSCREEN
Local $iVirtualLeft = DllCall("user32.dll", "int", "GetSystemMetrics", "int", 76)[0]  ; SM_XVIRTUALSCREEN
Local $iVirtualTop = DllCall("user32.dll", "int", "GetSystemMetrics", "int", 77)[0]   ; SM_YVIRTUALSCREEN

_LogDebug("Virtueller Desktop: " & $iVirtualLeft & "," & $iVirtualTop & " - " & $iVirtualWidth & "x" & $iVirtualHeight)

; Verwende die alte Methode mit korrekter Struktur

; Callback für Monitor-Enumeration
Local $hCallback = DllCallbackRegister("_MonitorEnumCallback", "bool", "handle;handle;ptr;lparam")
If $hCallback = 0 Or DllCallbackGetPtr($hCallback) = 0 Then
    _LogError("DllCallbackRegister fehlgeschlagen - Monitor-Enumeration nicht möglich")
    Return SetError($ERR_NO_MONITORS, 0, 0)
EndIf

Local $tData = DllStructCreate("int Count;handle Monitors[12]")

Local $aEnum = DllCall("user32.dll", "bool", "EnumDisplayMonitors", "handle", 0, "ptr", 0, _
        "ptr", DllCallbackGetPtr($hCallback), "lparam", DllStructGetPtr($tData))
DllCallbackFree($hCallback)

If @error Or Not $aEnum[0] Then
    _LogError("EnumDisplayMonitors fehlgeschlagen - Error: " & @error)
    Return SetError($ERR_NO_MONITORS, 0, 0)
EndIf

$iMonitorCount = DllStructGetData($tData, "Count")
If $iMonitorCount > 12 Then
    _LogWarning("Mehr als 12 Monitore gefunden - verwende nur die ersten 12")
    $iMonitorCount = 12
EndIf

; Handles für spätere DPI-Abfragen merken (Reihenfolge = Monitor-Index)
ReDim $g_aMonitorHandles[$iMonitorCount + 1]

    ; Hole Informationen für jeden Monitor
    For $i = 1 To $iMonitorCount
        Local $hMonitor = DllStructGetData($tData, "Monitors", $i)
        $g_aMonitorHandles[$i] = $hMonitor
        Local $tMonitorInfo = DllStructCreate("dword Size;int Left;int Top;int Right;int Bottom;int WorkLeft;int WorkTop;int WorkRight;int WorkBottom;dword Flags")
        DllStructSetData($tMonitorInfo, "Size", DllStructGetSize($tMonitorInfo))
        
        Local $aResult = DllCall("user32.dll", "bool", "GetMonitorInfo", "handle", $hMonitor, "ptr", DllStructGetPtr($tMonitorInfo))
        
        If Not @error And $aResult[0] Then
            $aMonitors[$i][0] = DllStructGetData($tMonitorInfo, "Right") - DllStructGetData($tMonitorInfo, "Left")
            $aMonitors[$i][1] = DllStructGetData($tMonitorInfo, "Bottom") - DllStructGetData($tMonitorInfo, "Top")
            $aMonitors[$i][2] = DllStructGetData($tMonitorInfo, "Left")
            $aMonitors[$i][3] = DllStructGetData($tMonitorInfo, "Top")
        EndIf
        
        ; Ungültige Geometrie (z.B. GetMonitorInfo-Fehler) mit Standardwerten ersetzen
        If $aMonitors[$i][0] <= 0 Or $aMonitors[$i][1] <= 0 Then
            _LogError("GetMonitorInfo lieferte keine gültige Geometrie für Monitor " & $i & " - Error: " & @error)
            $aMonitors[$i][0] = 1920
            $aMonitors[$i][1] = 1080
            $aMonitors[$i][2] = ($i - 1) * 1920
            $aMonitors[$i][3] = 0
        EndIf
        
        _LogDebug("Monitor " & $i & ": " & $aMonitors[$i][0] & "x" & $aMonitors[$i][1] & " @ " & $aMonitors[$i][2] & "," & $aMonitors[$i][3])
    Next
    
    ; Die Anzahl muss vor der Umrechnung stehen - die beiden Helfer laufen
    ; ueber $aMonitors[0][0].
    $aMonitors[0][0] = $iMonitorCount

    ; GetMonitorInfo liefert physische Pixel, die Fenster-APIs in einem
    ; DPI-unaware Prozess virtualisierte Koordinaten. Beide Welten auf
    ; denselben Nenner bringen, sonst treffen alle Vergleiche
    ; (Slide-Ziel, Visible-Edge, Fensterrueckholung) die falsche Stelle.
    Local $fScale = _GetMonitorCoordinateScale($aMonitors)
    _ScaleMonitorRects($aMonitors, $fScale)
    $g_fMonitorCoordinateScale = $fScale

    $g_iMonitorCount = $iMonitorCount
    $g_aMonitors = $aMonitors
    
    ; Wenn keine Monitore gefunden wurden, verwende Fallback
    If $iMonitorCount = 0 Then
        _LogWarning("Keine Monitore mit GetMonitorInfo gefunden, verwende Fallback")
        Return _GetMonitorsFallback()
    EndIf
    
    Return $aMonitors
EndFunc

; Callback für Monitor-Enumeration
Func _MonitorEnumCallback($hMonitor, $hDC, $pRect, $lParam)
    Local $tData = DllStructCreate("int Count;handle Monitors[12]", $lParam)
    Local $iCount = DllStructGetData($tData, "Count") + 1
    
    If $iCount <= 12 Then
        DllStructSetData($tData, "Count", $iCount)
        DllStructSetData($tData, "Monitors", $hMonitor, $iCount)
    EndIf
    
    Return 1 ; Continue enumeration
EndFunc

; Erweiterte Monitor-Erkennung mit Display-Nummern
Func _GetMonitorsExtended()
    _LogDebug("Verwende erweiterte Monitor-Erkennung mit Display-Nummern")

    ; Hole alle Display-Geräte
    Local $iDevNum = 0
    Local $aDisplays[1][6] ; [Index][DeviceName, Left, Top, Width, Height, Primary]
    Local $iDisplayCount = 0

    ; Diese Methode sortiert um - die Handles werden nach der Sortierung
    ; neu zugeteilt, sonst liefert die DPI-Abfrage 0.
    ReDim $g_aMonitorHandles[1]

    ; DISPLAY_DEVICE Struktur
    Local $tDisplayDevice = DllStructCreate("dword cb;wchar DeviceName[32];wchar DeviceString[128];dword StateFlags;wchar DeviceID[128];wchar DeviceKey[128]")
    DllStructSetData($tDisplayDevice, "cb", DllStructGetSize($tDisplayDevice))

    ; Durchlaufe alle Display-Geräte
    While 1
        Local $aRet = DllCall("user32.dll", "bool", "EnumDisplayDevicesW", "ptr", 0, "dword", $iDevNum, "struct*", $tDisplayDevice, "dword", 0)
        If @error Or Not $aRet[0] Then ExitLoop

        Local $iStateFlags = DllStructGetData($tDisplayDevice, "StateFlags")
        ; Prüfe ob Gerät aktiv ist (DISPLAY_DEVICE_ACTIVE = 0x00000001)
        If BitAND($iStateFlags, 0x00000001) Then
            Local $sDeviceName = DllStructGetData($tDisplayDevice, "DeviceName")
            _LogDebug("Gefunden: " & $sDeviceName & " - Flags: " & $iStateFlags)

            ; Hole Monitor-Informationen
            Local $tDevMode = _DevModeStruct()
            DllStructSetData($tDevMode, "dmSize", DllStructGetSize($tDevMode))

            Local $aEnum = DllCall("user32.dll", "bool", "EnumDisplaySettingsW", "wstr", $sDeviceName, "dword", -1, "struct*", $tDevMode)
            If Not @error And $aEnum[0] Then
                $iDisplayCount += 1
                ReDim $aDisplays[$iDisplayCount + 1][6]

                $aDisplays[$iDisplayCount][0] = $sDeviceName
                
                Local $iEffectiveWidth = DllStructGetData($tDevMode, "dmPelsWidth")
                Local $iEffectiveHeight = DllStructGetData($tDevMode, "dmPelsHeight")
                Local $iPositionX = DllStructGetData($tDevMode, "dmPositionX")
                Local $iPositionY = DllStructGetData($tDevMode, "dmPositionY")
                
                ; Für den Visualizer: Verwende IMMER die effektiven Werte für korrekte Positionierung
                ; Dies entspricht genau dem was Windows in den Anzeigeeinstellungen zeigt
                $aDisplays[$iDisplayCount][1] = $iPositionX
                $aDisplays[$iDisplayCount][2] = $iPositionY
                $aDisplays[$iDisplayCount][3] = $iEffectiveWidth
                $aDisplays[$iDisplayCount][4] = $iEffectiveHeight
                
                _LogDebug("Monitor " & $iDisplayCount & " - Effektive Auflösung: " & $iEffectiveWidth & "x" & $iEffectiveHeight)
                _LogDebug("Monitor " & $iDisplayCount & " - Position: " & $iPositionX & "," & $iPositionY)
                
                $aDisplays[$iDisplayCount][5] = BitAND($iStateFlags, 0x00000004) ? 1 : 0 ; DISPLAY_DEVICE_PRIMARY_DEVICE

                _LogDebug("Monitor " & $iDisplayCount & ": " & $sDeviceName & " @ " & _
                         $aDisplays[$iDisplayCount][1] & "," & $aDisplays[$iDisplayCount][2] & " - " & _
                         $aDisplays[$iDisplayCount][3] & "x" & $aDisplays[$iDisplayCount][4] & _
                         ($aDisplays[$iDisplayCount][5] ? " (Primary)" : ""))
            EndIf
        EndIf

        $iDevNum += 1
    WEnd

    If $iDisplayCount = 0 Then
        _LogError("Keine aktiven Displays gefunden")
        Return SetError($ERR_NO_MONITORS, 0, 0)
    EndIf

    ; Sortiere Monitore nach Display-Nummer (aus DeviceName)
    _SortMonitorsByDisplayNumber($aDisplays, $iDisplayCount)

    ; Debug-Ausgabe vor Konvertierung
    _LogDebug("=== Monitore nach Sortierung ===")
    For $i = 1 To $iDisplayCount
        Local $iDispNum = _ExtractDisplayNumber($aDisplays[$i][0])
        _LogDebug("Index " & $i & ": " & $aDisplays[$i][0] & " (Display " & $iDispNum & ") @ " & _
                 $aDisplays[$i][1] & "," & $aDisplays[$i][2] & " - " & _
                 $aDisplays[$i][3] & "x" & $aDisplays[$i][4])
    Next

    ; Konvertiere in Standard-Format
    Local $aMonitors[$iDisplayCount + 1][4] = [[$iDisplayCount]]
    For $i = 1 To $iDisplayCount
        $aMonitors[$i][0] = $aDisplays[$i][3] ; Width
        $aMonitors[$i][1] = $aDisplays[$i][4] ; Height
        $aMonitors[$i][2] = $aDisplays[$i][1] ; Left
        $aMonitors[$i][3] = $aDisplays[$i][2] ; Top
    Next
    
    ; DEAKTIVIERT: Korrigiere die Positionierung für physische Auflösungen
    ; Die Windows-Positionen sind korrekt und sollen nicht überschrieben werden
    ; _CorrectMonitorPositions($aMonitors, $aDisplays)

    ; Die Handles vor der Umrechnung zuordnen - die Rechtecke muessen da
    ; noch in physischen Pixeln vorliegen.
    _CollectMonitorHandlesByRect($aMonitors)

    ; GetMonitorInfo liefert physische Pixel, die Fenster-APIs in einem
    ; DPI-unaware Prozess virtualisierte Koordinaten. Beide Welten auf
    ; denselben Nenner bringen, sonst treffen alle Vergleiche
    ; (Slide-Ziel, Visible-Edge, Fensterrueckholung) die falsche Stelle.
    Local $fScale = _GetMonitorCoordinateScale($aMonitors)
    _ScaleMonitorRects($aMonitors, $fScale)
    $g_fMonitorCoordinateScale = $fScale

    $g_iMonitorCount = $iDisplayCount
    $g_aMonitors = $aMonitors
    $aDisplays[0][0] = $iDisplayCount
    $g_aMonitorDetails = $aDisplays

    _LogInfo("Monitor-Erkennung abgeschlossen: " & $iDisplayCount & " Monitore gefunden")
    _LogMonitorInfoDetailed()

    Return $aMonitors
EndFunc

; Sortiert Monitore nach Display-Nummer
Func _SortMonitorsByDisplayNumber(ByRef $aDisplays, $iCount)
    _LogDebug("Sortiere Monitore nach Display-Nummer...")

    ; Bubble Sort nach Display-Nummer im DeviceName
    For $i = 1 To $iCount - 1
        For $j = $i + 1 To $iCount
            Local $iNum1 = _ExtractDisplayNumber($aDisplays[$i][0])
            Local $iNum2 = _ExtractDisplayNumber($aDisplays[$j][0])

            If $iNum1 > $iNum2 Then
                ; Tausche
                For $k = 0 To 5
                    Local $temp = $aDisplays[$i][$k]
                    $aDisplays[$i][$k] = $aDisplays[$j][$k]
                    $aDisplays[$j][$k] = $temp
                Next
            EndIf
        Next
    Next
EndFunc

; Extrahiert Display-Nummer aus DeviceName (z.B. "\\\\.\\DISPLAY1" -> 1)
Func _ExtractDisplayNumber($sDeviceName)
    Local $aMatch = StringRegExp($sDeviceName, "DISPLAY(\d+)", 1)
    If IsArray($aMatch) Then
        Return Int($aMatch[0])
    EndIf
    Return 999 ; Fallback für unbekannte Geräte
EndFunc

; Ermittelt den primären Monitor
Func _GetPrimaryMonitor()
    If $g_iMonitorCount = 0 Then _GetMonitors()

    For $i = 1 To $g_aMonitors[0][0]
        If $g_aMonitors[$i][2] = 0 And $g_aMonitors[$i][3] = 0 Then
            Return $i
        EndIf
    Next

    Return 1 ; Fallback auf ersten Monitor
EndFunc

; Ermittelt den Monitor an einer bestimmten Position
Func _GetMonitorAtPoint($x, $y)
    If $g_iMonitorCount = 0 Then _GetMonitors()

    For $i = 1 To $g_aMonitors[0][0]
        If $x >= $g_aMonitors[$i][2] And _
           $x < $g_aMonitors[$i][2] + $g_aMonitors[$i][0] And _
           $y >= $g_aMonitors[$i][3] And _
           $y < $g_aMonitors[$i][3] + $g_aMonitors[$i][1] Then
            Return $i
        EndIf
    Next

    ; Kein Monitor gefunden - versuche intelligente Erkennung für ausgefahrene GUIs
    _LogDebug("Punkt " & $x & "," & $y & " auf keinem Monitor gefunden - intelligente Erkennung")
    
    ; Prüfe ob Punkt links oder rechts von einem Monitor ist (ausgefahrenes GUI)
    For $i = 1 To $g_aMonitors[0][0]
        Local $iMonLeft = $g_aMonitors[$i][2]
        Local $iMonRight = $g_aMonitors[$i][2] + $g_aMonitors[$i][0]
        Local $iMonTop = $g_aMonitors[$i][3]
        Local $iMonBottom = $g_aMonitors[$i][3] + $g_aMonitors[$i][1]
        
        ; Prüfe Y-Überlappung mit erweiterten Grenzen
        If $y >= ($iMonTop - 100) And $y <= ($iMonBottom + 100) Then
            ; Links vom Monitor (GUI nach links ausgefahren)
            If $x < $iMonLeft And $x >= ($iMonLeft - 500) Then
                _LogDebug("Erkannt als ausgefahrenes GUI links von Monitor " & $i)
                Return $i
            EndIf
            ; Rechts vom Monitor (GUI nach rechts ausgefahren)  
            If $x >= $iMonRight And $x <= ($iMonRight + 500) Then
                _LogDebug("Erkannt als ausgefahrenes GUI rechts von Monitor " & $i)
                Return $i
            EndIf
        EndIf
        
        ; Prüfe X-Überlappung für oben/unten
        If $x >= ($iMonLeft - 100) And $x <= ($iMonRight + 100) Then
            ; Oberhalb des Monitors (GUI nach oben ausgefahren)
            If $y < $iMonTop And $y >= ($iMonTop - 500) Then
                _LogDebug("Erkannt als ausgefahrenes GUI oberhalb von Monitor " & $i)
                Return $i
            EndIf
            ; Unterhalb des Monitors (GUI nach unten ausgefahren)
            If $y >= $iMonBottom And $y <= ($iMonBottom + 500) Then
                _LogDebug("Erkannt als ausgefahrenes GUI unterhalb von Monitor " & $i)
                Return $i
            EndIf
        EndIf
    Next
    
    ; Fallback: nächstgelegenen Monitor finden
    _LogWarning("Kein Monitor in der Nähe - verwende nächstgelegenen")
    Local $iClosestMonitor = 1
    Local $fMinDistance = 999999
    
    For $i = 1 To $g_aMonitors[0][0]
        Local $iMonCenterX = $g_aMonitors[$i][2] + ($g_aMonitors[$i][0] / 2)
        Local $iMonCenterY = $g_aMonitors[$i][3] + ($g_aMonitors[$i][1] / 2)
        Local $fDistance = Sqrt(($x - $iMonCenterX)^2 + ($y - $iMonCenterY)^2)
        
        If $fDistance < $fMinDistance Then
            $fMinDistance = $fDistance
            $iClosestMonitor = $i
        EndIf
    Next
    
    _LogInfo("Verwende nächstgelegenen Monitor: " & $iClosestMonitor)
    Return $iClosestMonitor
EndFunc

; Überprüft, ob es einen angrenzenden Monitor in einer bestimmten Richtung gibt
Func _HasAdjacentMonitor($iMonitor, $sDirection)
    If $iMonitor < 1 Or $iMonitor > $g_aMonitors[0][0] Then Return False

    Local $iX = $g_aMonitors[$iMonitor][2]
    Local $iY = $g_aMonitors[$iMonitor][3]
    Local $iWidth = $g_aMonitors[$iMonitor][0]
    Local $iHeight = $g_aMonitors[$iMonitor][1]

    Switch $sDirection
        Case $POS_LEFT
            ; Prüfe ob ein Monitor links angrenzt
            For $i = 1 To $g_aMonitors[0][0]
                If $i <> $iMonitor And _
                   $g_aMonitors[$i][2] + $g_aMonitors[$i][0] = $iX And _
                   _MonitorsOverlapVertically($iMonitor, $i) Then
                    Return $i
                EndIf
            Next

        Case $POS_RIGHT
            ; Prüfe ob ein Monitor rechts angrenzt
            For $i = 1 To $g_aMonitors[0][0]
                If $i <> $iMonitor And _
                   $g_aMonitors[$i][2] = $iX + $iWidth And _
                   _MonitorsOverlapVertically($iMonitor, $i) Then
                    Return $i
                EndIf
            Next

        Case $POS_TOP
            ; Prüfe ob ein Monitor oben angrenzt
            For $i = 1 To $g_aMonitors[0][0]
                If $i <> $iMonitor And _
                   $g_aMonitors[$i][3] + $g_aMonitors[$i][1] = $iY And _
                   _MonitorsOverlapHorizontally($iMonitor, $i) Then
                    Return $i
                EndIf
            Next

        Case $POS_BOTTOM
            ; Prüfe ob ein Monitor unten angrenzt
            For $i = 1 To $g_aMonitors[0][0]
                If $i <> $iMonitor And _
                   $g_aMonitors[$i][3] = $iY + $iHeight And _
                   _MonitorsOverlapHorizontally($iMonitor, $i) Then
                    Return $i
                EndIf
            Next
    EndSwitch

    Return 0 ; Kein angrenzender Monitor
EndFunc

; Hilfsfunktion: Prüft vertikale Überlappung
Func _MonitorsOverlapVertically($iMonitor1, $iMonitor2)
    Local $iTop1 = $g_aMonitors[$iMonitor1][3]
    Local $iBottom1 = $iTop1 + $g_aMonitors[$iMonitor1][1]
    Local $iTop2 = $g_aMonitors[$iMonitor2][3]
    Local $iBottom2 = $iTop2 + $g_aMonitors[$iMonitor2][1]

    Return Not ($iBottom1 <= $iTop2 Or $iTop1 >= $iBottom2)
EndFunc

; Hilfsfunktion: Prüft horizontale Überlappung
Func _MonitorsOverlapHorizontally($iMonitor1, $iMonitor2)
    Local $iLeft1 = $g_aMonitors[$iMonitor1][2]
    Local $iRight1 = $iLeft1 + $g_aMonitors[$iMonitor1][0]
    Local $iLeft2 = $g_aMonitors[$iMonitor2][2]
    Local $iRight2 = $iLeft2 + $g_aMonitors[$iMonitor2][0]

    Return Not ($iRight1 <= $iLeft2 Or $iLeft1 >= $iRight2)
EndFunc

; Debug-Funktion: Gibt Monitor-Informationen aus
Func _DebugMonitorInfo()
    Local $sInfo = "Monitor-Konfiguration:" & @CRLF & @CRLF

    For $i = 1 To $g_aMonitors[0][0]
        $sInfo &= "Monitor " & $i & ":" & @CRLF
        $sInfo &= "  Auflösung: " & $g_aMonitors[$i][0] & "x" & $g_aMonitors[$i][1] & @CRLF
        $sInfo &= "  Position: " & $g_aMonitors[$i][2] & ", " & $g_aMonitors[$i][3] & @CRLF

        ; Erweiterte Infos wenn verfügbar
        If UBound($g_aMonitorDetails) > $i And UBound($g_aMonitorDetails, 2) >= 6 Then
            $sInfo &= "  Device: " & $g_aMonitorDetails[$i][0] & @CRLF
            $sInfo &= "  Primary: " & ($g_aMonitorDetails[$i][5] ? "Ja" : "Nein") & @CRLF
        EndIf

        $sInfo &= @CRLF
    Next

    Return $sInfo
EndFunc

; Detaillierte Logging-Funktion für Monitor-Informationen
Func _LogMonitorInfoDetailed()
    _LogInfo("=== Monitor-Konfiguration ===")

    For $i = 1 To $g_aMonitors[0][0]
        _LogInfo("Monitor " & $i & ":")
        _LogInfo("  - Auflösung: " & $g_aMonitors[$i][0] & "x" & $g_aMonitors[$i][1])
        _LogInfo("  - Position: X=" & $g_aMonitors[$i][2] & ", Y=" & $g_aMonitors[$i][3])
        _LogInfo("  - Rechts: " & ($g_aMonitors[$i][2] + $g_aMonitors[$i][0]))
        _LogInfo("  - Unten: " & ($g_aMonitors[$i][3] + $g_aMonitors[$i][1]))

        If UBound($g_aMonitorDetails) > $i And UBound($g_aMonitorDetails, 2) >= 6 Then
            _LogInfo("  - Device: " & $g_aMonitorDetails[$i][0])
            _LogInfo("  - Primary: " & ($g_aMonitorDetails[$i][5] ? "Ja" : "Nein"))
        EndIf

        ; Prüfe Nachbar-Monitore
        Local $sNeighbors = "  - Nachbarn: "
        Local $bHasNeighbor = False

        Local $iLeft = _HasAdjacentMonitor($i, $POS_LEFT)
        If $iLeft > 0 Then
            $sNeighbors &= "Links(" & $iLeft & ") "
            $bHasNeighbor = True
        EndIf

        Local $iRight = _HasAdjacentMonitor($i, $POS_RIGHT)
        If $iRight > 0 Then
            $sNeighbors &= "Rechts(" & $iRight & ") "
            $bHasNeighbor = True
        EndIf

        Local $iTop = _HasAdjacentMonitor($i, $POS_TOP)
        If $iTop > 0 Then
            $sNeighbors &= "Oben(" & $iTop & ") "
            $bHasNeighbor = True
        EndIf

        Local $iBottom = _HasAdjacentMonitor($i, $POS_BOTTOM)
        If $iBottom > 0 Then
            $sNeighbors &= "Unten(" & $iBottom & ") "
            $bHasNeighbor = True
        EndIf

        If $bHasNeighbor Then
            _LogInfo($sNeighbors)
        Else
            _LogInfo("  - Nachbarn: Keine")
        EndIf
    Next

    _LogInfo("===========================")
EndFunc

; Validiert einen Monitor-Index
Func _IsValidMonitor($iMonitor)
    If $g_iMonitorCount = 0 Then _GetMonitors()
    Return ($iMonitor >= 1 And $iMonitor <= $g_aMonitors[0][0])
EndFunc

; Validiert und korrigiert einen Monitor-Index
Func _ValidateMonitorIndex(ByRef $iMonitor)
    If Not _IsValidMonitor($iMonitor) Then
        _LogWarning("Ungültiger Monitor-Index: " & $iMonitor & " - korrigiere auf primären Monitor")
        $iMonitor = _GetPrimaryMonitor()
        If Not _IsValidMonitor($iMonitor) Then
            $iMonitor = 1  ; Letzter Fallback
        EndIf
    EndIf
    Return $iMonitor
EndFunc

; Prüft ob Monitor-Array ungültige Positionen hat (alle 0,0)
Func _HasInvalidPositions($aMonitors)
    If Not IsArray($aMonitors) Or UBound($aMonitors) < 2 Then Return True
    If UBound($aMonitors, 2) < 4 Then Return True
    
    ; Prüfe ob mehr als ein Monitor alle die gleiche Position haben
    Local $iSamePositions = 0
    For $i = 1 To $aMonitors[0][0]
        If $aMonitors[$i][2] = 0 And $aMonitors[$i][3] = 0 Then
            $iSamePositions += 1
        EndIf
    Next
    
    ; Wenn mehr als 1 Monitor bei 0,0 ist, sind die Positionen ungültig
    Return ($iSamePositions > 1)
EndFunc

; Prüft, ob ein Ergebnis der Monitor-Erkennung verwendbar ist.
; Vermeidet Indizierung von Nicht-Arrays (AutoIt wertet "Or" nicht kurzschließend aus).
Func _IsUsableMonitorArray($aMonitors)
    If Not IsArray($aMonitors) Then Return False
    If UBound($aMonitors) < 2 Then Return False
    If UBound($aMonitors, 2) < 4 Then Return False
    If $aMonitors[0][0] < 1 Then Return False
    Return Not _HasInvalidPositions($aMonitors)
EndFunc

; Sortiert Monitore nach X-Position (links nach rechts)
Func _SortMonitorsByPosition(ByRef $aMonitors)
    If Not IsArray($aMonitors) Then Return
    If $aMonitors[0][0] <= 1 Then Return
    
    _LogDebug("Sortiere " & $aMonitors[0][0] & " Monitore nach X-Position")
    
    ; Bubble Sort nach X-Koordinate
    For $i = 1 To $aMonitors[0][0] - 1
        For $j = $i + 1 To $aMonitors[0][0]
            ; Wenn Monitor j weiter links ist als Monitor i, tausche sie
            If $aMonitors[$j][2] < $aMonitors[$i][2] Then
                ; Tausche alle 4 Werte (Breite, Höhe, X, Y)
                For $k = 0 To 3
                    Local $temp = $aMonitors[$i][$k]
                    $aMonitors[$i][$k] = $aMonitors[$j][$k]
                    $aMonitors[$j][$k] = $temp
                Next
                _LogDebug("Getauscht: Monitor " & $i & " mit Monitor " & $j)
            EndIf
        Next
    Next
    
    _LogDebug("Sortierung abgeschlossen")
EndFunc

; Der Name eines Monitors in Texten an den Nutzer: die Nummer der
; Monitor-Erkennung - sie steht auch auf dem Monitor in der Karte -,
; dazu die Display-Nummer von Windows, wenn sie abweicht. Von links
; gezählt nannte das Hauptfenster auf einem Desk, dessen erster Monitor
; nicht links steht, einen anderen Monitor als die Karte.
Func _GetMonitorName($iMonitor)
    Local $sName = "Monitor " & $iMonitor
    Local $iDisplay = _GetActualDisplayNumber($iMonitor)
    If $iDisplay <> $iMonitor Then $sName &= " (Display " & $iDisplay & ")"
    Return $sName
EndFunc

; Gibt die tatsächliche Display-Nummer zurück (aus Windows Device Name)
Func _GetActualDisplayNumber($iMonitor)
    If $iMonitor < 1 Or $iMonitor > $g_iMonitorCount Then Return $iMonitor
    
    If UBound($g_aMonitorDetails) > $iMonitor And UBound($g_aMonitorDetails, 2) >= 6 Then
        Local $iDisplayNum = _ExtractDisplayNumber($g_aMonitorDetails[$iMonitor][0])
        If $iDisplayNum <> 999 Then
            Return $iDisplayNum
        EndIf
    EndIf
    
    Return $iMonitor
EndFunc

; Erstellt das physische Monitor-Mapping (Windows-Nummer -> Physische Position)
Func _CreatePhysicalMapping($aMonitors)
    Local $iCount = $aMonitors[0][0]
    ReDim $g_aPhysicalMapping[$iCount + 1][3]
    $g_iPhysicalMappingCount = $iCount
    
    ; Sammle alle Monitore mit ihrer Windows-Nummer und X-Position
    For $i = 1 To $iCount
        $g_aPhysicalMapping[$i][0] = $i  ; Windows-Nummer
        $g_aPhysicalMapping[$i][1] = $aMonitors[$i][2]  ; X-Position
        If $aMonitors[$i][2] < 0 Then
            $g_aPhysicalMapping[$i][2] = "Links"
        ElseIf $aMonitors[$i][2] = 0 Then
            $g_aPhysicalMapping[$i][2] = "Mitte"
        Else
            $g_aPhysicalMapping[$i][2] = "Rechts"
        EndIf
    Next
    
    ; Sortiere nach X-Position (links nach rechts) - nur das Mapping, nicht die originalen Monitore
    For $i = 1 To $iCount - 1
        For $j = $i + 1 To $iCount
            If $g_aPhysicalMapping[$j][1] < $g_aPhysicalMapping[$i][1] Then
                ; Tausche
                For $k = 0 To 2
                    Local $temp = $g_aPhysicalMapping[$i][$k]
                    $g_aPhysicalMapping[$i][$k] = $g_aPhysicalMapping[$j][$k]
                    $g_aPhysicalMapping[$j][$k] = $temp
                Next
            EndIf
        Next
    Next
    
    _LogInfo("=== Physisches Monitor-Mapping ===")
    For $i = 1 To $iCount
        _LogInfo("Physisch Position " & $i & " (" & $g_aPhysicalMapping[$i][2] & "): Windows Monitor " & $g_aPhysicalMapping[$i][0])
    Next
    _LogInfo("==================================")
EndFunc

; Gibt die Windows-Monitor-Nummer für eine physische Position zurück (1=links, 2=mitte, 3=rechts)
Func _GetWindowsMonitorByPhysicalPosition($iPhysicalPos)
    If $iPhysicalPos < 1 Or $iPhysicalPos > $g_iPhysicalMappingCount Then Return 0
    Return $g_aPhysicalMapping[$iPhysicalPos][0]
EndFunc

; Gibt die physische Position für eine Windows-Monitor-Nummer zurück (1=links, 2=mitte, 3=rechts)
Func _GetPhysicalPositionByWindowsMonitor($iWindowsMonitor)
    For $i = 1 To $g_iPhysicalMappingCount
        If $g_aPhysicalMapping[$i][0] = $iWindowsMonitor Then
            Return $i
        EndIf
    Next
    Return 0
EndFunc

; Ermittelt die physische (native) Auflösung eines Monitors
Func _GetPhysicalResolution($sDeviceName)
    _LogDebug("Ermittle physische Auflösung für: " & $sDeviceName)
    
    Local $iMaxWidth = 0, $iMaxHeight = 0
    Local $iModeNum = 0
    
    ; DEVMODE Struktur (korrektes Layout, sonst schlägt EnumDisplaySettingsW fehl)
    Local $tDevMode = _DevModeStruct()
    
    ; Durchlaufe alle verfügbaren Display-Modi
    While 1
        DllStructSetData($tDevMode, "dmSize", DllStructGetSize($tDevMode))
        
        ; Hole nächsten Display-Modus
        Local $aResult = DllCall("user32.dll", "bool", "EnumDisplaySettingsW", "wstr", $sDeviceName, "dword", $iModeNum, "struct*", $tDevMode)
        If @error Or Not $aResult[0] Then ExitLoop
        
        Local $iWidth = DllStructGetData($tDevMode, "dmPelsWidth")
        Local $iHeight = DllStructGetData($tDevMode, "dmPelsHeight")
        Local $iBitsPerPel = DllStructGetData($tDevMode, "dmBitsPerPel")
        Local $iFrequency = DllStructGetData($tDevMode, "dmDisplayFrequency")
        
        ; Nur echte Farbtiefen berücksichtigen (32 bit oder 24 bit)
        If $iBitsPerPel >= 24 Then
            ; Suche höchste Auflösung
            If ($iWidth * $iHeight) > ($iMaxWidth * $iMaxHeight) Then
                $iMaxWidth = $iWidth
                $iMaxHeight = $iHeight
                _LogDebug("Neue maximale Auflösung gefunden: " & $iWidth & "x" & $iHeight & " @ " & $iFrequency & "Hz, " & $iBitsPerPel & "bit")
            EndIf
        EndIf
        
        $iModeNum += 1
    WEnd
    
    If $iMaxWidth > 0 And $iMaxHeight > 0 Then
        _LogDebug("Physische Auflösung für " & $sDeviceName & ": " & $iMaxWidth & "x" & $iMaxHeight)
    Else
        _LogWarning("Keine physische Auflösung für " & $sDeviceName & " gefunden")
    EndIf
    
    Local $aResult[2] = [$iMaxWidth, $iMaxHeight]
    Return $aResult
EndFunc

; Korrigiert Monitor-Positionen basierend auf physischen vs. effektiven Auflösungen
Func _CorrectMonitorPositions(ByRef $aMonitors, ByRef $aDisplays)
    _LogDebug("Korrigiere Monitor-Positionen für physische Auflösungen...")
    
    If $aDisplays[0][0] < 2 Then
        _LogDebug("Weniger als 2 Monitore - keine Positionskorrektur erforderlich")
        Return
    EndIf
    
    ; Sammle ursprüngliche (effektive) Positionen und berechne Skalierungsfaktoren
    Local $aOriginalInfo[$aDisplays[0][0] + 1][6]  ; [index][origX, origY, origW, origH, scaleX, scaleY]
    
    For $i = 1 To $aDisplays[0][0]
        ; Hole ursprüngliche effektive Werte aus der ersten Erkennung
        Local $tDevMode = _DevModeStruct()
        DllStructSetData($tDevMode, "dmSize", DllStructGetSize($tDevMode))
        
        Local $aEnum = DllCall("user32.dll", "bool", "EnumDisplaySettingsW", "wstr", $aDisplays[$i][0], "dword", -1, "struct*", $tDevMode)
        If Not @error And $aEnum[0] Then
            $aOriginalInfo[$i][0] = DllStructGetData($tDevMode, "dmPositionX")      ; Original X (signed)
            $aOriginalInfo[$i][1] = DllStructGetData($tDevMode, "dmPositionY")      ; Original Y (signed)
            $aOriginalInfo[$i][2] = DllStructGetData($tDevMode, "dmPelsWidth")      ; Original Width
            $aOriginalInfo[$i][3] = DllStructGetData($tDevMode, "dmPelsHeight")     ; Original Height
            ; Division durch 0 vermeiden: unbrauchbare Modi werden als Skalierung 1 behandelt
            $aOriginalInfo[$i][4] = ($aOriginalInfo[$i][2] > 0) ? ($aMonitors[$i][0] / $aOriginalInfo[$i][2]) : 1
            $aOriginalInfo[$i][5] = ($aOriginalInfo[$i][3] > 0) ? ($aMonitors[$i][1] / $aOriginalInfo[$i][3]) : 1
            
            _LogDebug("Monitor " & $i & " Original: " & $aOriginalInfo[$i][0] & "," & $aOriginalInfo[$i][1] & " " & $aOriginalInfo[$i][2] & "x" & $aOriginalInfo[$i][3])
            _LogDebug("Monitor " & $i & " Physisch: " & $aMonitors[$i][0] & "x" & $aMonitors[$i][1] & " Scale: " & $aOriginalInfo[$i][4] & "x" & $aOriginalInfo[$i][5])
        EndIf
    Next
    
    ; Sortiere Monitore nach X-Position (links nach rechts)
    Local $aSortedIndices[$aDisplays[0][0] + 1]
    For $i = 1 To $aDisplays[0][0]
        $aSortedIndices[$i] = $i
    Next
    
    ; Bubble Sort nach Original-X-Position
    For $i = 1 To $aDisplays[0][0] - 1
        For $j = $i + 1 To $aDisplays[0][0]
            If $aOriginalInfo[$aSortedIndices[$j]][0] < $aOriginalInfo[$aSortedIndices[$i]][0] Then
                Local $temp = $aSortedIndices[$i]
                $aSortedIndices[$i] = $aSortedIndices[$j]
                $aSortedIndices[$j] = $temp
            EndIf
        Next
    Next
    
    _LogDebug("Sortierte Reihenfolge (links nach rechts):")
    For $i = 1 To $aDisplays[0][0]
        Local $idx = $aSortedIndices[$i]
        _LogDebug("Position " & $i & ": Monitor " & $idx & " @ X=" & $aOriginalInfo[$idx][0])
    Next
    
    ; Neu-Positionierung: Baue Layout von links nach rechts auf
    Local $iCurrentX = 0
    
    ; Spezielle Behandlung für 3-Monitor-Setup mit mittlerem Monitor
    If $aDisplays[0][0] = 3 Then
        ; Finde den mittleren Monitor (der mit X-Position zwischen den anderen beiden)
        Local $iLeftIdx = $aSortedIndices[1]
        Local $iMiddleIdx = $aSortedIndices[2] 
        Local $iRightIdx = $aSortedIndices[3]
        
        _LogDebug("3-Monitor Setup erkannt:")
        _LogDebug("Links: Monitor " & $iLeftIdx & " @ X=" & $aOriginalInfo[$iLeftIdx][0])
        _LogDebug("Mitte: Monitor " & $iMiddleIdx & " @ X=" & $aOriginalInfo[$iMiddleIdx][0])
        _LogDebug("Rechts: Monitor " & $iRightIdx & " @ X=" & $aOriginalInfo[$iRightIdx][0])
        
        ; Positioniere links
        $aMonitors[$iLeftIdx][2] = 0
        $aMonitors[$iLeftIdx][3] = 0  ; Baseline
        
        ; Positioniere mitte (Monitor 1 ist zentriert)
        $aMonitors[$iMiddleIdx][2] = $aMonitors[$iLeftIdx][0]
        ; Y-Position für Zentrierung zwischen anderen Monitoren
        Local $iHeightDiff = ($aMonitors[$iLeftIdx][1] - $aMonitors[$iMiddleIdx][1]) / 2
        $aMonitors[$iMiddleIdx][3] = $iHeightDiff
        
        ; Positioniere rechts  
        $aMonitors[$iRightIdx][2] = $aMonitors[$iLeftIdx][0] + $aMonitors[$iMiddleIdx][0]
        $aMonitors[$iRightIdx][3] = 0  ; Gleiche Baseline wie links
        
        _LogDebug("Monitor " & $iLeftIdx & " (links) positioniert: X=" & $aMonitors[$iLeftIdx][2] & ", Y=" & $aMonitors[$iLeftIdx][3])
        _LogDebug("Monitor " & $iMiddleIdx & " (mitte) positioniert: X=" & $aMonitors[$iMiddleIdx][2] & ", Y=" & $aMonitors[$iMiddleIdx][3])
        _LogDebug("Monitor " & $iRightIdx & " (rechts) positioniert: X=" & $aMonitors[$iRightIdx][2] & ", Y=" & $aMonitors[$iRightIdx][3])
    Else
        ; Standard-Layout für andere Konfigurationen
        Local $iBaselineY = 0  ; Y-Baseline für Ausrichtung
        
        ; Bestimme Baseline (niedrigster Y-Wert)
        For $i = 1 To $aDisplays[0][0]
            Local $idx = $aSortedIndices[$i]
            If $aOriginalInfo[$idx][1] < $iBaselineY Then $iBaselineY = $aOriginalInfo[$idx][1]
        Next
        
        For $i = 1 To $aDisplays[0][0]
            Local $idx = $aSortedIndices[$i]
            
            ; X-Position: Direkt aneinander angrenzend
            $aMonitors[$idx][2] = $iCurrentX
            
            ; Y-Position: Beibehalten der relativen vertikalen Ausrichtung
            Local $iOriginalRelativeY = $aOriginalInfo[$idx][1] - $iBaselineY
            $aMonitors[$idx][3] = $iOriginalRelativeY
            
            _LogDebug("Monitor " & $idx & " neu positioniert: X=" & $aMonitors[$idx][2] & ", Y=" & $aMonitors[$idx][3])
            
            ; Nächste X-Position für den folgenden Monitor
            $iCurrentX += $aMonitors[$idx][0]
        Next
    EndIf
    
    _LogDebug("Positionskorrektur abgeschlossen - Monitore aneinander angrenzend angeordnet")
EndFunc

; Gibt den physisch linken Nachbar-Monitor zurück
Func _GetPhysicalLeftMonitor($iWindowsMonitor)
    Local $iPhysicalPos = _GetPhysicalPositionByWindowsMonitor($iWindowsMonitor)
    If $iPhysicalPos <= 1 Then Return 0  ; Ist bereits ganz links
    Return _GetWindowsMonitorByPhysicalPosition($iPhysicalPos - 1)
EndFunc

; Rechnet die Monitor-Rechtecke in den Koordinatenraum der Fenster-APIs um.
; Der Faktor 1.0 bedeutet, dass beide Raeume identisch sind.
Func _ScaleMonitorRects(ByRef $aMonitors, $fScale)
    If Not IsArray($aMonitors) Then Return
    If $fScale = 1.0 Then Return

    For $i = 1 To $aMonitors[0][0]
        $aMonitors[$i][0] = Int($aMonitors[$i][0] * $fScale)
        $aMonitors[$i][1] = Int($aMonitors[$i][1] * $fScale)
        $aMonitors[$i][2] = Int($aMonitors[$i][2] * $fScale)
        $aMonitors[$i][3] = Int($aMonitors[$i][3] * $fScale)
    Next
EndFunc

; Ordnet die HMONITOR-Handles den Monitoren zu, indem die Rechtecke verglichen
; werden. Die erweiterte Erkennung sortiert nach Display-Nummer - die
; Reihenfolge der Handles entspricht dann nicht mehr der Monitor-Reihenfolge
; und die DPI-Abfrage liefe ins Leere.
Func _CollectMonitorHandlesByRect($aMonitors)
    If Not IsArray($aMonitors) Then Return
    If $aMonitors[0][0] < 1 Then Return

    Local $tData = DllStructCreate("int Count;handle Monitors[12]")
    Local $hCallback = DllCallbackRegister("_MonitorEnumCallback", "bool", "handle;handle;ptr;lparam")
    If $hCallback = 0 Then
        _LogWarning("Monitor-Handles nicht zuordenbar - die DPI-Erkennung nutzt die Heuristik")
        Return
    EndIf

    Local $aEnum = DllCall("user32.dll", "bool", "EnumDisplayMonitors", "handle", 0, "ptr", 0, _
                           "ptr", DllCallbackGetPtr($hCallback), "lparam", DllStructGetPtr($tData))
    DllCallbackFree($hCallback)
    If @error Then
        _LogWarning("Monitor-Handles nicht zuordenbar - die DPI-Erkennung nutzt die Heuristik")
        Return
    EndIf
    If Not $aEnum[0] Then
        _LogWarning("Monitor-Handles nicht zuordenbar - die DPI-Erkennung nutzt die Heuristik")
        Return
    EndIf

    Local $iCount = DllStructGetData($tData, "Count")
    ReDim $g_aMonitorHandles[$aMonitors[0][0] + 1]

    For $i = 1 To $iCount
        Local $hMonitor = DllStructGetData($tData, "Monitors", $i)

        Local $tMonitorInfo = DllStructCreate("dword Size;int Left;int Top;int Right;int Bottom;int WorkLeft;int WorkTop;int WorkRight;int WorkBottom;dword Flags")
        DllStructSetData($tMonitorInfo, "Size", DllStructGetSize($tMonitorInfo))

        Local $aResult = DllCall("user32.dll", "bool", "GetMonitorInfo", "handle", $hMonitor, "ptr", DllStructGetPtr($tMonitorInfo))
        If @error Then ContinueLoop
        If Not $aResult[0] Then ContinueLoop

        ; Ueber die Position zuordnen, nicht ueber die Groesse: die beiden
        ; Quellen koennen unterschiedliche Aufloesungen melden (effektive
        ; DEVMODE-Aufloesung gegen physische GetMonitorInfo-Pixel).
        Local $iLeft = DllStructGetData($tMonitorInfo, "Left")
        Local $iTop = DllStructGetData($tMonitorInfo, "Top")

        For $j = 1 To $aMonitors[0][0]
            If $g_aMonitorHandles[$j] = 0 And _
               $aMonitors[$j][2] = $iLeft And $aMonitors[$j][3] = $iTop Then
                $g_aMonitorHandles[$j] = $hMonitor
                ExitLoop
            EndIf
        Next
    Next
EndFunc

; Gibt den physisch rechten Nachbar-Monitor zurück
Func _GetPhysicalRightMonitor($iWindowsMonitor)
    Local $iPhysicalPos = _GetPhysicalPositionByWindowsMonitor($iWindowsMonitor)
    If $iPhysicalPos >= $g_iPhysicalMappingCount Then Return 0  ; Ist bereits ganz rechts
    Return _GetWindowsMonitorByPhysicalPosition($iPhysicalPos + 1)
EndFunc
