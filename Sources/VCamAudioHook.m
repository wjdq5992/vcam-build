//
//  VCamAudioHook.m —— 代理包装 AVCaptureAudioDataOutput 回调，注入替代音频
//  对齐原版：VCamAudioDelegateProxy / VCamDYCJAudioPath / material replaces mic
//

#import "VCamAudioHook.h"
#import "VCamAudioStore.h"
#import "VCamStreamConfig.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

#pragma mark - 音频代理转发对象

@interface VCamAudioDelegateProxy : NSObject <AVCaptureAudioDataOutputSampleBufferDelegate>
@property (nonatomic, weak) id originalDelegate;
@end

@implementation VCamAudioDelegateProxy

- (BOOL)respondsToSelector:(SEL)aSelector {
    if (aSelector == @selector(captureOutput:didOutputSampleBuffer:fromConnection:)) return YES;
    return [self.originalDelegate respondsToSelector:aSelector] || [super respondsToSelector:aSelector];
}

- (id)forwardingTargetForSelector:(SEL)aSelector {
    if (aSelector == @selector(captureOutput:didOutputSampleBuffer:fromConnection:)) return nil;
    return self.originalDelegate;
}

- (void)captureOutput:(AVCaptureOutput *)output
didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer
       fromConnection:(AVCaptureConnection *)connection {
    VCamStreamConfig *cfg = [VCamStreamConfig shared];
    VCamAudioStore *store = [VCamAudioStore shared];

    // 有替代音频且未静音：用替代帧；否则透传麦克风原声
    CMSampleBufferRef use = sampleBuffer;
    CMSampleBufferRef material = NULL;
    if (cfg.enabled && !cfg.muted && [store hasAudio]) {
        material = [store copyNextSampleBuffer];
        if (material) use = material;
    }

    id orig = self.originalDelegate;
    if ([orig respondsToSelector:_cmd]) {
        ((void (*)(id, SEL, id, CMSampleBufferRef, id))objc_msgSend)(
            orig, _cmd, output, use, connection);
    }
    if (material) CFRelease(material);
}

@end

#pragma mark - Hook 安装

@implementation VCamAudioHook

+ (void)install {
    Class cls = [AVCaptureAudioDataOutput class];
    SEL origSel = @selector(setSampleBufferDelegate:queue:);
    Method orig = class_getInstanceMethod(cls, origSel);
    if (!orig) { NSLog(@"[VCAM][HOOK] audio method not found"); return; }

    void (*origImp)(id, SEL, id, dispatch_queue_t) =
        (void *)method_getImplementation(orig);

    IMP swizzled = imp_implementationWithBlock(^(AVCaptureAudioDataOutput *self,
                                                   id delegate, dispatch_queue_t queue) {
        if (delegate &&
            ![delegate isKindOfClass:[VCamAudioDelegateProxy class]] &&
            ![NSStringFromClass([delegate class]) hasPrefix:@"VCam"]) {
            VCamAudioDelegateProxy *proxy = [[VCamAudioDelegateProxy alloc] init];
            proxy.originalDelegate = delegate;
            objc_setAssociatedObject(delegate, _cmd, proxy,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSLog(@"[VcamTang][AudioHook] audio delegate wrapped");
            origImp(self, origSel, proxy, queue);
        } else {
            origImp(self, origSel, delegate, queue);
        }
    });
    method_setImplementation(orig, swizzled);
    NSLog(@"[VcamTang][AudioHook] installed");
}

@end
