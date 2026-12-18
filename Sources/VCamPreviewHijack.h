//
//  VCamPreviewHijack.h —— 预览层劫持（对齐原版 VCamPreviewHijack）
//  检测抖音预览 layer，把注入帧画上去（预览与推流分离）
//

#import <Foundation/Foundation.h>

@interface VCamPreviewHijack : NSObject
+ (instancetype)shared;
- (void)start;
- (void)stop;
@end
