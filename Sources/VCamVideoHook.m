//
//  VCamVideoHook.m —— Hook AVCaptureVideoDataOutput 回调，用注入帧替换相机帧
//  对齐原版 VCamVideoDelegateProxy / VideoHook / 帧变换（镜像+旋转）
//

#import "VCamVideoHook.h"
#import "VCamFrameStore.h"
#import "VCamStreamConfig.h"
#import "VCamVideoSampleProcessor.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

#pragma mark - 代理转发对象

@interface VCamVideoDelegateProxy : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate>
@property (nonatomic, weak) id originalDelegate;
@end

@implementation VCamVideoDelegateProxy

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
    VCamFrameStore *store = [VCamFrameStore shared];

    if (cfg.enabled && [store hasFrame]) {
        CVPixelBufferRef injected = [store copyLatestPixelBuffer];
        if (injected) {
            // 按配置做镜像/旋转（对齐原版 paintIntoSampleBuffer）
            CVPixelBufferRef final = injected;
            if (cfg.rotation != 0 || cfg.mirrored) {
                CVPixelBufferRef processed =
                    [VCamVideoSampleProcessor processedBufferFrom:injected
                                                  rotationDegrees:cfg.rotation
                                                        mirrored:cfg.mirrored];
                if (processed) {
                    CVPixelBufferRelease(injected);
                    final = processed;
                }
            }

            CMTime pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer);
            CMTime dur = CMSampleBufferGetDuration(sampleBuffer);
            CMSampleBufferRef newBuf = NULL;
            CMFormatDescriptionRef fmt = CMSampleBufferGetFormatDescription(sampleBuffer);
            CMSampleTimingInfo timing = {
                .duration = dur,
                .presentationTimeStamp = pts,
                .decodeTimeStamp = kCMTimeInvalid
            };
            if (fmt && CMSampleBufferCreateForImageBuffer(kCFAllocatorDefault, final, true,
                                     NULL, NULL, (CMVideoFormatDescriptionRef)fmt,
                                     &timing, &newBuf) == noErr) {
                id orig = self.originalDelegate;
                if ([orig respondsToSelector:_cmd]) {
                    ((void (*)(id, SEL, id, CMSampleBufferRef, id))objc_msgSend)(
                        orig, _cmd, output, newBuf, connection);
                }
                CFRelease(newBuf);
            }
            CVPixelBufferRelease(final);
            return;
        }
    }

    // 未启用/无帧：透传原始帧
    id orig = self.originalDelegate;
    if ([orig respondsToSelector:_cmd]) {
        ((void (*)(id, SEL, id, CMSampleBufferRef, id))objc_msgSend)(
            orig, _cmd, output, sampleBuffer, connection);
    }
}

@end

#pragma mark - Hook 安装

@implementation VCamVideoHook

+ (void)install {
    Class cls = [AVCaptureVideoDataOutput class];
    SEL origSel = @selector(setSampleBufferDelegate:queue:);
    Method orig = class_getInstanceMethod(cls, origSel);
    if (!orig) { NSLog(@"[VCAM][HOOK] video method not found"); return; }

    void (*origImp)(id, SEL, id, dispatch_queue_t) =
        (void *)method_getImplementation(orig);

    IMP swizzled = imp_implementationWithBlock(^(AVCaptureVideoDataOutput *self,
                                                   id delegate, dispatch_queue_t queue) {
        if (delegate &&
            ![delegate isKindOfClass:[VCamVideoDelegateProxy class]] &&
            ![NSStringFromClass([delegate class]) hasPrefix:@"VCam"]) {
            VCamVideoDelegateProxy *proxy = [[VCamVideoDelegateProxy alloc] init];
            proxy.originalDelegate = delegate;
            objc_setAssociatedObject(delegate, _cmd, proxy,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSLog(@"[VcamTang][VideoHook] video delegate wrapped");
            origImp(self, origSel, proxy, queue);
        } else {
            origImp(self, origSel, delegate, queue);
        }
    });
    method_setImplementation(orig, swizzled);
    NSLog(@"[VcamTang][VideoHook] installed");
}

@end
