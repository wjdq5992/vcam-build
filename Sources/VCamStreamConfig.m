//
//  VCamStreamConfig.m —— 配置持久化（纯功能项）
//

#import "VCamStreamConfig.h"

NSString *const kVCAMReloadNotification = @"com.douyin.stream.reload";

@implementation VCamStreamConfig

+ (instancetype)shared {
    static VCamStreamConfig *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _enabled   = YES;
        _mirrored  = NO;
        _muted     = NO;
        _rotation  = 0;
        _host      = @"192.168.1.10";
        _port      = 19857;
        _path      = @"live/obs";
        _localPath = @"";
        _source    = VCamSourceNetwork;
        _transport = VCamTransportUSB;
        _prefersUSB = YES;
        [self load];
    }
    return self;
}

- (NSString *)plistPath {
    NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,
                                                        NSUserDomainMask, YES);
    return [dirs[0] stringByAppendingPathComponent:@"Preferences/com.douyin.stream.plist"];
}

- (void)load {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:[self plistPath]];
    if (!d) return;
    self.enabled    = [d[@"enabled"] boolValue];
    self.mirrored   = [d[@"mirrored"] boolValue];
    self.muted      = [d[@"muted"] boolValue];
    self.rotation   = [d[@"rotation"] integerValue];
    if (d[@"host"])       self.host       = d[@"host"];
    if (d[@"port"])       self.port       = [d[@"port"] unsignedIntegerValue];
    if (d[@"path"])       self.path       = d[@"path"];
    if (d[@"localPath"])  self.localPath  = d[@"localPath"];
    if (d[@"source"])     self.source     = [VCamStreamConfig sourceFromString:d[@"source"]];
    if (d[@"transport"])  self.transport  = [VCamStreamConfig transportFromString:d[@"transport"]];
    if (d[@"prefersUSB"]) self.prefersUSB = [d[@"prefersUSB"] boolValue];
}

- (void)save {
    NSDictionary *d = @{
        @"enabled":    @(self.enabled),
        @"mirrored":   @(self.mirrored),
        @"muted":      @(self.muted),
        @"rotation":   @(self.rotation),
        @"host":       self.host      ?: @"",
        @"port":       @(self.port),
        @"path":       self.path      ?: @"",
        @"localPath":  self.localPath ?: @"",
        @"source":     [VCamStreamConfig stringFromSource:self.source],
        @"transport":  [VCamStreamConfig stringFromTransport:self.transport],
        @"prefersUSB": @(self.prefersUSB),
    };
    [d writeToFile:[self plistPath] atomically:YES];
    NSLog(@"[VCAM][CFG] saved -> %@", [self plistPath]);
}

- (void)reloadConfig {
    [self load];
    [[NSNotificationCenter defaultCenter] postNotificationName:kVCAMReloadNotification
                                                        object:self];
}

+ (VCamSource)sourceFromString:(NSString *)s {
    if ([s isEqualToString:@"file"])  return VCamSourceFile;
    if ([s isEqualToString:@"album"]) return VCamSourceAlbum;
    return VCamSourceNetwork;
}

+ (VCamTransport)transportFromString:(NSString *)s {
    if ([s isEqualToString:@"rtsp"]) return VCamTransportRTSP;
    if ([s isEqualToString:@"rtmp"]) return VCamTransportRTMP;
    return VCamTransportUSB;
}

+ (NSString *)stringFromSource:(VCamSource)s {
    switch (s) {
        case VCamSourceFile:  return @"file";
        case VCamSourceAlbum: return @"album";
        default:              return @"network";
    }
}

+ (NSString *)stringFromTransport:(VCamTransport)t {
    switch (t) {
        case VCamTransportRTSP: return @"rtsp";
        case VCamTransportRTMP: return @"rtmp";
        default:                return @"usb";
    }
}

- (NSString *)streamURL {
    return [NSString stringWithFormat:@"rtsp://%@:%lu/%@",
            self.host, (unsigned long)self.port, self.path];
}

@end
