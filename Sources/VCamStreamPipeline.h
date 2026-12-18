//
//  VCamStreamPipeline.h —— 流管线总调度（对齐原版 VCamStreamPipeline）
//  统一 USB / RTSP / 本地源，控制注入 inject 与预览 preview
//

#import <Foundation/Foundation.h>

@interface VCamStreamPipeline : NSObject

+ (instancetype)shared;

// 启动/停止整条管线
- (void)start;
- (void)stop;

// 配置变更时重载（悬浮面板改 URL/模式后调用）
- (void)reloadConfig;

// USB 连接状态变化，触发 RTSP 回退/切换（对齐原版 onConnectionChanged）
- (void)onUSBConnected:(BOOL)connected;

@property (nonatomic, readonly) NSString *sourceTitle;

@end
