//
//  VCamUSBPuller.h —— USB(usbmux socket) 接收（对齐原版 VCamUSBPuller）
//

#import <Foundation/Foundation.h>

@class VCamDecoder;

@interface VCamUSBPuller : NSObject

+ (instancetype)shared;

// 启动监听；连接状态回调供 Pipeline 触发 RTSP 回退
- (void)startWithDecoder:(VCamDecoder *)decoder
            onConnection:(void (^)(BOOL connected))onConnection;
- (void)stop;
- (BOOL)isConnected;

@end
