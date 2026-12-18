//
//  VCamFloatingPanel.h —— 悬浮控制面板（对齐原版 VCamFloatingPanel）
//  功能按钮：注入开关 / 镜像 / 旋转 / 静音 / 源切换 / 本地路径；无卡密入口
//

#import <Foundation/Foundation.h>

@interface VCamFloatingPanel : NSObject
+ (instancetype)shared;
- (void)show;
- (void)hide;
- (BOOL)isVisible;
@end
