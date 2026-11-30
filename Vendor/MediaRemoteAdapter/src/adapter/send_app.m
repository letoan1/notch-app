// Roost: gửi lệnh tới một app cụ thể (không chỉ app "đang phát"), để dừng
// YouTube trong trình duyệt khi notch đang hiện Spotify. Không có trong bản gốc.

#import <Foundation/Foundation.h>

#import "MediaRemoteAdapter.h"
#import "adapter/env.h"
#import "utility/helpers.h"

typedef void (^MRSendCommandCompletion_t)(unsigned int error, CFArrayRef statuses);
typedef void (*MRMediaRemoteSendCommandToApp_t)(unsigned int command, CFDictionaryRef options,
                                                void *origin, CFStringRef bundleID,
                                                unsigned int appOptions, dispatch_queue_t queue,
                                                MRSendCommandCompletion_t completion);

void adapter_send_app(MRACommand command, NSString *bundleID) {
    if ((int)command < 0 || (int)command > 13) {
        failf(@"Invalid command: %d", command);
    }
    CFURLRef url = (__bridge CFURLRef)[NSURL fileURLWithPath:@"/System/Library/PrivateFrameworks/MediaRemote.framework"];
    CFBundleRef bundle = CFBundleCreate(kCFAllocatorDefault, url);
    if (!bundle) {
        fail(@"MediaRemote not found");
    }
    MRMediaRemoteSendCommandToApp_t sendToApp = (MRMediaRemoteSendCommandToApp_t)
        CFBundleGetFunctionPointerForName(bundle, CFSTR("MRMediaRemoteSendCommandToApp"));
    if (!sendToApp) {
        fail(@"MRMediaRemoteSendCommandToApp not available");
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block unsigned int result = 0;
    dispatch_queue_t queue = dispatch_queue_create("roost.send_app", DISPATCH_QUEUE_SERIAL);
    sendToApp((unsigned int)command, NULL, NULL, (__bridge CFStringRef)bundleID, 0, queue,
              ^(unsigned int error, CFArrayRef statuses) {
                result = error;
                dispatch_semaphore_signal(done);
              });
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)) != 0) {
        fail(@"Timed out");
    }
    if (result != 0) {
        failf(@"Failed to send command %d to %@ (error %u)", command, bundleID, result);
    }
}

void adapter_send_app_env() {
    int command = getEnvFuncParamIntSafe(@"adapter_send_app", 0, @"command");
    NSString *bundleID = getEnvFuncParamSafe(@"adapter_send_app", 1, @"bundle");
    adapter_send_app((MRACommand)command, bundleID);
}
