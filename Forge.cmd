@echo off
setlocal
cd /d "%~dp0"
if not exist "bin\harness\pwsh\pwsh.exe" (
  echo Run Install-Harness.ps1 first.
  pause
  exit /b 1
)
"bin\harness\pwsh\pwsh.exe" -NoProfile -STA -ExecutionPolicy RemoteSigned -File "%~dp0Forge.ps1" %*
if errorlevel 1 pause
