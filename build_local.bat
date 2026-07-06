@echo off
set GODOT_EXE=godot
mkdir build 2>nul
%GODOT_EXE% --headless --path . --export-release "Windows Desktop" "build\ProtocolSobesednik3D.exe"
pause
