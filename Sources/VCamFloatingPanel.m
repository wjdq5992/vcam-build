//
//  VCamFloatingPanel.m —— 悬浮窗 + 控制面板（纯功能项，去卡密）
//  对齐原版按钮：mirrorTapped / rotateTapped / muteTapped / transportTapped / restoreTapped /
//               networkTapped / albumTapped / activateLocalPath
//

#import "VCamFloatingPanel.h"
#import "VCamStreamConfig.h"
#import "VCamStreamPipeline.h"
#import <UIKit/UIKit.h>

@interface VCamOverlayWindow : UIWindow
@end
@implementation VCamOverlayWindow
@end

@implementation VCamFloatingPanel {
    VCamOverlayWindow *_window;
    UIView *_panel;
    UIButton *_injectBtn, *_mirrorBtn, *_rotateBtn, *_muteBtn, *_transportBtn;
    BOOL _visible;
}

+ (instancetype)shared {
    static VCamFloatingPanel *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (BOOL)isVisible { return _visible; }

- (void)show {
    if (_visible) return;
    dispatch_async(dispatch_get_main_queue(), ^{ [self buildUI]; });
    _visible = YES;
    NSLog(@"[VCAM][PANEL] shown");
}

- (void)hide {
    dispatch_async(dispatch_get_main_queue(), ^{
        [_window setHidden:YES];
        _window = nil;
    });
    _visible = NO;
}

- (UIButton *)btn:(NSString *)title y:(CGFloat)y action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = CGRectMake(10, y, 150, 34);
    [b setTitle:title forState:UIControlStateNormal];
    b.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.6];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.layer.cornerRadius = 6;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)buildUI {
    if (_window) return;
    CGRect scr = [UIScreen mainScreen].bounds;
    _window = [[VCamOverlayWindow alloc] initWithFrame:scr];
    _window.windowLevel = UIWindowLevelAlert + 1;
    _window.backgroundColor = [UIColor clearColor];
    _window.hidden = NO;

    _panel = [[UIView alloc] initWithFrame:CGRectMake(12, 100, 170, 300)];
    _panel.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.72];
    _panel.layer.cornerRadius = 10;
    [_window addSubview:_panel];

    CGFloat y = 12;
    _injectBtn   = [self btn:@"注入:开" y:y action:@selector(injectTapped)]; y += 40;
    _mirrorBtn   = [self btn:@"镜像" y:y action:@selector(mirrorTapped)];   y += 40;
    _rotateBtn   = [self btn:@"旋转90°" y:y action:@selector(rotateTapped)]; y += 40;
    _muteBtn     = [self btn:@"静音" y:y action:@selector(muteTapped)];     y += 40;
    _transportBtn= [self btn:@"源:USB" y:y action:@selector(transportTapped)]; y += 40;
    UIButton *reload = [self btn:@"重载配置" y:y action:@selector(restoreTapped)]; y += 40;
    UIButton *hide   = [self btn:@"隐藏面板" y:y action:@selector(hideTapped)];

    [_panel addSubview:_injectBtn];
    [_panel addSubview:_mirrorBtn];
    [_panel addSubview:_rotateBtn];
    [_panel addSubview:_muteBtn];
    [_panel addSubview:_transportBtn];
    [_panel addSubview:reload];
    [_panel addSubview:hide];

    [self refreshLabels];
}

- (void)refreshLabels {
    VCamStreamConfig *cfg = [VCamStreamConfig shared];
    [_injectBtn setTitle:(cfg.enabled ? @"注入:开" : @"注入:关") forState:UIControlStateNormal];
    [_mirrorBtn setTitle:(cfg.mirrored ? @"镜像:开" : @"镜像:关") forState:UIControlStateNormal];
    [_muteBtn setTitle:(cfg.muted ? @"静音:开" : @"静音:关") forState:UIControlStateNormal];
    [_rotateBtn setTitle:[NSString stringWithFormat:@"旋转:%ld°", (long)cfg.rotation]
                forState:UIControlStateNormal];
    [_transportBtn setTitle:[NSString stringWithFormat:@"源:%@",
                             [VCamStreamConfig stringFromTransport:cfg.transport]]
                   forState:UIControlStateNormal];
}

- (void)saveAndReload {
    [[VCamStreamConfig shared] save];
    [[VCamStreamPipeline shared] reloadConfig];
    [self refreshLabels];
}

- (void)injectTapped   { [VCamStreamConfig shared].enabled = ![VCamStreamConfig shared].enabled; [self saveAndReload]; }
- (void)mirrorTapped   { [VCamStreamConfig shared].mirrored = ![VCamStreamConfig shared].mirrored; [self saveAndReload]; }
- (void)muteTapped     { [VCamStreamConfig shared].muted = ![VCamStreamConfig shared].muted; [self saveAndReload]; }
- (void)rotateTapped   {
    VCamStreamConfig *c = [VCamStreamConfig shared];
    c.rotation = (c.rotation + 90) % 360;
    [self saveAndReload];
}
- (void)transportTapped {
    VCamStreamConfig *c = [VCamStreamConfig shared];
    c.transport = (c.transport + 1) % 3;
    [self saveAndReload];
}
- (void)restoreTapped  { [[VCamStreamPipeline shared] reloadConfig]; [self refreshLabels]; }
- (void)hideTapped     { [self hide]; }

@end
