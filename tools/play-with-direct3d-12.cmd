@echo off
rem Starts the game drawing with Direct3D 12 instead of Vulkan. Try it if the game
rem ever freezes on a still picture: the freeze captured on 1 December 2026 was inside
rem the Vulkan side of the graphics driver. The first start compiles shaders and is slow.
start "" "%~dp0TrainGame.exe" --rendering-driver d3d12
