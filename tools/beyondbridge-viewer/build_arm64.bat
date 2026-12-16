@echo off
setlocal
if not exist "build\obj\beyondbridge-viewer" mkdir "build\obj\beyondbridge-viewer" || exit /b 1
if not exist "build\stage\windows-arm64" mkdir "build\stage\windows-arm64" || exit /b 1
set "RC_VER_FLAGS="
if defined BEYONDBRIDGE_VER_MAJOR set "RC_VER_FLAGS=/dBEYONDBRIDGE_VER_MAJOR=%BEYONDBRIDGE_VER_MAJOR% /dBEYONDBRIDGE_VER_MINOR=%BEYONDBRIDGE_VER_MINOR% /dBEYONDBRIDGE_VER_PATCH=%BEYONDBRIDGE_VER_PATCH% /dBEYONDBRIDGE_VER_BUILD=%BEYONDBRIDGE_VER_BUILD%"
zig rc %RC_VER_FLAGS% /fo build\obj\beyondbridge-viewer\beyondbridge_viewer_arm64.res tools\beyondbridge-viewer\beyondbridge_viewer.rc || exit /b 1
zig c++ -target aarch64-windows-gnu -std=c++20 -O2 -s -DUNICODE -D_UNICODE -DWIN32_LEAN_AND_MEAN -DNOMINMAX ^
  -Wno-nullability-completeness -municode -Wl,--subsystem,windows ^
  tools/beyondbridge-viewer/main.cpp ^
  tools/beyondbridge-viewer/rdp_ax_host.cpp ^
  tools/beyondbridge-viewer/direct_stream_host.cpp ^
  tools/beyondbridge-viewer/mf_video_decoder.cpp ^
  tools/beyondbridge-viewer/stream_renderer.cpp ^
  tools/beyondbridge-viewer/remote_audio_player.cpp ^
  tools/beyondbridge-viewer/hud_overlay.cpp ^
  tools/beyondbridge-viewer/shortcut_interceptor.cpp ^
  build/obj/beyondbridge-viewer/beyondbridge_viewer_arm64.res ^
  -o build\stage\windows-arm64\beyondbridge-viewer.exe ^
  -luser32 -ladvapi32 -lgdi32 -ld2d1 -ldwrite -lwindowscodecs -liphlpapi -lole32 -loleaut32 -luuid -limm32 -lws2_32 -lshell32 -ld3d11 -ldxgi -lmfplat -lmfuuid -lmf -lmmdevapi || exit /b 1
echo Built build\stage\windows-arm64\beyondbridge-viewer.exe
exit /b 0
