@echo off
setlocal
if /I "%VSCMD_ARG_TGT_ARCH%"=="x64" (
  where cl >nul 2>nul && goto :build
)
call :setup_msvc || exit /b 1
:build
if not exist "build\obj\beyondbridge-viewer" mkdir "build\obj\beyondbridge-viewer" || exit /b 1
if not exist "build\stage\windows-amd64" mkdir "build\stage\windows-amd64" || exit /b 1
set "RC_VER_FLAGS="
if defined BEYONDBRIDGE_VER_MAJOR set "RC_VER_FLAGS=/dBEYONDBRIDGE_VER_MAJOR=%BEYONDBRIDGE_VER_MAJOR% /dBEYONDBRIDGE_VER_MINOR=%BEYONDBRIDGE_VER_MINOR% /dBEYONDBRIDGE_VER_PATCH=%BEYONDBRIDGE_VER_PATCH% /dBEYONDBRIDGE_VER_BUILD=%BEYONDBRIDGE_VER_BUILD%"
rc /nologo %RC_VER_FLAGS% /fo build\obj\beyondbridge-viewer\beyondbridge_viewer.res tools\beyondbridge-viewer\beyondbridge_viewer.rc || exit /b 1
cl /nologo /O2 /EHsc /std:c++20 /utf-8 /DUNICODE /D_UNICODE /DWIN32_LEAN_AND_MEAN /DNOMINMAX /Fo:build\obj\beyondbridge-viewer\ /Fe:build\stage\windows-amd64\beyondbridge-viewer.exe ^
  tools\beyondbridge-viewer\main.cpp ^
  tools\beyondbridge-viewer\rdp_ax_host.cpp ^
  tools\beyondbridge-viewer\direct_stream_host.cpp ^
  tools\beyondbridge-viewer\mf_video_decoder.cpp ^
  tools\beyondbridge-viewer\stream_renderer.cpp ^
  tools\beyondbridge-viewer\remote_audio_player.cpp ^
  tools\beyondbridge-viewer\hud_overlay.cpp ^
  tools\beyondbridge-viewer\shortcut_interceptor.cpp ^
  /link /SUBSYSTEM:WINDOWS build\obj\beyondbridge-viewer\beyondbridge_viewer.res user32.lib advapi32.lib gdi32.lib d2d1.lib dwrite.lib windowscodecs.lib iphlpapi.lib ole32.lib oleaut32.lib uuid.lib imm32.lib ws2_32.lib shell32.lib d3d11.lib dxgi.lib mfplat.lib mfuuid.lib mf.lib mmdevapi.lib || exit /b 1
echo Built build\stage\windows-amd64\beyondbridge-viewer.exe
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
