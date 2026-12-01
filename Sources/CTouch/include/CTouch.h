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

// Device selection. IDs are AudioObjectIDs (UInt32).
// Fills `out` with up to `max` devices that have streams in the given direction and
// returns how many there are. Virtual and aggregate devices are skipped unless
// `include_virtual` is set.
int td_audio_list_devices(bool input, bool include_virtual, uint32_t *out, int max);
uint32_t td_audio_default_device(bool input);
bool td_audio_set_default_device(bool input, uint32_t device);
// Device name (Create rule: the caller releases it), or NULL.
CFStringRef td_audio_copy_device_name(uint32_t device);
// Transport type (kAudioDevicePropertyTransportType, a four-char code), or 0.
uint32_t td_audio_device_transport(uint32_t device);
// Persistent device UID (kAudioDevicePropertyDeviceUID; Create rule), or NULL.
CFStringRef td_audio_copy_device_uid(uint32_t device);
// Virtual main volume of a specific device, in the input or output scope.
bool td_audio_get_device_volume(uint32_t device, bool input, float *volume);
bool td_audio_set_device_volume(uint32_t device, bool input, float volume);
// Mute of a specific device. Get returns false if the device has no mute; set returns
// false if it can't be muted.
bool td_audio_get_device_mute(uint32_t device, bool input, bool *muted);
bool td_audio_set_device_mute(uint32_t device, bool input, bool muted);

#endif
