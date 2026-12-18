//
//  VCamLocalPlayer.h —— 本地视频源（对齐原版 VCamLocalPlayer）
//  AVPlayer + AVPlayerItemVideoOutput 逐帧取帧，喂给解码管线
//

#import <Foundation/Foundation.h>

@class VCamDecoder;

@interface VCamLocalPlayer : NSObject

+ (instancetype)shared;

- (void)startWithPath:(NSString *)path decoder:(VCamDecoder *)decoder;
- (void)stop;
- (BOOL)isPlaying;

@end
