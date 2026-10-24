#ifndef CTOUCH_H
#define CTOUCH_H

#include <stdbool.h>
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>

// ---- MultitouchSupport.framework (private) ----
// Layout verified by probes/mt.c on macOS 27 arm64: sizeof(MTFinger) == 96.

typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint pos, vel; } MTReadout;

typedef struct {
    int frame;
    double timestamp;
    int identifier;
    int state;          // 1 start, 2 hover, 3 make touch, 4 touching, 5 break, 6 linger, 7 out
    int foo3, foo4;
    MTReadout normalized; // 0..1, y = 0 at the bottom edge
    float size;
    int zero1;
    float angle, majorAxis, minorAxis;
    MTReadout mm;
    int zero2[2];
    float unk2;
} MTFinger;

typedef void *MTDeviceRef;
typedef int (*MTContactCallbackFunction)(MTDeviceRef device, MTFinger *fingers, int count, double timestamp, int frame);

CFMutableArrayRef MTDeviceCreateList(void);
void MTRegisterContactFrameCallback(MTDeviceRef device, MTContactCallbackFunction callback);
void MTUnregisterContactFrameCallback(MTDeviceRef device, MTContactCallbackFunction callback);
void MTDeviceStart(MTDeviceRef device, int mode);
void MTDeviceStop(MTDeviceRef device);

// ---- DisplayServices.framework (private) ----
int DisplayServicesGetBrightness(CGDirectDisplayID display, float *brightness);
int DisplayServicesSetBrightness(CGDirectDisplayID display, float brightness);

// ---- CoreAudio helpers (implemented in ctouch.c) ----
// Default output device (output scope) or default input device (input scope).
// Return true on success.
bool td_audio_get_volume(bool input, float *volume);
bool td_audio_set_volume(bool input, float volume);

#endif
