#include "CTouch.h"
#include <CoreAudio/CoreAudio.h>
#include <AudioToolbox/AudioServices.h>

_Static_assert(sizeof(MTFinger) == 96, "MTFinger layout changed");

static AudioDeviceID default_device(bool input) {
    AudioObjectPropertyAddress a = {
        input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    AudioDeviceID dev = kAudioObjectUnknown;
    UInt32 sz = sizeof(dev);
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, &sz, &dev) != noErr)
        return kAudioObjectUnknown;
    return dev;
}

uint32_t td_audio_default_device(bool input) {
    return default_device(input);
}

bool td_audio_set_default_device(bool input, uint32_t device) {
    AudioObjectPropertyAddress a = {
        input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    AudioDeviceID dev = device;
    return AudioObjectSetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, sizeof(dev), &dev) == noErr;
}

CFStringRef td_audio_copy_device_name(uint32_t device) {
    AudioObjectPropertyAddress a = {kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain};
    CFStringRef name = NULL;
    UInt32 sz = sizeof(name);
    if (AudioObjectGetPropertyData(device, &a, 0, NULL, &sz, &name) != noErr) return NULL;
    return name;
}

static bool has_streams(AudioDeviceID dev, bool input) {
    AudioObjectPropertyAddress a = {kAudioDevicePropertyStreams,
        input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput,
        kAudioObjectPropertyElementMain};
    UInt32 sz = 0;
    return AudioObjectGetPropertyDataSize(dev, &a, 0, NULL, &sz) == noErr && sz > 0;
}

uint32_t td_audio_device_transport(uint32_t device) {
    AudioObjectPropertyAddress a = {kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain};
    UInt32 transport = 0, sz = sizeof(transport);
    if (AudioObjectGetPropertyData(device, &a, 0, NULL, &sz, &transport) != noErr) return 0;
    return transport;
}

static bool is_virtual(AudioDeviceID dev) {
    UInt32 transport = td_audio_device_transport(dev);
    return transport == kAudioDeviceTransportTypeVirtual || transport == kAudioDeviceTransportTypeAggregate;
}

int td_audio_list_devices(bool input, bool include_virtual, uint32_t *out, int max) {
    AudioObjectPropertyAddress a = {kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain};
    UInt32 sz = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &a, 0, NULL, &sz) != noErr) return 0;
    int n = (int)(sz / sizeof(AudioDeviceID));
    AudioDeviceID all[n > 0 ? n : 1];
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, &sz, all) != noErr) return 0;
    n = (int)(sz / sizeof(AudioDeviceID));
    int count = 0;
    for (int i = 0; i < n; i++) {
        if (!has_streams(all[i], input)) continue;
        if (!include_virtual && is_virtual(all[i])) continue;
        if (count < max) out[count] = all[i];
        count++;
    }
    return count;
}

CFStringRef td_audio_copy_device_uid(uint32_t device) {
    AudioObjectPropertyAddress a = {kAudioDevicePropertyDeviceUID, kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain};
    CFStringRef uid = NULL;
    UInt32 sz = sizeof(uid);
    if (AudioObjectGetPropertyData(device, &a, 0, NULL, &sz, &uid) != noErr) return NULL;
    return uid;
}

bool td_audio_get_device_volume(uint32_t device, bool input, float *volume) {
    if (device == kAudioObjectUnknown) return false;
    AudioObjectPropertyAddress v = {kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput,
        kAudioObjectPropertyElementMain};
    Float32 vol = 0;
    UInt32 sz = sizeof(vol);
    if (AudioObjectGetPropertyData(device, &v, 0, NULL, &sz, &vol) != noErr) return false;
    *volume = vol;
    return true;
}

bool td_audio_set_device_volume(uint32_t device, bool input, float volume) {
    if (device == kAudioObjectUnknown) return false;
    AudioObjectPropertyScope scope = input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput;
    AudioObjectPropertyAddress v = {kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope,
        kAudioObjectPropertyElementMain};
    Float32 vol = volume;
    if (AudioObjectSetPropertyData(device, &v, 0, NULL, sizeof(vol), &vol) != noErr) return false;
    // Raising output volume should also unmute, like the volume keys do.
    if (!input && volume > 0) td_audio_set_device_mute(device, false, false);
    return true;
}

bool td_audio_get_device_mute(uint32_t device, bool input, bool *muted) {
    if (device == kAudioObjectUnknown) return false;
    AudioObjectPropertyAddress m = {kAudioDevicePropertyMute,
        input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput, kAudioObjectPropertyElementMain};
    if (!AudioObjectHasProperty(device, &m)) return false;
    UInt32 v = 0;
    UInt32 sz = sizeof(v);
    if (AudioObjectGetPropertyData(device, &m, 0, NULL, &sz, &v) != noErr) return false;
    *muted = v != 0;
    return true;
}

bool td_audio_set_device_mute(uint32_t device, bool input, bool muted) {
    if (device == kAudioObjectUnknown) return false;
    AudioObjectPropertyAddress m = {kAudioDevicePropertyMute,
        input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput, kAudioObjectPropertyElementMain};
    Boolean settable = false;
    if (!AudioObjectHasProperty(device, &m) || AudioObjectIsPropertySettable(device, &m, &settable) != noErr || !settable)
        return false;
    UInt32 v = muted ? 1 : 0;
    return AudioObjectSetPropertyData(device, &m, 0, NULL, sizeof(v), &v) == noErr;
}

bool td_audio_get_volume(bool input, float *volume) {
    return td_audio_get_device_volume(default_device(input), input, volume);
}

bool td_audio_set_volume(bool input, float volume) {
    return td_audio_set_device_volume(default_device(input), input, volume);
}
