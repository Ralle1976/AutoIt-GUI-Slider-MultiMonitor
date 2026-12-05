#include-once
#include "..\includes\GlobalVars.au3"
#include "..\includes\Constants.au3"
#include "MonitorDetection.au3"
#include "SlideGeometry.au3"
#include "Logging.au3"
#include "Visualization.au3"

; ==========================================
; Slider Logic Module
; ==========================================

; Hauptfunktion für Fenster-Sliding
Func _SlideWindow($hWindow, $iScreenNum = Default, $sSide = Default, $sInOrOut = Default)
    ; Parameter-Validierung
    If $g_bIsAnimating Then Return SetError($ERR_ANIMATION_ACTIVE, 0, False)
    If Not IsHWnd($hWindow) Then $hWindow = GUICtrlGetHandle($hWindow)
    If $iScreenNum = Default Then $iScreenNum = $g_iCurrentScreenNumber
    If $sSide = Default Then $sSide = $g_sSwitchSide
    If $sInOrOut = Default Then $sInOrOut = $ANIM_OUT
    
    ; Monitor-Validierung
    If $iScreenNum < 1 Or $iScreenNum > $g_aMonitors[0][0] Then
        Return SetError($ERR_INVALID_MONITOR, 0, False)
    EndIf
    
    $g_bIsAnimating = True
    Local $bResult = __PerformSlideAnimation($hWindow, $iScreenNum, $sSide, $sInOrOut)
    $g_bIsAnimating = False

    ; @error ist Teil der Rueckgabe - die Fassade reicht ihn an den Host durch.
    ; Ein Fehlschlag braucht deshalb einen eigenen Code, ein Erfolg die 0.
    If Not $bResult Then Return SetError($ERR_SLIDE_FAILED, 0, False)

    ; Update globale Variablen
    $g_iCurrentScreenNumber = $iScreenNum

    _LogDebug("=== _SlideWindow STATUS UPDATE ===")
    _LogDebug("Slide-Aktion: " & $sSide & " -> " & $sInOrOut)
    _LogDebug("Auto-Slide aktiv: " & $g_bAutoSlideActive_Internal)

    ; WICHTIG: Überschreibe g_sSwitchSide nur bei manuellen Slides, NICHT bei Auto-Slide!
    If Not $g_bAutoSlideActive_Internal Then
        _LogDebug("MANUELLER SLIDE - Setze g_sSwitchSide: '" & $g_sSwitchSide & "' -> '" & $sSide & "'")
        $g_sSwitchSide = $sSide
        _LogDebug("Manueller Slide: g_sSwitchSide auf '" & $sSide & "' gesetzt")
    Else
        _LogDebug("AUTO-SLIDE - g_sSwitchSide NICHT überschrieben (bleibt: '" & $g_sSwitchSide & "')")
    EndIf

    $g_bWindowIsOut = ($sInOrOut = $ANIM_OUT)
    _LogDebug("Setze g_bWindowIsOut=" & $g_bWindowIsOut)

    If $sInOrOut = $ANIM_OUT Then
        $g_sWindowIsAt = $sSide
        _LogDebug("Slide OUT - Setze g_sWindowIsAt='" & $sSide & "'")
    Else
        $g_sWindowIsAt = $POS_CENTER  ; Nach Slide IN ist das Fenster zentriert
        _LogDebug("Slide IN - Setze g_sWindowIsAt='Center'")
        ; WICHTIG: Bei Auto-Slide IN behalte die vorherige Slide-Richtung für den nächsten manuellen Klick
        If $g_bAutoSlideActive_Internal Then
            _LogDebug("Auto-Slide IN: Behalte g_sSwitchSide='" & $g_sSwitchSide & "' für den nächsten manuellen Slide")
        EndIf
    EndIf

    _LogInfo("=== STATUS FINAL ===")
    _LogInfo("WindowIsOut=" & $g_bWindowIsOut & ", WindowIsAt=" & $g_sWindowIsAt & ", SwitchSide=" & $g_sSwitchSide)
    _LogInfo("=== STATUS ENDE ===")

    Return SetError(0, 0, True)
EndFunc

; Interne Funktion für die Animation (basierend auf Original-Code)
Func __PerformSlideAnimation($hWindow, $iScreenNum, $sSide, $sInOrOut)
    Local $aWindowPos = WinGetPos($hWindow)
    If Not IsArray($aWindowPos) Then
        _LogError("Konnte Fensterposition nicht ermitteln")
        Return False
    EndIf
    
    _LogWindowPosition($hWindow, "Vor Animation")
    _LogSlideOperation($sSide, $sInOrOut, $iScreenNum)
    
    ; Sicherstellen, dass wir gültige Monitor-Daten haben
    If $iScreenNum < 1 Or $iScreenNum > $g_aMonitors[0][0] Then
        _LogError("Ungültiger Monitor-Index: " & $iScreenNum)
        Return False
    EndIf
    
    ; Monitor-Koordinaten für Logging
    _LogDebug("Monitor " & $iScreenNum & " - Position: X=" & $g_aMonitors[$iScreenNum][2] & ", Y=" & $g_aMonitors[$iScreenNum][3] & _
             ", Breite=" & $g_aMonitors[$iScreenNum][0] & ", Höhe=" & $g_aMonitors[$iScreenNum][1])
    _LogDebug("Fenster - Position: X=" & $aWindowPos[0] & ", Y=" & $aWindowPos[1] & _
             ", Breite=" & $aWindowPos[2] & ", Höhe=" & $aWindowPos[3])
    
    Local $bSlideOut = ($sInOrOut = $ANIM_OUT Or $sInOrOut = "Out")
    Local $aTarget

    If $bSlideOut Then
        $aTarget = _ParkWindow($aWindowPos[0], $aWindowPos[1], $aWindowPos[2], $aWindowPos[3], $iScreenNum, $sSide)
    Else
        $aTarget = _GetSlideInPosition($aWindowPos[0], $aWindowPos[1], $aWindowPos[2], $aWindowPos[3], $iScreenNum, $sSide)
        $g_bParkedPosValid = False
    EndIf

    ; Animationsgeschwindigkeit aus der Konfiguration anwenden
    Local $iSleepMs = $g_iAnimationSpeed
    If $iSleepMs < 1 Then $iSleepMs = 20

    ; Animationsschritte aus der Konfiguration (INI: SlideSteps)
    Local $iSteps = $g_iSlideSteps
    If $iSteps < 1 Then $iSteps = 10

    Local $iDeltaX = $aTarget[0] - $aWindowPos[0]
    Local $iDeltaY = $aTarget[1] - $aWindowPos[1]
    Local $iProgress
    For $i = 1 To $iSteps
        $iProgress = $i / $iSteps
        WinMove($hWindow, "", $aWindowPos[0] + ($iDeltaX * $iProgress), $aWindowPos[1] + ($iDeltaY * $iProgress))
        _UpdateVisualization()
        Sleep($iSleepMs)
    Next
    
    _LogWindowPosition($hWindow, "Nach Animation")
    
    Return True
EndFunc

; Bestimmt die beste Slide-Richtung basierend auf Monitor-Layout
Func _DetermineSlideDirection($iFromMonitor, $iToMonitor = 0)
    If $iToMonitor = 0 Then
        ; Automatische Richtungsbestimmung
        Return _GetAvailableSlideDirection($iFromMonitor)
    EndIf
    
    ; Bestimme Richtung zwischen zwei Monitoren
    Local $iFromX = $g_aMonitors[$iFromMonitor][2] + ($g_aMonitors[$iFromMonitor][0] / 2)
    Local $iFromY = $g_aMonitors[$iFromMonitor][3] + ($g_aMonitors[$iFromMonitor][1] / 2)
    Local $iToX = $g_aMonitors[$iToMonitor][2] + ($g_aMonitors[$iToMonitor][0] / 2)
    Local $iToY = $g_aMonitors[$iToMonitor][3] + ($g_aMonitors[$iToMonitor][1] / 2)
    
    Local $iDeltaX = $iToX - $iFromX
    Local $iDeltaY = $iToY - $iFromY
    
    If Abs($iDeltaX) > Abs($iDeltaY) Then
        If $iDeltaX > 0 Then
            Return $POS_RIGHT
        Else
            Return $POS_LEFT
        EndIf
    Else
        If $iDeltaY > 0 Then
            Return $POS_BOTTOM
        Else
            Return $POS_TOP
        EndIf
    EndIf
EndFunc

; Ermittelt verfügbare Slide-Richtungen
Func _GetAvailableSlideDirection($iMonitor)
    ; Prüfe alle Richtungen und gib die erste verfügbare zurück
    Local $aDirections[4] = [$POS_TOP, $POS_RIGHT, $POS_BOTTOM, $POS_LEFT]
    
    For $i = 0 To 3
        If Not _HasAdjacentMonitor($iMonitor, $aDirections[$i]) Then
            Return $aDirections[$i]
        EndIf
    Next
    
    ; Wenn alle Richtungen belegt sind, Standard zurückgeben
    Return $POS_TOP
EndFunc

; Bewegt GUI zum nächsten Monitor
Func _MoveToNextMonitor($hWindow, $sDirection)
    Local $aPos = WinGetPos($hWindow)
    If Not IsArray($aPos) Then Return False
    
    Local $iCurrentMonitor = $g_iCurrentScreenNumber
    Local $iNextMonitor = 0
    
    ; Verwende physisches Mapping für Links/Rechts-Navigation
    Switch $sDirection
        Case $POS_LEFT
            $iNextMonitor = _GetPhysicalLeftMonitor($iCurrentMonitor)
        Case $POS_RIGHT
            $iNextMonitor = _GetPhysicalRightMonitor($iCurrentMonitor)
        Case Else
            ; Für Top/Bottom verwende die alte Methode
            $iNextMonitor = _HasAdjacentMonitor($iCurrentMonitor, $sDirection)
    EndSwitch
    
    If $iNextMonitor > 0 Then
        _LogInfo("Wechsle von Monitor " & $iCurrentMonitor & " zu Monitor " & $iNextMonitor)
        
        ; Positioniere GUI auf dem neuen Monitor am gegenüberliegenden Rand
        Local $iNewX = $aPos[0]
        Local $iNewY = $aPos[1]
        
        Switch $sDirection
            Case $POS_LEFT
                ; Vom linken Rand des aktuellen zum rechten Rand des nächsten Monitors
                $iNewX = $g_aMonitors[$iNextMonitor][2] + $g_aMonitors[$iNextMonitor][0] - $aPos[2]
                
            Case $POS_RIGHT  
                ; Vom rechten Rand des aktuellen zum linken Rand des nächsten Monitors
                $iNewX = $g_aMonitors[$iNextMonitor][2]
                
            Case $POS_TOP
                ; Vom oberen Rand des aktuellen zum unteren Rand des nächsten Monitors
                $iNewY = $g_aMonitors[$iNextMonitor][3] + $g_aMonitors[$iNextMonitor][1] - $aPos[3]
                
            Case $POS_BOTTOM
                ; Vom unteren Rand des aktuellen zum oberen Rand des nächsten Monitors
                $iNewY = $g_aMonitors[$iNextMonitor][3]
        EndSwitch
        
        ; Y-Position an neuen Monitor anpassen wenn nötig
        ; Behalte relative Position innerhalb des Monitor-Bereichs bei
        Local $iCurrentMonitorHeight = $g_aMonitors[$iCurrentMonitor][1]
        Local $iNextMonitorHeight = $g_aMonitors[$iNextMonitor][1]

        ; Division durch 0 bei unbrauchbarer Monitor-Geometrie vermeiden
        Local $iCurrentRelativeY = 0
        If $iCurrentMonitorHeight > 0 And $iNextMonitorHeight > 0 Then
            $iCurrentRelativeY = ($aPos[1] - $g_aMonitors[$iCurrentMonitor][3]) / $iCurrentMonitorHeight
        Else
            _LogWarning("Ungültige Monitor-Höhe - verwende Zielposition ohne relative Anpassung")
        EndIf
        
        ; Setze Y-Position relativ zum neuen Monitor (aber nur wenn horizontal gewechselt wird)
        If $sDirection = $POS_LEFT Or $sDirection = $POS_RIGHT Then
            $iNewY = $g_aMonitors[$iNextMonitor][3] + ($iCurrentRelativeY * $iNextMonitorHeight)
            ; Stelle sicher, dass GUI vollständig auf dem Monitor ist
            If $iNewY + $aPos[3] > $g_aMonitors[$iNextMonitor][3] + $iNextMonitorHeight Then
                $iNewY = $g_aMonitors[$iNextMonitor][3] + $iNextMonitorHeight - $aPos[3]
            EndIf
            If $iNewY < $g_aMonitors[$iNextMonitor][3] Then
                $iNewY = $g_aMonitors[$iNextMonitor][3]
            EndIf
        EndIf
        
        _LogInfo("Bewege GUI von (" & $aPos[0] & "," & $aPos[1] & ") zu (" & $iNewX & "," & $iNewY & ")")
        
        ; Bewege GUI zum neuen Monitor
        WinMove($hWindow, "", $iNewX, $iNewY)
        
        ; Update globale Variablen
        $g_iCurrentScreenNumber = $iNextMonitor
        $g_bWindowIsOut = False
        $g_bParkedPosValid = False
        $g_sWindowIsAt = $POS_CENTER
        
        ; Optional: Slide-In Animation auf dem neuen Monitor
        ; Kommentar entfernen für automatisches herausfahren auf dem neuen Monitor
        ; _SlideWindow($hWindow, $iNextMonitor, $sDirection, $ANIM_OUT)
        
        Return True
    EndIf
    
    Return False
EndFunc

; Zentriert GUI auf einem bestimmten Monitor
Func _CenterOnMonitor($hWindow, $iMonitor = Default)
    If $iMonitor = Default Then $iMonitor = $g_iCurrentScreenNumber
    
    ; Stelle sicher, dass Monitor-Index gültig ist
    If $iMonitor < 1 Or $iMonitor > $g_aMonitors[0][0] Then
        _LogWarning("Ungültiger Monitor-Index in _CenterOnMonitor: " & $iMonitor)
        ; Fallback auf primären Monitor
        $iMonitor = _GetPrimaryMonitor()
        If $iMonitor < 1 Then $iMonitor = 1  ; Letzter Fallback
        _LogInfo("Verwende Monitor " & $iMonitor & " als Fallback")
    EndIf
    
    Local $aPos = WinGetPos($hWindow)
    If Not IsArray($aPos) Then Return False
    
    Local $iX = $g_aMonitors[$iMonitor][2] + ($g_aMonitors[$iMonitor][0] - $aPos[2]) / 2
    Local $iY = $g_aMonitors[$iMonitor][3] + ($g_aMonitors[$iMonitor][1] - $aPos[3]) / 2
    
    WinMove($hWindow, "", $iX, $iY)
    $g_iCurrentScreenNumber = $iMonitor
    $g_bWindowIsOut = False
    $g_bParkedPosValid = False
    $g_sWindowIsAt = $POS_CENTER
    
    ; WICHTIG: g_sSwitchSide wird NICHT geändert, damit die manuelle Slide-Richtung erhalten bleibt
    _LogDebug("CenterOnMonitor: g_sSwitchSide bleibt unverändert: '" & $g_sSwitchSide & "'")
    
    Return True
EndFunc

; Side a slid-out window is parked at
Func _GetParkedSide()
    Switch $g_sWindowIsAt
        Case $POS_LEFT, $POS_RIGHT, $POS_TOP, $POS_BOTTOM
            Return $g_sWindowIsAt
    EndSwitch
    Return $g_sSwitchSide
EndFunc

; Toggle Slide In/Out
Func _ToggleSlide($hWindow, $sDirection = Default)
    If $sDirection = Default Then $sDirection = $g_sSwitchSide
    
    If $g_bWindowIsOut Then
        ; Slide in from the side the window is parked at - auto-slide may have
        ; used a temporary direction that g_sSwitchSide does not know.
        $sDirection = _GetParkedSide()
        Return _SlideWindow($hWindow, $g_iCurrentScreenNumber, $sDirection, $ANIM_IN)
    Else
        Return _SlideWindow($hWindow, $g_iCurrentScreenNumber, $sDirection, $ANIM_OUT)
    EndIf
EndFunc

; Prueft ob ein Fenster verloren ist. Ein ausgefahrenes Fenster steht bewusst
; ausserhalb des sichtbaren Bereichs und gilt nur dann als verloren, wenn
; sein sichtbarer Rand keinen Monitor mehr beruehrt (z. B. Monitor abgezogen).
Func _IsWindowOutOfBounds($iX, $iY, $iW, $iH)
    If $g_bWindowIsOut Then Return (_GetVisibleExtent($iX, $iY, $iW, $iH, True) = 0)
    Return _IsRectOutOfBounds($iX, $iY, $iW, $iH)
EndFunc

; Bringt die GUI zurueck in den sichtbaren Bereich. Auf ausdruecklichen Wunsch
; (Hotkey, Tray) holt sie auch ein ausgefahrenes Fenster zurueck.
Func _RecoverLostWindow($hWindow)
    Local $aPos = WinGetPos($hWindow)
    If Not IsArray($aPos) Then
        _LogError("Konnte Fensterposition nicht ermitteln")
        Return False
    EndIf

    _LogDebug("Aktuelle Position: X=" & $aPos[0] & ", Y=" & $aPos[1])

    If Not $g_bWindowIsOut And Not _IsWindowOutOfBounds($aPos[0], $aPos[1], $aPos[2], $aPos[3]) Then
        _LogInfo("GUI ist im sichtbaren Bereich")
        Return True
    EndIf

    ; Zielmonitor: der aktuelle, sonst der unter dem Fenster, sonst der primaere
    Local $iTargetMonitor = $g_iCurrentScreenNumber
    If $iTargetMonitor < 1 Or $iTargetMonitor > $g_aMonitors[0][0] Then
        $iTargetMonitor = _GetMonitorAtPoint($aPos[0] + $aPos[2] / 2, $aPos[1] + $aPos[3] / 2)
        If $iTargetMonitor < 1 Then $iTargetMonitor = _GetPrimaryMonitor()
        If $iTargetMonitor < 1 Then $iTargetMonitor = 1
        _LogWarning("Korrigiere ungueltigen Monitor-Index von " & $g_iCurrentScreenNumber & " auf " & $iTargetMonitor)
        $g_iCurrentScreenNumber = $iTargetMonitor
    EndIf

    _LogWarning("Fuehre GUI-Wiederherstellung aus - zentriere auf Monitor " & $iTargetMonitor)
    Return _CenterOnMonitor($hWindow, $iTargetMonitor)
EndFunc