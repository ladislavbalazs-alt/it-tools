@echo off
rem ram_diag.bat - spusti ram_diag.ps1 z tohto priecinka (ExecutionPolicy Bypass).
rem Ak nebezi ako spravca, vyziada si UAC; pri odmietnuti pokracuje ako bezny pouzivatel.
rem Parametre sa prenesu do skriptu, napr.:  ram_diag.bat -Samples 12 -IntervalSec 10

net session >nul 2>&1 && goto run
powershell -NoProfile -Command "$p = @{ FilePath = '%~f0'; Verb = 'RunAs'; ErrorAction = 'Stop' }; $a = '%*'; if ($a.Trim()) { $p.ArgumentList = $a }; try { Start-Process @p; exit 0 } catch { exit 1 }" && exit /b
echo Prava spravcu neboli udelene - pokracujem ako bezny pouzivatel.

:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ram_diag.ps1" %*
echo.
pause
