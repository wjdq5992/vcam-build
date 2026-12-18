//
//  VCamPreviewHijack.m —— 检测预览 layer，用注入帧刷新显示
//  对齐原版：collectPreviewLayers / detectPreviewTick / clearAllOverlays
//

#import "VCamPreviewHijack.h"
#import "VCamFrameStore.h"
#import "VCamStreamConfig.h"
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

@implementation VCamPreviewHijack {
    CADisplayLink *_tick;
    NSMutableArray<AVCaptureVideoPreviewLayer *> *_layers;
}

+ (instancetype)shared {
    static VCamPreviewHijack *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) _layers = [NSMutableArray array];
    return self;
}

- (void)start {
    if (_tick) return;
    _tick = [CADisplayLink displayLinkWithTarget:self selector:@selector(detectPreviewTick)];
    [_tick addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    NSLog(@"[VCAM][PREVIEW] detect preview started");
}

- (void)stop {
    if (_tick) { [_tick invalidate]; _tick = nil; }
}

// 遍历 keyWindow 视图树找 AVCaptureVideoPreviewLayer
- (void)collectPreviewLayers:(UIView *)view into:(NSMutableArray *)out {
    for (UIView *sub in view.subviews) {
        if ([sub.layer isKindOfClass:[AVCaptureVideoPreviewLayer class]]) {
            [out addObject:(AVCaptureVideoPreviewLayer *)sub.layer];
        }
        [self collectPreviewLayers:sub into:out];
    }
}

- (void)detectPreviewTick {
    VCamStreamConfig *cfg = [VCamStreamConfig shared];
    if (!cfg.enabled) return;

    UIWindow *key = [UIApplication sharedApplication].keyWindow;
    if (!key) return;

    // 周期性重新收集（抖音可能重建预览层）
    if (_layers.count == 0) {
        NSMutableArray *found = [NSMutableArray array];
        [self collectPreviewLayers:key into:found];
        _layers = found;
        if (found.count) NSLog(@"[VCAM][PREVIEW] found %lu preview layers",
                               (unsigned long)found.count);
    }

    CVPixelBufferRef pb = [[VCamFrameStore shared] copyLatestPixelBuffer];
    if (!pb) return;

    // 用注入帧生成 CGImage 覆盖到预览 layer 的 contents
    CIImage *ci = [CIImage imageWithCVPixelBuffer:pb];
    CIContext *ctx = [CIContext contextWithOptions:nil];
    CGImageRef cg = [ctx createCGImage:ci
                              fromRect:CGRectMake(0, 0,
                                      CVPixelBufferGetWidth(pb),
                                      CVPixelBufferGetHeight(pb))];
    CVPixelBufferRelease(pb);
    if (!cg) return;

    for (AVCaptureVideoPreviewLayer *layer in _layers) {
        layer.contents = (__bridge id)cg;
    }
    CGImageRelease(cg);
}

- (void)clearAllOverlays {
    [_layers removeAllObjects];
}

@end
