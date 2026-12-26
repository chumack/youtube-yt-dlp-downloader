@echo off
setlocal EnableExtensions
set "ROOT=%~dp0"

rem Check for an actual .NET SDK, not just the dotnet runtime.
rem Many PCs have dotnet.exe (runtime only) without any SDK installed.
set "HAS_SDK=0"
where dotnet >nul 2>nul
if not errorlevel 1 (
  dotnet --list-sdks 2>nul | findstr /r "^[0-9]" >nul
  if not errorlevel 1 set "HAS_SDK=1"
)

if "%HAS_SDK%"=="1" goto :csharp

echo .NET SDK not found - using the Python host instead.
call :find_python
if errorlevel 1 goto :no_python
goto :pythonhost

:csharp
echo Found .NET SDK - building the C# host.
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%native-host\build-host.ps1"
if errorlevel 1 (
  echo C# host build failed - falling back to the Python host.
  call :find_python
  if errorlevel 1 goto :no_python
  goto :pythonhost
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%native-host\install-native-host.ps1"
if errorlevel 1 (
  echo Native host registration failed.
  pause
  exit /b 1
)
goto :done

:pythonhost
powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%native-host\python-host\install-python-host.ps1"
if errorlevel 1 (
  echo Python native host installation failed.
  pause
  exit /b 1
)
goto :done

rem Verify a candidate really runs Python (skips the Microsoft Store stub
rem in AppData\Local\Microsoft\WindowsApps, which opens the Store instead).
:find_python
for %%P in (python python3) do (
  for /f "delims=" %%X in ('where %%P 2^>nul') do (
    echo %%X | findstr /i "WindowsApps" >nul
    if errorlevel 1 (
      "%%X" -c "import sys; assert sys.version_info >= (3, 8)" >nul 2>nul
      if not errorlevel 1 exit /b 0
    )
  )
)
where py >nul 2>nul
if not errorlevel 1 (
  py -3 -c "import sys; assert sys.version_info >= (3, 8)" >nul 2>nul
  if not errorlevel 1 exit /b 0
)
exit /b 1

:no_python
echo ERROR: no working Python 3.8+ found in PATH.
echo Install Python 3.8+ from https://www.python.org/downloads/
echo ^(tick "Add python.exe to PATH" during setup^), then run this file again.
echo Downloads also require yt-dlp and ffmpeg in PATH.
pause
exit /b 1

:done
echo.
echo Done. Restart your browser, then reload the extension.
pause
exit /b 0
