//
//  VCamSessionHook.h —— 捕获会话 Hook（对齐原版 VCamSessionHook）
//  Hook AVCaptureSession 启动，扫描 output 拓扑并包装代理
//

#import <Foundation/Foundation.h>

@interface VCamSessionHook : NSObject
+ (void)install;
@end
