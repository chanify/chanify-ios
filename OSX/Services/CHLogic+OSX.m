//
//  CHLogic+OSX.m
//  OSX
//
//  Created by WizJin on 2021/5/2.
//

#import "CHLogic+OSX.h"
#import <AppKit/AppKit.h>
#import <UserNotifications/UserNotifications.h>
#import "CHNotification+Badge.h"
#import "CHUserDataSource.h"
#import "CHNSDataSource.h"
#import "CHMessageModel.h"
#import "CHRouter+OSX.h"

@interface CHLogic () <CHNotificationMessageDelegate>
@end

@implementation CHLogic

+ (instancetype)shared {
    static CHLogic *logic;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        logic = [CHLogic new];
    });
    return logic;
}

+ (NSArray<NSString *> *)notificationSoundNames {
    return @[@"Glass", @"Ping", @"Pop"];
}

- (instancetype)init {
    if (self = [super initWithAppGroup:@kCHAppOSXGroupName]) {
        CHNotification.shared.delegate = self;
    }
    return self;
}

- (void)active {
    [super active];
    [self updateMessagesUnreadChanged];
}

- (void)receiveRemoteNotification:(NSDictionary *)userInfo {
    dispatch_main_async(^{
        [self processRemoteNotification:userInfo presentAlert:YES];
    });
}

- (void)processRemoteNotification:(NSDictionary *)userInfo presentAlert:(BOOL)presentAlert {
    if (userInfo != nil) {
        NSData *data = nil;
        NSString *mid = nil;
        NSString *uid = [CHMessageModel parsePacket:userInfo mid:&mid data:&data];
        if (uid.length > 0 && mid.length > 0 && data.length > 0 && [uid isEqualToString:self.me.uid]) {
            CHUpsertMessageFlags flags= 0;
            CHMessageModel *model = [self.userDataSource upsertMessageData:data nsDB:self.nsDataSource uid:uid mid:mid checker:^BOOL(NSString * _Nonnull cid) {
                return !NSApp.isActive || ![self isReadChannel:cid];
            } flags:&flags];
            if (model != nil) {
                if (flags & CHUpsertMessageFlagChannel) {
                    [self sendNotifyWithSelector:@selector(logicChannelUpdated:) withObject:model.channel.base64Code];
                }
                [self sendNotifyWithSelector:@selector(logicMessagesUpdated:) withObject:@[mid]];
                if (flags & CHUpsertMessageFlagUnread) {
                    [self updateMessagesUnreadChanged];
                    if (presentAlert) [self presentMessageNotification:model userInfo:userInfo uid:uid];
                }
            }
        }
    }
}

- (void)doLogout {
    [super doLogout];
    UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
    [center removeAllPendingNotificationRequests];
    [center removeAllDeliveredNotifications];
}

- (void)presentMessageNotification:(CHMessageModel *)message userInfo:(NSDictionary *)userInfo uid:(NSString *)uid {
    UNMutableNotificationContent *content = [UNMutableNotificationContent new];
    content.userInfo = userInfo;
    content.title = @"Chanify";
    [message formatNotification:content sound:nil];
    content.sound = [self notificationSoundForMessage:message uid:uid];
    NSString *identifier = [NSString stringWithFormat:@"chanify.%@.%@", uid, message.mid];
    UNNotificationRequest *request = [UNNotificationRequest requestWithIdentifier:identifier content:content trigger:nil];
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:request withCompletionHandler:^(NSError *error) {
        if (error != nil) CHLogE("Unable to post Mac notification: %ld", (long)error.code);
    }];
}

- (UNNotificationSound *)notificationSoundForMessage:(CHMessageModel *)message uid:(NSString *)uid {
    if (message.sound.length == 0) return nil;

    NSString *name = [message.sound isEqualToString:@"1"] ? [self.nsDataSource notificationSoundForUID:uid] : message.sound;
    if ([name isEqualToString:@"silent"]) return nil;
    if (![self.class.notificationSoundNames containsObject:name]) return UNNotificationSound.defaultSound;

    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *directory = [files.URLForLibraryDirectory URLByAppendingPathComponent:@"Sounds" isDirectory:YES];
    NSString *filename = [NSString stringWithFormat:@"Chanify-%@.aiff", name];
    NSURL *destination = [directory URLByAppendingPathComponent:filename];
    if (![files isReadableFileAtPath:destination.path]) {
        NSURL *source = [NSURL fileURLWithPath:[NSString stringWithFormat:@"/System/Library/Sounds/%@.aiff", name]];
        [files createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:nil];
        [files copyItemAtURL:source toURL:destination error:nil];
    }
    return [files isReadableFileAtPath:destination.path] ? [UNNotificationSound soundNamed:filename] : UNNotificationSound.defaultSound;
}

#pragma mark - CHNotificationMessageDelegate
- (void)registerForRemoteNotifications {
    dispatch_main_async(^{
        [NSApplication.sharedApplication registerForRemoteNotifications];
    });
}

- (void)receiveNotification:(UNNotification *)notification {
    [self receiveRemoteNotification:notification.request.content.userInfo];
}

- (void)receiveNotificationResponse:(UNNotificationResponse *)response {
    if (![response.actionIdentifier isEqualToString:UNNotificationDefaultActionIdentifier]) return;
    NSDictionary *info = response.notification.request.content.userInfo;
    dispatch_main_async(^{
        NSString *mid = nil;
        NSString *uid = [CHMessageModel parsePacket:info mid:&mid data:nil];
        if (mid.length == 0 || ![uid isEqualToString:self.me.uid]) return;

        [self processRemoteNotification:info presentAlert:NO];
        CHMessageModel *message = [self.userDataSource messageWithMID:mid];
        if (message.channel.length == 0) return;

        CHRouter *router = CHRouter.shared;
        [router routeTo:@"/page/channel" withParams:@{ @"cid": message.channel.base64Code, @"mid": mid, @"show": @"detail" }];
        [router handleReopen:NSApp hasVisibleWindows:router.window.isVisible];
    });
}

#pragma mark - Private Methods
- (BOOL)clearUnreadWithChannel:(nullable NSString *)cid {
    BOOL res = [self.userDataSource clearUnreadWithChannel:cid];
    if (res) {
        [self sendNotifyWithSelector:@selector(logicChannelUpdated:) withObject:cid];
        [self updateMessagesUnreadChanged];
    }
    return res;
}

- (void)updateMessagesUnreadChanged {
    NSInteger count = self.userDataSource.unreadSumAllChannel;
    if (count != CHNotification.shared.notificationBadge) {
        CHNotification.shared.notificationBadge = count;
        [self sendNotifyWithSelector:@selector(logicMessagesUnreadChanged:) withObject:@(count)];
    }
}


@end
