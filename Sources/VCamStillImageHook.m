//
//  VCamStillImageHook.m —— Hook 拍照 JPEG 生成，用当前注入帧出图
//  对齐原版 VCamStillImageHook / jpegStillImageNSDataRepresentation
//

#import "VCamStillImageHook.h"
#import "VCamFrameStore.h"
#import "VCamStreamConfig.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>
#import <MobileCoreServices/MobileCoreServices.h>
#import <objc/runtime.h>
#import <objc/message.h>

// CVPixelBuffer -> JPEG NSData（纯 C 函数，避免 block 内 self 类型问题）
static NSData *VCAMJPEGFromPixelBuffer(CVPixelBufferRef pb) {
    if (!pb) return nil;
    CIImage *ci = [CIImage imageWithCVPixelBuffer:pb];
    if (!ci) return nil;
    CIContext *ctx = [CIContext contextWithOptions:nil];
    CGImageRef cg = [ctx createCGImage:ci
                              fromRect:CGRectMake(0, 0,
                                                  CVPixelBufferGetWidth(pb),
                                                  CVPixelBufferGetHeight(pb))];
    if (!cg) return nil;
    NSMutableData *mData = [NSMutableData data];
    CGImageDestinationRef dest = CGImageDestinationCreateWithData(
        (__bridge CFMutableDataRef)mData, kUTTypeJPEG, 1, NULL);
    if (dest) {
        NSDictionary *props = @{(__bridge id)kCGImagePropertyJPEGQuality: @(0.95f)};
        CGImageDestinationAddImage(dest, cg, (__bridge CFDictionaryRef)props);
        CGImageDestinationFinalize(dest);
        CFRelease(dest);
    }
    CGImageRelease(cg);
    return mData;
}

@implementation VCamStillImageHook

+ (void)install {
    Class cls = [AVCaptureStillImageOutput class];
    SEL sel = @selector(jpegStillImageNSDataRepresentation:);
    Method m = class_getClassMethod(cls, sel);
    if (!m) { NSLog(@"[VcamTang][StillImageHook] method not found"); return; }

    NSData * (*origImp)(id, SEL, CMSampleBufferRef) =
        (NSData * (*)(id, SEL, CMSampleBufferRef))method_getImplementation(m);

    IMP swizzled = imp_implementationWithBlock(^NSData *(id selfClass, CMSampleBufferRef sbuf) {
        VCamStreamConfig *cfg = [VCamStreamConfig shared];
        VCamFrameStore *store = [VCamFrameStore shared];
        if (cfg.enabled && [store hasFrame]) {
            CVPixelBufferRef pb = [store copyLatestPixelBuffer];
            if (pb) {
                NSData *jpeg = VCAMJPEGFromPixelBuffer(pb);
                CVPixelBufferRelease(pb);
                if (jpeg) {
                    NSLog(@"[VcamTang][StillImageHook] 已用注入帧出图");
                    return jpeg;
                }
            }
        }
        return origImp(selfClass, sel, sbuf);
    });
    method_setImplementation(m, swizzled);
    NSLog(@"[VcamTang][StillImageHook] installed");
}

@end
