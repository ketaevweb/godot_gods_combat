@echo off
cd "C:\Godot\godot_gods_combat"
"C:\Godot\Godot_v4.7.2-stable_win64.exe\godot.exe" --headless --path . --script res://tests/smoke_test.gd
echo Smoke test completed
pause