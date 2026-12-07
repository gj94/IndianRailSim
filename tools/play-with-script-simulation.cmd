@echo off
rem Starts the game with the script simulation instead of the native library.
rem Use it to compare, or if the native simulation ever misbehaves.
start "" "%~dp0TrainGame.exe" -- --script-core
