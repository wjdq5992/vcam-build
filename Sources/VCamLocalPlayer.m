//
//  VCamLocalPlayer.m —— 本地视频逐帧取帧（AVPlayerItemVideoOutput）
//

#import "VCamLocalPlayer.h"
#import "VCamFrameStore.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>

@implementation VCamLocalPlayer {
    AVPlayer *_player;
    AVPlayerItemVideoOutput *_videoOutput;
    CADisplayLink *_displayLink;
    VCamDecoder *_decoder;
    BOOL _playing;
    uint64_t _frameSeq;
}

+ (instancetype)shared {
    static VCamLocalPlayer *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (BOOL)isPlaying { return _playing; }

- (void)startWithPath:(NSString *)path decoder:(VCamDecoder *)decoder {
    [self stop];
    if (!path.length) return;
    _decoder = decoder;
    _frameSeq = 0;

    NSURL *url = [NSURL fileURLWithPath:path];
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];

    NSDictionary *pixAttrs = @{
        (__bridge id)kCVPixelBufferPixelFormatTypeKey:
            @(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
    };
    _videoOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:pixAttrs];
    [item addOutput:_videoOutput];

    _player = [AVPlayer playerWithPlayerItem:item];
    _player.muted = YES;  // 音频走音频链路，避免双份
    [_player play];

    _playing = YES;
    NSLog(@"[VCAM][LOCAL] playing %@", path);

    // 用 displayLink 按屏幕刷新取帧，取到的最新帧放入 FrameStore
    _displayLink = [CADisplayLink displayLinkWithTarget:self
                                               selector:@selector(pullFrame:)];
    [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)pullFrame:(CADisplayLink *)link {
    if (!_playing || !_videoOutput) return;
    CFTimeInterval now = link.timestamp;
    CMTime t = [_videoOutput itemTimeForHostTime:CACurrentMediaTime()];
    if (![_videoOutput hasNewPixelBufferForItemTime:t]) return;
    CVPixelBufferRef pb = [_videoOutput copyPixelBufferForItemTime:t
                                                itemTimeForDisplay:NULL];
    if (pb) {
        uint64_t pts = (uint64_t)(now * 1000000000);
        [[VCamFrameStore shared] pushPixelBuffer:pb pts:pts];
        CVPixelBufferRelease(pb);
        _frameSeq++;
    }
}

- (void)stop {
    _playing = NO;
    if (_displayLink) { [_displayLink invalidate]; _displayLink = nil; }
    if (_player) { [_player pause]; _player = nil; }
    _videoOutput = nil;
}

- (void)dealloc { [self stop]; }

@end
