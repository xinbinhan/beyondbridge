//go:build darwin

#ifndef BEYONDBRIDGE_TRAY_BRIDGE_DARWIN_H
#define BEYONDBRIDGE_TRAY_BRIDGE_DARWIN_H

#include <stdbool.h>
#include <stddef.h>

enum {
    BEYONDBRIDGE_TRAY_ACT_OPEN = 1,
    BEYONDBRIDGE_TRAY_ACT_HIDE = 2,
    BEYONDBRIDGE_TRAY_ACT_CLOSE_TO_TRAY = 3,
    BEYONDBRIDGE_TRAY_ACT_START_SERVICE = 4,
    BEYONDBRIDGE_TRAY_ACT_STOP_SERVICE = 5,
    BEYONDBRIDGE_TRAY_ACT_RESTART_HOST = 6,
    BEYONDBRIDGE_TRAY_ACT_CONFIG_SERVICE = 7,
    BEYONDBRIDGE_TRAY_ACT_TOGGLE_DESKTOP_AUTOSTART = 8,
    BEYONDBRIDGE_TRAY_ACT_TOGGLE_SERVICE_AUTOSTART = 9,
    BEYONDBRIDGE_TRAY_ACT_OPEN_LOGS = 10,
    BEYONDBRIDGE_TRAY_ACT_QUIT = 11,
    BEYONDBRIDGE_TRAY_ACT_QUIT_ALL = 12,
    BEYONDBRIDGE_TRAY_ACT_FOCUS_VIEWER = 13
};

typedef struct {
    bool online;
    bool serviceInstalled;
    bool serviceRunning;
    bool hostRunning;
    bool remoteControlled;
    bool activeViewer;
    bool windowVisible;
    bool desktopAutostart;
    bool serviceAutostart;
    const char *statusLabel;
    const char *tooltip;
} BeyondBridgeDarwinTrayState;

void beyondbridgeDarwinTrayInit(const void *icon1xPNG, size_t icon1xLen, const void *icon2xPNG, size_t icon2xLen);
void beyondbridgeDarwinTrayUpdateState(BeyondBridgeDarwinTrayState st);
void beyondbridgeDarwinTrayClose(void);
void beyondbridgeDarwinHideToTray(void);
void beyondbridgeDarwinShowMainWindow(void);
void beyondbridgeDarwinInitWindowVisibility(bool startMinimized);

#endif
