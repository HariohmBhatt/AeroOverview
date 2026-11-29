// CMultitouch — tiny C shim over the private MultitouchSupport.framework.
//
// MultitouchSupport is loaded at runtime with dlopen/dlsym (it is a private framework, so we never link it).
// The per-frame contact callback runs on a MultitouchSupport-owned thread at ~90–125 Hz while fingers touch the
// surface. It reduces each frame to a fixed-size summary (touching-finger count + an integrated "average finger
// travel" position in millimetres) without allocating, and hands that to a single C function pointer.
//
// Coordinate convention (MultitouchSupport normalized coordinates): x grows to the right, y grows UPWARD —
// 0 is the edge nearest the user, 1 the far edge. A swipe "up" (fingers moving away from you) therefore increases y.
#pragma once

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define AMT_MAX_DEVICES 8
#define AMT_MAX_TOUCHES 16

/// One touching finger, position in millimetres on the sensor surface (y up).
typedef struct {
    int32_t identifier;
    double x;
    double y;
} AMTSample;

/// Per-device finger tracker: integrates the mean per-frame displacement of fingers that are present in two
/// consecutive frames, so the output position is continuous even when fingers land/lift at different times
/// (a plain centroid would jump whenever the finger set changes).
typedef struct {
    int32_t prevCount;
    AMTSample prev[AMT_MAX_TOUCHES];
    double accX;
    double accY;
} AMTTracker;

typedef struct {
    int32_t touching;
    double x;
    double y;
} AMTReduced;

void amt_tracker_reset(AMTTracker *tracker);
/// Pure function (no globals): feed the touching fingers of one frame, get count + integrated position.
AMTReduced amt_tracker_update(AMTTracker *tracker, const AMTSample *touching, int32_t count);

/// Called on the MultitouchSupport thread for every frame of every started device.
/// `slot` is the device index from the last amt_start(); `timestamp` is in seconds (monotonic).
typedef void (*AMTFrameHandler)(int32_t slot, double timestamp, int32_t touching, double x, double y);

typedef struct {
    uint64_t deviceID;
    int32_t familyID;
    int32_t rawWidth;    // as reported by MTDeviceGetSensorSurfaceDimensions (1/100 mm)
    int32_t rawHeight;
    double widthMM;      // what we use (falls back to a typical trackpad size if the report is implausible)
    double heightMM;
    bool builtIn;
    bool running;
} AMTDeviceInfo;

/// dlopen MultitouchSupport and resolve symbols. Returns NULL on success or a static error string.
const char *amt_load(void);
/// Stop any previously started devices, enumerate all multitouch devices, register the frame callback and start
/// them. Returns the number of devices started (may be 0). Call from one thread only (the main thread).
int32_t amt_start(AMTFrameHandler handler);
/// Unregister and stop all devices. Safe to call repeatedly.
void amt_stop(void);
/// Number of devices from the last enumeration (amt_start or amt_enumerate_only).
int32_t amt_device_count(void);
/// Enumerate devices without starting them (for --list). Returns count.
int32_t amt_enumerate_only(void);
bool amt_device_info(int32_t slot, AMTDeviceInfo *out);

#ifdef __cplusplus
}
#endif
