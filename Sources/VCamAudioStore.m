//
//  VCamAudioStore.m —— 音频环形缓存
//

#import "VCamAudioStore.h"

@interface VCamAudioStore ()
@property (nonatomic, strong) NSMutableArray<id> *ring; // 存桥接后的 CMSampleBufferRef 与 NSNull 占位
@property (nonatomic, assign) NSUInteger head;
@property (nonatomic, assign) NSUInteger capacity;
@end

@implementation VCamAudioStore {
    NSLock *_lock;
}

static const NSUInteger kAudioRingCapacity = 128;  // 约 3 秒 @43fps

+ (instancetype)shared {
    static VCamAudioStore *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _capacity = kAudioRingCapacity;
        _ring = [NSMutableArray arrayWithCapacity:_capacity];
        for (NSUInteger i = 0; i < _capacity; i++) [_ring addObject:[NSNull null]];
        _head = 0;
        _lock = [[NSLock alloc] init];
    }
    return self;
}

- (void)pushSampleBuffer:(CMSampleBufferRef)sbuf {
    if (!sbuf) return;
    CFRetain(sbuf);
    [_lock lock];
    id old = _ring[_head];
    if ([old isKindOfClass:[NSNull class]] == NO) {
        CMSampleBufferRef oldBuf = (__bridge CMSampleBufferRef)old;
        CFRelease(oldBuf);
    }
    _ring[_head] = (__bridge id)sbuf;
    _head = (_head + 1) % _capacity;
    [_lock unlock];
}

- (CMSampleBufferRef)copyNextSampleBuffer {
    [_lock lock];
    for (NSUInteger k = 0; k < _capacity; k++) {
        NSUInteger idx = (_head + k) % _capacity;
        id obj = _ring[idx];
        if ([obj isKindOfClass:[NSNull class]] == NO) {
            CMSampleBufferRef buf = (__bridge CMSampleBufferRef)obj;
            _ring[idx] = [NSNull null];   // 消费掉（取出即清空）
            CFRetain(buf);
            [_lock unlock];
            return buf;
        }
    }
    [_lock unlock];
    return NULL;
}

- (BOOL)hasAudio {
    [_lock lock];
    BOOL has = NO;
    for (id obj in _ring) {
        if ([obj isKindOfClass:[NSNull class]] == NO) { has = YES; break; }
    }
    [_lock unlock];
    return has;
}

- (NSUInteger)bufferedFrames {
    [_lock lock];
    NSUInteger n = 0;
    for (id obj in _ring) if ([obj isKindOfClass:[NSNull class]] == NO) n++;
    [_lock unlock];
    return n;
}

- (void)reset {
    [_lock lock];
    for (NSUInteger i = 0; i < _capacity; i++) {
        id obj = _ring[i];
        if ([obj isKindOfClass:[NSNull class]] == NO) {
            CFRelease((__bridge CMSampleBufferRef)obj);
            _ring[i] = [NSNull null];
        }
    }
    [_lock unlock];
}

- (void)dealloc {
    [self reset];
}

@end
