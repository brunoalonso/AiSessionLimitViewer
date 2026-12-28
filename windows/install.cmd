@echo off
rem Connects the collector in this folder to Claude Code and starts the overlay.
rem The folder must stay where it is. After moving it, run this again.
setlocal

set "PY="
for %%p in (python py) do if not defined PY call %%p -c "import sys; sys.exit(sys.version_info[0] != 3)" >nul 2>&1 && set "PY=%%p"
if not defined PY (
  echo Python 3 is missing. Get it from https://www.python.org/downloads/ and turn on
  echo "Add python.exe to PATH" while installing. Then run this again.
  goto end
)

call %PY% "%~dp0collector.py" --connect %PY%
set "RESULT=%errorlevel%"
if not "%RESULT%"=="0" if not "%RESULT%"=="3" goto end

set "SYS=%SystemRoot%\System32"
"%SYS%\tasklist.exe" /fi "imagename eq AiSessionLimitViewer.exe" | "%SYS%\find.exe" /i "AiSessionLimitViewer.exe" >nul
if errorlevel 1 (
  start "" "%~dp0AiSessionLimitViewer.exe"
  echo Started the overlay. Its settings are in the tray icon, also to start it with Windows.
) else (
  echo The overlay is already running. If it runs from another folder, exit it from its
  echo tray icon and run this again.
)

echo.
if "%RESULT%"=="0" (
  echo Done. Send a message in Claude Code in a terminal, and the overlay fills in after the reply.
) else (
  echo Done, but the overlay gets no readings until the collector is the status line of Claude Code.
)

:end
echo.
pause
