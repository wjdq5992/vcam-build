//
//  VCamFrameStore.m —— 单缓冲最新帧缓存
//

#import "VCamFrameStore.h"
#import <os/lock.h>

@implementation VCamFrameStore {
    CVPixelBufferRef _latest;
    uint64_t _pts;
    uint64_t _count;
    os_unfair_lock _lock;
}

+ (instancetype)shared {
    static VCamFrameStore *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _lock = OS_UNFAIR_LOCK_INIT;
        _latest = NULL;
    }
    return self;
}

- (void)pushPixelBuffer:(CVPixelBufferRef)pb pts:(uint64_t)pts {
    if (!pb) return;
    CVPixelBufferRetain(pb);
    os_unfair_lock_lock(&_lock);
    CVPixelBufferRef old = _latest;
    _latest = pb;
    _pts = pts;
    _count++;
    os_unfair_lock_unlock(&_lock);
    if (old) CVPixelBufferRelease(old);
}

- (CVPixelBufferRef)copyLatestPixelBuffer {
    os_unfair_lock_lock(&_lock);
    CVPixelBufferRef pb = _latest;
    if (pb) CVPixelBufferRetain(pb);
    os_unfair_lock_unlock(&_lock);
    return pb;
}

- (uint64_t)latestPTS {
    os_unfair_lock_lock(&_lock);
    uint64_t p = _pts;
    os_unfair_lock_unlock(&_lock);
    return p;
}

- (uint64_t)frameCount {
    os_unfair_lock_lock(&_lock);
    uint64_t c = _count;
    os_unfair_lock_unlock(&_lock);
    return c;
}

- (BOOL)hasFrame {
    os_unfair_lock_lock(&_lock);
    BOOL has = (_latest != NULL);
    os_unfair_lock_unlock(&_lock);
    return has;
}

- (void)dealloc {
    if (_latest) CVPixelBufferRelease(_latest);
}

@end
