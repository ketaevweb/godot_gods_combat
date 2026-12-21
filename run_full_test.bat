@echo off
cd "C:\Godot\godot_gods_combat"
"C:\Godot\Godot_v4.7.2-stable_win64.exe\godot.exe" --headless --path . --script res://tests/full_integration_test.gd
echo Full integration test completed
pause