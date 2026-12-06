#include-once
#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include "..\includes\GlobalVars.au3"
#include "Logging.au3"

; ==========================================
; Close Request Module
;
; Beendet die App, wenn ein anderes Programm sie um Schliessen bittet:
; WinClose(), taskkill ohne /F und der Abmeldevorgang senden WM_CLOSE.
;
; Opt("GUICloseOnESC", 0) wirkt weiter als auf die ESC-Taste: AutoIt reicht
; dann WM_CLOSE nicht mehr als Close-Ereignis weiter, und die App bliebe
; stehen. Der registrierte Handler merkt den Wunsch deshalb selbst. Die
; Hauptschleife ruft danach dieselbe Schliessen-Routine auf wie das
; Tray-Menue und Alt+F4 (SC_CLOSE).
; ==========================================

; Registriert den Handler fuer WM_CLOSE. True, wenn AutoIt ihn annahm.
Func _RegisterCloseRequestHandler()
    Local $bRegistered = GUIRegisterMsg($WM_CLOSE, "_OnCloseRequest")
    If $bRegistered Then
        _LogInfo("Handler fuer Schliesswuenche von aussen registriert")
    Else
        _LogWarning("Handler fuer Schliesswuenche von aussen nicht registrierbar - die App endet dann nur ueber Tray-Menue und Alt+F4")
    EndIf
    Return $bRegistered
EndFunc

; True, wenn seit dem letzten Aufruf ein Schliesswunsch fuer das
; Hauptfenster kam. Die Frage erledigt ihn zugleich.
Func _CloseRequested()
    If Not $g_bCloseRequested Then Return False
    $g_bCloseRequested = False
    Return True
EndFunc

; Callback fuer WM_CLOSE, gilt fuer alle AutoIt-GUI-Fenster dieser App.
; Er merkt den Wunsch nur und kehrt sofort zurueck: Ob Exit mitten in der
; Nachrichtenverarbeitung sauber endet, ist nicht belegt - die Schleife
; ausserhalb ist der Weg, den die App immer schon geht.
Func _OnCloseRequest($hWnd, $iMsg, $iWParam, $iLParam)
    If $hWnd = $g_hMainGUI Then $g_bCloseRequested = True
    Return $GUI_RUNDEFMSG
EndFunc
