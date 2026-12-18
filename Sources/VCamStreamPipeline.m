//
//  VCamStreamPipeline.m —— USB 优先、RTSP 回退、本地源的统一调度
//  对齐原版日志：[VCAM][Pipeline] source=usb inject=%d preview=%d
//

#import "VCamStreamPipeline.h"
#import "VCamStreamConfig.h"
#import "VCamUSBPuller.h"
#import "VCamRTSPPuller.h"
#import "VCamLocalPlayer.h"
#import "VCamDecoder.h"

@implementation VCamStreamPipeline {
    VCamDecoder *_decoder;
    BOOL _usbConnected;
    BOOL _started;
}

+ (instancetype)shared {
    static VCamStreamPipeline *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _decoder = [[VCamDecoder alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self
            selector:@selector(configDidReload:)
            name:kVCAMReloadNotification object:nil];
    }
    return self;
}

- (NSString *)sourceTitle {
    VCamStreamConfig *cfg = [VCamStreamConfig shared];
    if (cfg.source == VCamSourceFile)  return @"本地视频";
    if (cfg.source == VCamSourceAlbum) return @"相册";
    return _usbConnected ? @"USB" : @"RTSP/WiFi";
}

- (void)start {
    if (_started) return;
    _started = YES;
    VCamStreamConfig *cfg = [VCamStreamConfig shared];
    NSLog(@"[VCAM][Pipeline] start source=%@ inject=%d preview=1",
          [self sourceTitle], cfg.enabled);

    // 1) USB 监听始终开着（插线即接管）
    [[VCamUSBPuller shared] startWithDecoder:_decoder
                                onConnection:^(BOOL connected) {
        [self onUSBConnected:connected];
    }];

    // 2) 按 source 决定还开不开 RTSP / 本地源
    [self activateNonUSBSource];
}

- (void)activateNonUSBSource {
    VCamStreamConfig *cfg = [VCamStreamConfig shared];
    [[VCamRTSPPuller shared] stop];
    [[VCamLocalPlayer shared] stop];

    if (cfg.source == VCamSourceFile || cfg.source == VCamSourceAlbum) {
        NSString *lp = cfg.localPath;
        if (lp.length) {
            [[VCamLocalPlayer shared] startWithPath:lp decoder:_decoder];
        }
    } else {
        // network：USB 未连时先起 RTSP 兜底
        if (!_usbConnected) {
            [[VCamRTSPPuller shared] startWithURL:[cfg streamURL] decoder:_decoder];
        }
    }
}

- (void)onUSBConnected:(BOOL)connected {
    _usbConnected = connected;
    VCamStreamConfig *cfg = [VCamStreamConfig shared];
    if (connected) {
        // USB 优先：停掉 RTSP/本地，避免两路同时喂帧
        [[VCamRTSPPuller shared] stop];
        [[VCamLocalPlayer shared] stop];
        NSLog(@"[VCAM][Pipeline] source=usb inject=%d preview=1", cfg.enabled);
    } else {
        // 拔线：回退到 RTSP（对齐原版 USB disconnected; RTSP fallback active）
        NSLog(@"[VCAM][USB] sender disconnected; requesting RTSP fallback");
        [self activateNonUSBSource];
    }
}

- (void)reloadConfig {
    [[VCamStreamConfig shared] reloadConfig];
}

- (void)configDidReload:(NSNotification *)n {
    if (!_started) return;
    [_decoder reset];
    [self activateNonUSBSource];
    NSLog(@"[VCAM][Pipeline] config reloaded");
}

- (void)stop {
    _started = NO;
    [[VCamUSBPuller shared] stop];
    [[VCamRTSPPuller shared] stop];
    [[VCamLocalPlayer shared] stop];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
