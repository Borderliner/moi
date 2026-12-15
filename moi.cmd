@echo off
setlocal
if not defined MOI_SDK set "MOI_SDK=%USERPROFILE%\.moi\sdk"
set "bin=%MOI_SDK%\csv10.4.1\ta6nt\bin\ta6nt"
if not exist "%bin%\scheme.exe" goto bootstrap
if exist "%bin%\moi-host-2.dll" goto ready
:bootstrap
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0tools\bootstrap.ps1" 1>&2
if errorlevel 1 exit /b 1
:ready
"%bin%\scheme.exe" --script "%~dp0tools\moi.ss" %*
exit /b %errorlevel%
