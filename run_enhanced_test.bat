@echo off
cd "C:\Godot\godot_gods_combat"
"C:\Godot\Godot_v4.7.2-stable_win64.exe\godot.exe" --headless --path . --script res://tests/enhanced_system_test.gd
echo Enhanced system test completed
pause