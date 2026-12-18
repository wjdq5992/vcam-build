//
//  VCamUSBPuller.m —— BSD socket 监听接收（USB/usbmux 通道手机侧）
//  对齐原版日志：listening device_port / sender connected / USB disconnected
//

#import "VCamUSBPuller.h"
#import "VCamDecoder.h"
#import "VCamStreamConfig.h"
#import <sys/socket.h>
#import <netinet/in.h>
#import <arpa/inet.h>
#import <unistd.h>

@implementation VCamUSBPuller {
    int _listenFD;
    int _clientFD;
    BOOL _running;
    VCamDecoder *_decoder;
    void (^_onConnection)(BOOL);
    dispatch_queue_t _ioQueue;
}

+ (instancetype)shared {
    static VCamUSBPuller *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _listenFD = -1;
        _clientFD = -1;
        _ioQueue = dispatch_queue_create("com.dycj.usb.io", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (BOOL)isConnected { return _clientFD >= 0; }

- (void)startWithDecoder:(VCamDecoder *)decoder
            onConnection:(void (^)(BOOL))onConnection {
    if (_running) return;
    _running = YES;
    _decoder = decoder;
    _onConnection = [onConnection copy];
    NSUInteger port = [VCamStreamConfig shared].port;
    NSLog(@"[VCAM][USB] listening device_port=%lu", (unsigned long)port);
    dispatch_async(_ioQueue, ^{ [self listenLoopWithPort:(uint16_t)port]; });
}

- (void)listenLoopWithPort:(uint16_t)port {
    while (_running) {
        int fd = socket(AF_INET, SOCK_STREAM, 0);
        if (fd < 0) { NSLog(@"[VCAM][USB] listener socket failed errno=%d", errno); break; }
        int yes = 1;
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));

        struct sockaddr_in addr;
        memset(&addr, 0, sizeof(addr));
        addr.sin_family = AF_INET;
        addr.sin_port = htons(port);
        addr.sin_addr.s_addr = htonl(INADDR_ANY);
        if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
            NSLog(@"[VCAM][USB] listen failed errno=%d", errno);
            close(fd); break;
        }
        if (listen(fd, 1) < 0) { close(fd); break; }
        _listenFD = fd;

        NSLog(@"[VCAM][USB] waiting for USB sender");
        struct sockaddr_in clientAddr;
        socklen_t clen = sizeof(clientAddr);
        int client = accept(fd, (struct sockaddr *)&clientAddr, &clen);
        if (!_running) { close(client); close(fd); break; }
        if (client < 0) {
            NSLog(@"[VCAM][USB] accept failed errno=%d", errno);
            close(fd); continue;
        }
        _clientFD = client;
        NSLog(@"[VCAM][USB] sender connected");
        if (_onConnection) _onConnection(YES);

        [self readLoop:client];

        NSLog(@"[VCAM][USB] sender disconnected; requesting RTSP fallback");
        if (_onConnection) _onConnection(NO);
        close(client);
        _clientFD = -1;
        [_decoder reset];
        close(fd);
        _listenFD = -1;
        if (!_running) break;
        usleep(500 * 1000);
    }
}

- (void)readLoop:(int)fd {
    uint8_t buf[16384];
    while (_running) {
        ssize_t n = recv(fd, buf, sizeof(buf), 0);
        if (n <= 0) break;
        [_decoder feedBytes:buf length:(NSUInteger)n];
    }
}

- (void)stop {
    _running = NO;
    if (_clientFD >= 0) { shutdown(_clientFD, SHUT_RDWR); close(_clientFD); _clientFD = -1; }
    if (_listenFD >= 0) { close(_listenFD); _listenFD = -1; }
}

@end
