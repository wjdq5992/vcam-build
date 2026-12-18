//
//  VCamDecoder.h —— 协议解包 + H.264(VT) 解码 + AAC 管理
//

#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>

@interface VCamDecoder : NSObject

// 内部 SPS/PPS（实现文件使用）
@property (nonatomic, strong) NSData *sps;
@property (nonatomic, strong) NSData *pps;

// 喂入一个完整 TCP 流字节块（VCU1 私有协议，内部拆包）
- (void)feedBytes:(const uint8_t *)bytes length:(NSUInteger)len;

// 解码后回调
@property (nonatomic, copy) void (^onVideoFrame)(CVPixelBufferRef pb, uint64_t pts);
@property (nonatomic, copy) void (^onAudioFrame)(CMSampleBufferRef sbuf);

- (void)reset;

@end
