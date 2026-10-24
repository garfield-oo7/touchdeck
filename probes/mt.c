#include <stdio.h>
#include <unistd.h>
#include <CoreFoundation/CoreFoundation.h>
typedef struct { float x, y; } mtPoint;
typedef struct { mtPoint pos, vel; } mtReadout;
typedef struct {
  int frame; double timestamp; int identifier, state, foo3, foo4;
  mtReadout normalized; float size; int zero1;
  float angle, majorAxis, minorAxis; mtReadout mm; int zero2[2]; float unk2;
} Finger;
typedef void* MTDeviceRef;
typedef int (*MTContactCallbackFunction)(MTDeviceRef, Finger*, int, double, int);
CFMutableArrayRef MTDeviceCreateList(void);
void MTRegisterContactFrameCallback(MTDeviceRef, MTContactCallbackFunction);
void MTDeviceStart(MTDeviceRef, int);
int cb(MTDeviceRef d, Finger *f, int n, double ts, int fr) {
  for (int i=0;i<n;i++) printf("id=%d state=%d x=%.3f y=%.3f size=%.2f\n", f[i].identifier, f[i].state, f[i].normalized.pos.x, f[i].normalized.pos.y, f[i].size);
  fflush(stdout); return 0;
}
int main(){ CFArrayRef l = MTDeviceCreateList(); long c = CFArrayGetCount(l); printf("devices=%ld sizeof(Finger)=%zu\n", c, sizeof(Finger));
  for(long i=0;i<c;i++){ MTDeviceRef d=(MTDeviceRef)CFArrayGetValueAtIndex(l,i); MTRegisterContactFrameCallback(d,cb); MTDeviceStart(d,0);} 
  CFRunLoopRunInMode(kCFRunLoopDefaultMode, 6, false); return 0; }
