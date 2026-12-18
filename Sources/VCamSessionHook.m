//
//  VCamSessionHook.m —— Hook AVCaptureSession startRunning，扫描拓扑
//  对齐原版日志：capture session topology / preset / outputs
//

#import "VCamSessionHook.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

@implementation VCamSessionHook

+ (void)install {
    Class cls = [AVCaptureSession class];
    SEL sel = @selector(startRunning);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;

    void (*origImp)(id, SEL) = (void *)method_getImplementation(m);
    IMP swizzled = imp_implementationWithBlock(^(AVCaptureSession *self) {
        NSLog(@"[VcamTang][SessionHook] capture session topology");
        NSLog(@"[VCAM][SESSION] preset=%@ outputs=%lu hasVideo=%d",
              self.sessionPreset,
              (unsigned long)self.outputs.count,
              [self.outputs count] > 0);
        for (AVCaptureOutput *out in self.outputs) {
            NSLog(@"[VCAM][SESSION] output=%@", NSStringFromClass([out class]));
        }
        origImp(self, sel);
    });
    method_setImplementation(m, swizzled);
    NSLog(@"[VcamTang][SessionHook] installed");
}

@end
