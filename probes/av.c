#include <stdio.h>
#include <CoreGraphics/CoreGraphics.h>
#include <CoreAudio/CoreAudio.h>
#include <AudioToolbox/AudioServices.h>
int DisplayServicesGetBrightness(CGDirectDisplayID, float*);
int DisplayServicesSetBrightness(CGDirectDisplayID, float);
static float getVol(AudioObjectPropertySelector devSel, AudioObjectPropertyScope scope, int *ok){
  AudioObjectPropertyAddress a={devSel,kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
  AudioDeviceID dev; UInt32 sz=sizeof(dev); AudioObjectGetPropertyData(kAudioObjectSystemObject,&a,0,NULL,&sz,&dev);
  AudioObjectPropertyAddress v={kAudioHardwareServiceDeviceProperty_VirtualMainVolume,scope,kAudioObjectPropertyElementMain};
  Float32 vol=-1; sz=sizeof(vol); *ok=AudioObjectGetPropertyData(dev,&v,0,NULL,&sz,&vol);
  if(*ok==0){ Boolean s=0; AudioObjectIsPropertySettable(dev,&v,&s); printf(" settable=%d",s); *ok = AudioObjectSetPropertyData(dev,&v,0,NULL,sizeof(vol),&vol);} return vol; }
int main(){ float b=-1; int r=DisplayServicesGetBrightness(CGMainDisplayID(),&b); printf("brightness r=%d b=%.3f\n",r,b);
  if(r==0) printf("set r=%d\n",DisplayServicesSetBrightness(CGMainDisplayID(),b));
  int ok; float v=getVol(kAudioHardwarePropertyDefaultOutputDevice,kAudioDevicePropertyScopeOutput,&ok); printf(" out vol=%.3f setr=%d\n",v,ok);
  v=getVol(kAudioHardwarePropertyDefaultInputDevice,kAudioDevicePropertyScopeInput,&ok); printf(" mic vol=%.3f setr=%d\n",v,ok); }
