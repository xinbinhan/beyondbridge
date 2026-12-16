#ifndef BEYONDBRIDGE_FILE_ICONS_DARWIN_H
#define BEYONDBRIDGE_FILE_ICONS_DARWIN_H

#include <stdint.h>

int beyondbridgeExtractMacFileIconPNG(
    const char *path,
    const char *ext,
    int isDir,
    int isDrive,
    int isLocal,
    int sizePx,
    uint8_t **outBuf,
    int *outLen
);

#endif
