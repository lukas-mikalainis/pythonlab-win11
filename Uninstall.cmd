@echo off
setlocal
set "PSBIN=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PSBIN=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%PSBIN%" -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "%~dp0Uninstall.ps1"
set "RESULT=%ERRORLEVEL%"
if /I not "%~1"=="/quiet" pause
exit /b %RESULT%

