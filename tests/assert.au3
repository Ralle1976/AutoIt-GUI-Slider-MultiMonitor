#cs ----------------------------------------------------------------------------
 Test harness of the AutoIt test scripts

 A failed check prints [FAIL]; _TFinish() prints [ERROR] and exits with 1
 when anything failed. Both are failure markers of scripts/run_checks.py, so
 a test only calls _TCheck() for its conditions and ends with _TFinish().
#ce ----------------------------------------------------------------------------

#include-once

Global $g_iTChecks = 0
Global $g_iTFails = 0

; Prints [PASS] or [FAIL] for a named condition and returns the condition.
Func _TCheck($bCondition, $sName)
    $g_iTChecks += 1
    If $bCondition Then
        ConsoleWrite("[PASS] " & $sName & @CRLF)
        Return True
    EndIf

    $g_iTFails += 1
    ConsoleWrite("[FAIL] " & $sName & @CRLF)
    Return False
EndFunc

; True when both coordinates differ by at most $iTolerance pixels.
Func _TNear($iX1, $iY1, $iX2, $iY2, $iTolerance = 1)
    Return (Abs($iX1 - $iX2) <= $iTolerance And Abs($iY1 - $iY2) <= $iTolerance)
EndFunc

; Ends the script: exit code 0 when every check passed, otherwise 1.
Func _TFinish()
    If $g_iTFails = 0 Then
        ConsoleWrite("All " & $g_iTChecks & " check(s) passed" & @CRLF)
        Exit 0
    EndIf

    ConsoleWrite("[ERROR] " & $g_iTFails & " of " & $g_iTChecks & " check(s) failed" & @CRLF)
    Exit 1
EndFunc
