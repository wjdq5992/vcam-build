//
//  VCamRTSPPuller.h —— RTSP over TCP (interleaved) 拉流（对齐原版 VCamRTSPPuller）
//  完整握手 OPTIONS→DESCRIBE→SETUP→PLAY，RTP/RTCP interleaved 解包
//

#import <Foundation/Foundation.h>

@class VCamDecoder;

@interface VCamRTSPPuller : NSObject

+ (instancetype)shared;

- (void)startWithURL:(NSString *)url decoder:(VCamDecoder *)decoder;
- (void)stop;
- (BOOL)isConnected;

@end
