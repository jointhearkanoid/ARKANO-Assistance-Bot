@echo off
rem ARKANO Assistance Bot for ArkanoidOS, v1.0 - Lanzador
rem Pide privilegios de Administrador y ejecuta el bot con la PowerShell de 64 bits,
rem sin depender de la directiva de ejecucion del sistema.
setlocal
cd /d "%~dp0"

net session >nul 2>&1
if errorlevel 1 (
    powershell.exe -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

set "PSEXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PSEXE=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"

"%PSEXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0ARKANO.ps1" %*
endlocal
