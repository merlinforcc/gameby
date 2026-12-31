@echo off
setlocal
set "GAME_DIR=%~dp0game"

if defined GODOT_BIN (
    if exist "%GODOT_BIN%" goto :launch
)

for %%I in (godot.exe) do set "FOUND_GODOT=%%~$PATH:I"
if defined FOUND_GODOT (
    set "GODOT_BIN=%FOUND_GODOT%"
    goto :launch
)

if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\godot.exe" (
    set "GODOT_BIN=%LOCALAPPDATA%\Microsoft\WinGet\Links\godot.exe"
    goto :launch
)

echo [ERROR] Godot 4 executable not found!
echo Please install Godot 4 (e.g. winget install GodotEngine.GodotEngine)
echo or set the GODOT_BIN environment variable to your godot.exe path.
pause
exit /b 1

:launch
start "" "%GODOT_BIN%" --path "%GAME_DIR%"
endlocal
