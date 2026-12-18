//
//  VCamStreamConfig.h —— 配置中心（逆向对齐原版字段，纯功能版）
//  对应 plist: ~/Library/Preferences/com.douyin.stream.plist
//  无任何授权/卡密/设备指纹/联网验证字段
//

#import <Foundation/Foundation.h>

// 源类型（原版 source）
typedef NS_ENUM(NSInteger, VCamSource) {
    VCamSourceNetwork = 0,   // network：RTSP/RTMP 拉流
    VCamSourceFile    = 1,   // file：本地视频文件
    VCamSourceAlbum   = 2,   // album：相册视频
};

// 传输通道（原版 transport / mediaTransport）
typedef NS_ENUM(NSInteger, VCamTransport) {
    VCamTransportUSB  = 0,   // USB（usbmux socket），优先
    VCamTransportRTSP = 1,   // RTSP over WiFi
    VCamTransportRTMP = 2,   // RTMP over WiFi
};

@interface VCamStreamConfig : NSObject

@property (nonatomic, assign) BOOL enabled;        // 是否注入
@property (nonatomic, assign) BOOL mirrored;       // 镜像
@property (nonatomic, assign) BOOL muted;          // 静音
@property (nonatomic, assign) NSInteger rotation;  // 0/90/180/270

@property (nonatomic, copy)   NSString *host;      // RTSP/RTMP 主机
@property (nonatomic, assign) NSUInteger port;     // 端口，默认 19857
@property (nonatomic, copy)   NSString *path;      // 流路径，默认 live/obs
@property (nonatomic, copy)   NSString *localPath; // 本地视频文件路径

@property (nonatomic, assign) VCamSource    source;
@property (nonatomic, assign) VCamTransport transport;
@property (nonatomic, assign) BOOL prefersUSB;     // 插线优先走 USB

+ (instancetype)shared;
- (void)load;
- (void)save;
- (void)reloadConfig;                 // 读盘 + 广播重载通知

// 由 plist 字符串解析
+ (VCamSource)sourceFromString:(NSString *)s;
+ (VCamTransport)transportFromString:(NSString *)s;
+ (NSString *)stringFromSource:(VCamSource)s;
+ (NSString *)stringFromTransport:(VCamTransport)t;

// 拼出的完整 URL（原版 rtsp://%@:%lu/%@）
- (NSString *)streamURL;

extern NSString *const kVCAMReloadNotification;

@end

// 兼容旧代码里的 VCamConfig 命名
@compatibility_alias VCamConfig VCamStreamConfig;
