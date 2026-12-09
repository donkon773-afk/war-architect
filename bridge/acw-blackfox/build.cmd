@echo off
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
cl /nologo /std:c++17 /EHsc /LD /O2 /MT /utf-8 "%~dp0transport.cpp" /Fe:"%~dp0BFBridge_x64.dll" /Fo:"%~dp0transport.obj" /link /IMPLIB:"%~dp0BFBridge.lib"
