#include "CMultitouch.h"

#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <math.h>
#include <string.h>

// ---- Private MultitouchSupport ABI (reverse engineered; stable since ~10.6, still valid on macOS 26) ----------

typedef void *MTDeviceRef;
typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint position, velocity; } MTVector;

enum {
    MTTouchStateNotTracking = 0,
    MTTouchStateStartInRange = 1,
    MTTouchStateHoverInRange = 2,
    MTTouchStateMakeTouch = 3,
    MTTouchStateTouching = 4,
    MTTouchStateBreakTouch = 5,
    MTTouchStateLingerInRange = 6,
    MTTouchStateOutOfRange = 7,
};

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;      // path index, stable while the finger stays down
    int32_t state;           // MTTouchState*
    int32_t fingerID;
    int32_t handID;
    MTVector normalized;     // position 0...1, y up (0 = edge nearest the user)
    float zTotal;
    int32_t field9;
    float angle;
    float majorAxis;
    float minorAxis;
    MTVector absolute;       // mm
    int32_t field14;
    int32_t field15;
    float zDensity;
} MTTouch;

_Static_assert(sizeof(MTTouch) == 96, "MTTouch layout must be 96 bytes");

// numTouches/frame are read as 32-bit ints: correct whether the framework passes int or size_t on arm64/x86_64.
typedef int (*MTContactCallbackFunction)(MTDeviceRef, const MTTouch *, int32_t, double, int32_t);

typedef CFMutableArrayRef (*MTDeviceCreateListFn)(void);
typedef void (*MTRegisterContactFrameCallbackFn)(MTDeviceRef, MTContactCallbackFunction);
typedef void (*MTUnregisterContactFrameCallbackFn)(MTDeviceRef, MTContactCallbackFunction);
typedef int32_t (*MTDeviceStartFn)(MTDeviceRef, int32_t);
typedef int32_t (*MTDeviceStopFn)(MTDeviceRef);
typedef bool (*MTDeviceIsRunningFn)(MTDeviceRef);
typedef bool (*MTDeviceIsBuiltInFn)(MTDeviceRef);
typedef int32_t (*MTDeviceGetSensorSurfaceDimensionsFn)(MTDeviceRef, int32_t *, int32_t *);
typedef int32_t (*MTDeviceGetFamilyIDFn)(MTDeviceRef, int32_t *);
typedef int32_t (*MTDeviceGetDeviceIDFn)(MTDeviceRef, uint64_t *);

static MTDeviceCreateListFn fCreateList;
static MTRegisterContactFrameCallbackFn fRegister;
static MTUnregisterContactFrameCallbackFn fUnregister;
static MTDeviceStartFn fStart;
static MTDeviceStopFn fStop;
static MTDeviceIsRunningFn fIsRunning;                 // optional
static MTDeviceIsBuiltInFn fIsBuiltIn;                 // optional
static MTDeviceGetSensorSurfaceDimensionsFn fDims;     // optional
static MTDeviceGetFamilyIDFn fFamily;                  // optional
static MTDeviceGetDeviceIDFn fDeviceID;                // optional

// ---- Pure tracker -------------------------------------------------------------------------------------------

void amt_tracker_reset(AMTTracker *t) {
    memset(t, 0, sizeof(*t));
}

AMTReduced amt_tracker_update(AMTTracker *t, const AMTSample *cur, int32_t count) {
    if (count < 0) count = 0;
    int32_t n = count > AMT_MAX_TOUCHES ? AMT_MAX_TOUCHES : count;
    double sumDX = 0, sumDY = 0;
    int32_t matched = 0;
    for (int32_t i = 0; i < n; i++) {
        for (int32_t j = 0; j < t->prevCount; j++) {
            if (t->prev[j].identifier == cur[i].identifier) {
                sumDX += cur[i].x - t->prev[j].x;
                sumDY += cur[i].y - t->prev[j].y;
                matched++;
                break;
            }
        }
    }
    if (matched > 0) {
        t->accX += sumDX / matched;
        t->accY += sumDY / matched;
    }
    if (n > 0) memcpy(t->prev, cur, sizeof(AMTSample) * (size_t)n);
    t->prevCount = n;
    AMTReduced r = { count, t->accX, t->accY };
    return r;
}

// ---- Device management ---------------------------------------------------------------------------------------

typedef struct {
    MTDeviceRef device;
    AMTDeviceInfo info;
    AMTTracker tracker;
} AMTSlot;

static AMTSlot g_slots[AMT_MAX_DEVICES];
static volatile int32_t g_count;
static CFMutableArrayRef g_list;
static volatile AMTFrameHandler g_handler;
static bool g_started;

static int amt_contact_callback(MTDeviceRef device, const MTTouch *touches, int32_t numTouches, double timestamp, int32_t frame) {
    (void)frame;
    int32_t count = g_count;
    int32_t slot = -1;
    for (int32_t i = 0; i < count; i++) {
        if (g_slots[i].device == device) { slot = i; break; }
    }
    if (slot < 0) return 0;

    AMTSlot *s = &g_slots[slot];
    AMTSample buf[AMT_MAX_TOUCHES];
    int32_t touching = 0, kept = 0;
    for (int32_t i = 0; i < numTouches; i++) {
        const MTTouch *t = &touches[i];
        if (t->state != MTTouchStateMakeTouch && t->state != MTTouchStateTouching) continue;
        touching++;
        if (kept < AMT_MAX_TOUCHES) {
            buf[kept].identifier = t->identifier;
            buf[kept].x = (double)t->normalized.position.x * s->info.widthMM;
            buf[kept].y = (double)t->normalized.position.y * s->info.heightMM;
            kept++;
        }
    }
    AMTReduced r = amt_tracker_update(&s->tracker, buf, kept);
    AMTFrameHandler h = g_handler;
    if (h) h(slot, timestamp, touching, r.x, r.y);
    return 0;
}

const char *amt_load(void) {
    static const char *result = "not loaded";
    static bool attempted = false;
    if (attempted) return result;
    attempted = true;

    void *h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW | RTLD_LOCAL);
    if (!h) return (result = "dlopen(MultitouchSupport.framework) failed");

    fCreateList = (MTDeviceCreateListFn)dlsym(h, "MTDeviceCreateList");
    fRegister = (MTRegisterContactFrameCallbackFn)dlsym(h, "MTRegisterContactFrameCallback");
    fUnregister = (MTUnregisterContactFrameCallbackFn)dlsym(h, "MTUnregisterContactFrameCallback");
    fStart = (MTDeviceStartFn)dlsym(h, "MTDeviceStart");
    fStop = (MTDeviceStopFn)dlsym(h, "MTDeviceStop");
    fIsRunning = (MTDeviceIsRunningFn)dlsym(h, "MTDeviceIsRunning");
    fIsBuiltIn = (MTDeviceIsBuiltInFn)dlsym(h, "MTDeviceIsBuiltIn");
    fDims = (MTDeviceGetSensorSurfaceDimensionsFn)dlsym(h, "MTDeviceGetSensorSurfaceDimensions");
    fFamily = (MTDeviceGetFamilyIDFn)dlsym(h, "MTDeviceGetFamilyID");
    fDeviceID = (MTDeviceGetDeviceIDFn)dlsym(h, "MTDeviceGetDeviceID");

    if (!fCreateList || !fRegister || !fUnregister || !fStart || !fStop)
        return (result = "MultitouchSupport is missing a required symbol (MTDeviceCreateList/MTRegisterContactFrameCallback/MTDeviceStart/...)");
    return (result = NULL);
}

static void fill_info(AMTSlot *s) {
    AMTDeviceInfo *info = &s->info;
    memset(info, 0, sizeof(*info));
    if (fDeviceID) fDeviceID(s->device, &info->deviceID);
    if (fFamily) fFamily(s->device, &info->familyID);
    if (fIsBuiltIn) info->builtIn = fIsBuiltIn(s->device);
    if (fDims) fDims(s->device, &info->rawWidth, &info->rawHeight);
    double w = info->rawWidth / 100.0, hgt = info->rawHeight / 100.0;
    // Plausibility check: trackpads are a few cm to ~20 cm across. Fall back to a typical MacBook trackpad.
    if (!(w >= 30 && w <= 300 && hgt >= 20 && hgt <= 200)) { w = 130; hgt = 80; }
    info->widthMM = w;
    info->heightMM = hgt;
}

static int32_t enumerate(void) {
    g_count = 0;
    if (g_list) { CFRelease(g_list); g_list = NULL; }
    if (amt_load() != NULL) return 0;
    CFMutableArrayRef list = fCreateList();
    if (!list) return 0;
    g_list = list;
    CFIndex n = CFArrayGetCount(list);
    int32_t k = 0;
    for (CFIndex i = 0; i < n && k < AMT_MAX_DEVICES; i++) {
        MTDeviceRef dev = (MTDeviceRef)CFArrayGetValueAtIndex(list, i);
        if (!dev) continue;
        g_slots[k].device = dev;
        fill_info(&g_slots[k]);
        amt_tracker_reset(&g_slots[k].tracker);
        k++;
    }
    return k;
}

void amt_stop(void) {
    if (g_started) {
        int32_t count = g_count;
        for (int32_t i = 0; i < count; i++) {
            fUnregister(g_slots[i].device, amt_contact_callback);
            fStop(g_slots[i].device);
        }
        g_started = false;
    }
    g_handler = NULL;
    g_count = 0;
    if (g_list) { CFRelease(g_list); g_list = NULL; }
}

int32_t amt_start(AMTFrameHandler handler) {
    amt_stop();
    int32_t k = enumerate();
    g_handler = handler;
    g_count = k;
    for (int32_t i = 0; i < k; i++) {
        fRegister(g_slots[i].device, amt_contact_callback);
        fStart(g_slots[i].device, 0);
        g_slots[i].info.running = fIsRunning ? fIsRunning(g_slots[i].device) : true;
    }
    g_started = k > 0;
    return k;
}

int32_t amt_enumerate_only(void) {
    amt_stop();
    int32_t k = enumerate();
    g_count = k;
    return k;
}

int32_t amt_device_count(void) { return g_count; }

bool amt_device_info(int32_t slot, AMTDeviceInfo *out) {
    if (slot < 0 || slot >= g_count || !out) return false;
    *out = g_slots[slot].info;
    return true;
}
