@echo off
setlocal
if /I "%VSCMD_ARG_TGT_ARCH%"=="x64" (
  where cl >nul 2>nul && goto :build
)
call :setup_msvc || exit /b 1
:build
if not exist "build\stage\windows-amd64" mkdir "build\stage\windows-amd64" || exit /b 1
if not exist "build\obj\beyondbridge-streamer" mkdir "build\obj\beyondbridge-streamer" || exit /b 1
set "RC_VER_FLAGS="
if defined BEYONDBRIDGE_VER_MAJOR set "RC_VER_FLAGS=/dBEYONDBRIDGE_VER_MAJOR=%BEYONDBRIDGE_VER_MAJOR% /dBEYONDBRIDGE_VER_MINOR=%BEYONDBRIDGE_VER_MINOR% /dBEYONDBRIDGE_VER_PATCH=%BEYONDBRIDGE_VER_PATCH% /dBEYONDBRIDGE_VER_BUILD=%BEYONDBRIDGE_VER_BUILD%"
rc /nologo %RC_VER_FLAGS% /fo build\obj\beyondbridge-streamer\beyondbridge_streamer.res tools\beyondbridge-streamer\beyondbridge_streamer.rc || exit /b 1
cl /nologo /O2 /EHsc /std:c++20 /utf-8 /DWIN32_LEAN_AND_MEAN /DNOMINMAX /Fo:build\obj\beyondbridge-streamer\ /Fe:build\stage\windows-amd64\beyondbridge-streamer.exe ^
  tools\beyondbridge-streamer\main.cpp ^
  tools\beyondbridge-streamer\dxgi_capture.cpp ^
  tools\beyondbridge-streamer\mf_encoder.cpp ^
  tools\beyondbridge-streamer\input_inject.cpp ^
  tools\beyondbridge-streamer\virtual_display.cpp ^
  tools\beyondbridge-streamer\audio_capture.cpp ^
  tools\beyondbridge-streamer\clipboard_sync.cpp ^
  /link build\obj\beyondbridge-streamer\beyondbridge_streamer.res d3d11.lib dxgi.lib mfplat.lib mfuuid.lib mf.lib user32.lib gdi32.lib ws2_32.lib ole32.lib oleaut32.lib oleacc.lib advapi32.lib setupapi.lib cfgmgr32.lib winmm.lib mmdevapi.lib wtsapi32.lib || exit /b 1
echo Built build\stage\windows-amd64\beyondbridge-streamer.exe
exit /b 0

:setup_msvc
set "VSDEVCMD="
if exist "%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" (
  for /f "usebackq delims=" %%I in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do (
    if exist "%%I\Common7\Tools\VsDevCmd.bat" set "VSDEVCMD=%%I\Common7\Tools\VsDevCmd.bat"
  )
)
if not defined VSDEVCMD if exist "D:\Microsoft Visual Studio\18\Community\Common7\Tools\VsDevCmd.bat" (
  set "VSDEVCMD=D:\Microsoft Visual Studio\18\Community\Common7\Tools\VsDevCmd.bat"
)
if not defined VSDEVCMD (
  echo [error] Visual Studio C++ x64 toolchain ^(cl.exe / VsDevCmd.bat^) not found.
  exit /b 1
)
call "%VSDEVCMD%" -arch=amd64 -no_logo || exit /b 1
exit /b 0
