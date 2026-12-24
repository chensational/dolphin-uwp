@echo off
rem SPDX-License-Identifier: GPL-2.0-or-later
rem Starts the installer in files\install.ps1.
title Slippi for Xbox installer
if not exist "%~dp0files\install.ps1" (
  echo Windows opened this file from inside the zip, so it can't find the rest.
  echo Close this window, right-click the zip, choose "Extract All", and run it from the new folder.
  echo.
  pause
  exit /b 1
)
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0files\install.ps1"
set RESULT=%ERRORLEVEL%
if not defined XBOX_ADDRESS (
  echo.
  pause
)
exit /b %RESULT%
