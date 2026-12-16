@echo off
setlocal
if not exist "build\stage\windows-arm64" mkdir "build\stage\windows-arm64" || exit /b 1
if not exist "build\obj\beyondbridge-streamer" mkdir "build\obj\beyondbridge-streamer" || exit /b 1
set "RC_VER_FLAGS="
if defined BEYONDBRIDGE_VER_MAJOR set "RC_VER_FLAGS=/dBEYONDBRIDGE_VER_MAJOR=%BEYONDBRIDGE_VER_MAJOR% /dBEYONDBRIDGE_VER_MINOR=%BEYONDBRIDGE_VER_MINOR% /dBEYONDBRIDGE_VER_PATCH=%BEYONDBRIDGE_VER_PATCH% /dBEYONDBRIDGE_VER_BUILD=%BEYONDBRIDGE_VER_BUILD%"
zig rc %RC_VER_FLAGS% /fo build\obj\beyondbridge-streamer\beyondbridge_streamer_arm64.res tools\beyondbridge-streamer\beyondbridge_streamer.rc || exit /b 1
zig c++ -target aarch64-windows-gnu -std=c++20 -O2 -s -DWIN32_LEAN_AND_MEAN -DNOMINMAX ^
  -Wno-nullability-completeness -Itools/beyondbridge-streamer ^
  tools/beyondbridge-streamer/main.cpp ^
  tools/beyondbridge-streamer/dxgi_capture.cpp ^
  tools/beyondbridge-streamer/mf_encoder.cpp ^
  tools/beyondbridge-streamer/input_inject.cpp ^
  tools/beyondbridge-streamer/virtual_display.cpp ^
  tools/beyondbridge-streamer/audio_capture.cpp ^
  tools/beyondbridge-streamer/clipboard_sync.cpp ^
  build/obj/beyondbridge-streamer/beyondbridge_streamer_arm64.res ^
  -o build\stage\windows-arm64\beyondbridge-streamer.exe ^
  -ld3d11 -ldxgi -lmfplat -lmfuuid -lmf -luser32 -lgdi32 -lws2_32 -lole32 -loleaut32 -loleacc -ladvapi32 -lsetupapi -lcfgmgr32 -lwinmm -lmmdevapi -lwtsapi32 || exit /b 1
echo Built build\stage\windows-arm64\beyondbridge-streamer.exe
exit /b 0
