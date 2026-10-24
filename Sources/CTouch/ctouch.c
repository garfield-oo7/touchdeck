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

bool td_audio_get_volume(bool input, float *volume) {
    AudioDeviceID dev = default_device(input);
    if (dev == kAudioObjectUnknown) return false;
    AudioObjectPropertyAddress v = {kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput,
        kAudioObjectPropertyElementMain};
    Float32 vol = 0;
    UInt32 sz = sizeof(vol);
    if (AudioObjectGetPropertyData(dev, &v, 0, NULL, &sz, &vol) != noErr) return false;
    *volume = vol;
    return true;
}

bool td_audio_set_volume(bool input, float volume) {
    AudioDeviceID dev = default_device(input);
    if (dev == kAudioObjectUnknown) return false;
    AudioObjectPropertyScope scope = input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput;
    AudioObjectPropertyAddress v = {kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope,
        kAudioObjectPropertyElementMain};
    Float32 vol = volume;
    if (AudioObjectSetPropertyData(dev, &v, 0, NULL, sizeof(vol), &vol) != noErr) return false;
    // Raising output volume should also unmute, like the volume keys do.
    if (!input && volume > 0) {
        AudioObjectPropertyAddress m = {kAudioDevicePropertyMute, scope, kAudioObjectPropertyElementMain};
        UInt32 mute = 0;
        Boolean settable = false;
        if (AudioObjectHasProperty(dev, &m) && AudioObjectIsPropertySettable(dev, &m, &settable) == noErr && settable)
            AudioObjectSetPropertyData(dev, &m, 0, NULL, sizeof(mute), &mute);
    }
    return true;
}
