//
//  CHSettingsView.m
//  OSX
//
//  Created by WizJin on 2021/10/1.
//

#import "CHSettingsView.h"
#import <CoreImage/CoreImage.h>
#import "CHUserModel.h"
#import "CHSecKey.h"
#import "CHRouter+OSX.h"
#import "CHDataItemsViewPage.h"
#import "CHLogic+OSX.h"
#import "CHNSDataSource.h"
#import "CHTheme.h"
#import "CHWebFileManager.h"
#import "CHWebImageManager.h"
#import "CHWebAudioManager.h"
#import "CHWebLinkManager.h"
#import "CHFormView.h"
#import "CHDevice.h"
#import "CHRouter.h"
#import "CHLogic.h"

@interface CHSettingsView () <CHWebCacheManagerDelegate>

@property (nonatomic) BOOL deletingAccount;
@property (nonatomic, readonly, strong) CHFormView *formView;
@property (nonatomic, nullable, strong) NSSound *soundPreview;

@end

@implementation CHSettingsView

static NSArray<NSString *> *appearanceTitles(void) {
    return @[@"Follow System".localized, @"Light".localized, @"Dark".localized];
}

static NSString *notificationSoundTitle(NSString *name) {
    if ([name isEqualToString:@"silent"]) return @"Silent".localized;
    return [CHLogic.notificationSoundNames containsObject:name] ? name.localized : @"Default".localized;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    if (self = [super initWithFrame:frameRect]) {
        CHFormView *formView = [[CHFormView alloc] initWithFrame:frameRect];
        [self initializeForm:formView];
        [self addSubview:(_formView = formView)];
    }
    return self;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    CHLogic *logic = CHLogic.shared;
    [logic.webFileManager addDelegate:self];
    [logic.webImageManager addDelegate:self];
    [logic.webAudioManager addDelegate:self];
    [logic.webLinkManager addDelegate:self];
    [self webCacheAllocatedFileSizeChanged:logic.webFileManager];
    [self webCacheAllocatedFileSizeChanged:logic.webImageManager];
    [self webCacheAllocatedFileSizeChanged:logic.webAudioManager];
    [self webCacheAllocatedFileSizeChanged:logic.webLinkManager];
}

- (void)viewDidDisappear:(BOOL)animated {
    CHLogic *logic = CHLogic.shared;
    [logic.webFileManager removeDelegate:self];
    [logic.webImageManager removeDelegate:self];
    [logic.webAudioManager removeDelegate:self];
    [logic.webLinkManager removeDelegate:self];
    [super viewDidDisappear:animated];
}

- (void)layout {
    [super layout];
    self.formView.frame = self.bounds;
}

- (void)reloadData {
    [self.formView reloadData];
}

- (void)setRightBarButtonItem:(CHBarButtonItem *)rightBarButtonItem {
    self.formView.rightBarButtonItem = rightBarButtonItem;
}

- (CHBarButtonItem *)rightBarButtonItem {
    return self.formView.rightBarButtonItem;
}

#pragma mark - CHWebCacheManagerDelegate
- (void)webCacheAllocatedFileSizeChanged:(CHWebCacheManager *)manager {
    CHLogic *logic = CHLogic.shared;
    if (manager == logic.webImageManager) {
        CHFormValueItem *item = (CHFormValueItem *)[self.formView.form formItemWithName:@"images"];
        NSUInteger size = logic.webImageManager.allocatedFileSize;
        if ([item.value unsignedIntegerValue] != size) {
            item.value = @(size);
            [self.formView reloadItem:item];
        }
    } else if (manager == logic.webAudioManager) {
        CHFormValueItem *item = (CHFormValueItem *)[self.formView.form formItemWithName:@"audios"];
        NSUInteger size = logic.webAudioManager.allocatedFileSize;
        if ([item.value unsignedIntegerValue] != size) {
            item.value = @(size);
            [self.formView reloadItem:item];
        }
    } else if (manager == logic.webFileManager) {
        CHFormValueItem *item = (CHFormValueItem *)[self.formView.form formItemWithName:@"files"];
        NSUInteger size = logic.webFileManager.allocatedFileSize;
        if ([item.value unsignedIntegerValue] != size) {
            item.value = @(size);
            [self.formView reloadItem:item];
        }
    } else if (manager == logic.webLinkManager) {
        CHFormValueItem *item = (CHFormValueItem *)[self.formView.form formItemWithName:@"links"];
        NSUInteger size = logic.webLinkManager.allocatedFileSize;
        if ([item.value unsignedIntegerValue] != size) {
            item.value = @(size);
            [self.formView reloadItem:item];
        }
    }
}

#pragma mark - Private Methods
- (void)initializeForm:(CHFormView *)formView {
    CHFormItem *item;
    CHFormSection *section;
    CHForm *form = [CHForm formWithTitle:@"Settings".localized];
    
    __weak typeof(self) weakSelf = self;
    [form addFormSection:(section = [CHFormSection sectionWithTitle:@"ACCOUNT".localized])];
    [section addFormItem:[CHFormButtonItem itemWithName:@"backup-account" title:@"Backup Account".localized action:^(CHFormItem *itm) {
        [weakSelf exportAccount];
    }]];
    [section addFormItem:[CHFormButtonItem itemWithName:@"delete-account" title:@"Delete Account".localized action:^(CHFormItem *itm) {
        [weakSelf confirmDeleteAccount];
    }]];

    [form addFormSection:(section = [CHFormSection sectionWithTitle:@"GENERAL".localized])];
    CHFormValueItem *appearance = [CHFormValueItem itemWithName:@"appearance" title:@"Appearance".localized
        value:appearanceTitles()[CHTheme.shared.macAppearance]];
    appearance.action = ^(CHFormItem *itm) {
        [weakSelf chooseAppearance:(CHFormValueItem *)itm];
    };
    [section addFormItem:appearance];

    CHFormValueItem *notification = [CHFormValueItem itemWithName:@"notification" title:@"System Notification Settings".localized];
    notification.action = ^(CHFormItem *itm) {
        NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.Notifications-Settings.extension"];
        if (![NSWorkspace.sharedWorkspace openURL:url]) {
            [CHRouter.shared makeToast:@"Open Notifications in System Settings.".localized];
        }
    };
    [section addFormItem:notification];

    CHLogic *logic = CHLogic.shared;
    NSString *sound = [logic.nsDataSource notificationSoundForUID:logic.me.uid];
    CHFormValueItem *soundItem = [CHFormValueItem itemWithName:@"sound" title:@"Default Notification Sound".localized
        value:notificationSoundTitle(sound)];
    soundItem.action = ^(CHFormItem *itm) {
        [weakSelf chooseSound:(CHFormValueItem *)itm];
    };
    [section addFormItem:soundItem];

    // SECURITY
    [form addFormSection:(section = [CHFormSection sectionWithTitle:@"SECURITY".localized])];
    item = [CHFormValueItem itemWithName:@"blocklist" title:@"Token blocklist".localized];
    item.action = ^(CHFormItem *itm) {
        [CHRouter.shared routeTo:@"/page/blocklist" withParams:@{ @"show": @"detail" }];
    };
    [section addFormItem:item];
    
    [form addFormSection:(section = [CHFormSection sectionWithTitle:@"DATA".localized])];
    NSDictionary *categories = @{@"images": @"Images".localized, @"audios": @"Audios".localized,
        @"files": @"Files".localized, @"links": @"Links".localized};
    for (NSString *key in @[@"images", @"audios", @"files", @"links"]) {
        CHFormValueItem *dataItem = [CHFormValueItem itemWithName:key title:categories[key] value:@(0)];
        dataItem.action = ^(CHFormItem *itm) {
            CHLogic *logic = CHLogic.shared;
            NSDictionary *managers = @{@"images": logic.webImageManager, @"audios": logic.webAudioManager,
                @"files": logic.webFileManager, @"links": logic.webLinkManager};
            CHDataItemsViewPage *page = [[CHDataItemsViewPage alloc] initWithTitle:categories[key] manager:managers[key]];
            [CHRouter.shared pushViewController:page animated:YES];
        };
        dataItem.formatter = ^NSString *(CHFormValueItem *itm, NSNumber *value) {
            return [value formatFileSize];
        };
        [section addFormItem:dataItem];
    }

    // PERSONALIZE
    [form addFormSection:(section = [CHFormSection sectionWithTitle:@"PERSONALIZE".localized])];
    item = [CHFormValueItem itemWithName:@"actions" title:@"Action Scripts".localized];
    item.action = ^(CHFormItem *itm) {
        [CHRouter.shared routeTo:@"/page/action-scripts" withParams:@{ @"show": @"detail" }];
    };
    [section addFormItem:item];

    // HELP
    [form addFormSection:(section = [CHFormSection sectionWithTitle:@"HELP".localized])];
    item = [CHFormValueItem itemWithName:@"quick" title:@"Quick Start".localized];
    item.action = ^(CHFormItem *itm) {
        [CHRouter.shared routeTo:@"/action/openweb" withParams:@{ @"url": @kQuickStartURL, @"title": @"Quick Start".localized, @"show": @"detail" }];
    };
    [section addFormItem:item];
    
    // ABOUT
    [form addFormSection:(section = [CHFormSection sectionWithTitle:@"ABOUT".localized])];
    item = [CHFormValueItem itemWithName:@"version" title:@"Version".localized value:CHDevice.shared.version];
    [section addFormItem:item];
    item = [CHFormValueItem itemWithName:@"privacy" title:@"Privacy Policy".localized];
    item.action = ^(CHFormItem *itm) {
        [CHRouter.shared routeTo:@"/action/openweb" withParams:@{ @"url": [NSURL URLWithString:@kCHPrivacyURL], @"title": @"Privacy Policy".localized, @"show": @"detail" }];
    };
    [section addFormItem:item];
    item = [CHFormValueItem itemWithName:@"acknowledgements" title:@"Acknowledgements".localized];
    item.action = ^(CHFormItem *itm) {
        [CHRouter.shared routeTo:@"/page/acknowledgements" withParams:@{ @"show": @"detail" }];
    };
    [section addFormItem:item];
    item = [CHFormValueItem itemWithName:@"contact-us" title:@"Contact Us".localized];
    item.hidden = [NSPredicate predicateWithObject:CHRouter.shared attribute:@"canSendMail" expected:@NO];
    item.action = ^(CHFormItem *itm) {
        [CHRouter.shared routeTo:@"/action/sendemail" withParams:@{ @"email": @kCHContactEmail, @"show": @"detail" }];
    };
    [section addFormItem:item];

    // LOGOUT
    [form addFormSection:(section = [CHFormSection section])];
    item = [CHFormButtonItem itemWithName:@"logout" title:@"Logout".localized action:^(CHFormItem *itm) {
        [CHRouter.shared routeTo:@"/action/logout"];
    }];
    [section addFormItem:item];

    formView.form = form;
}

- (void)chooseAppearance:(CHFormValueItem *)item {
    NSPopUpButton *choices = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 230, 26) pullsDown:NO];
    [choices addItemsWithTitles:appearanceTitles()];
    [choices selectItemAtIndex:CHTheme.shared.macAppearance];
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Appearance".localized;
    alert.accessoryView = choices;
    [alert addButtonWithTitle:@"Save".localized];
    [alert addButtonWithTitle:@"Cancel".localized];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        NSInteger index = choices.indexOfSelectedItem;
        if (result != NSAlertFirstButtonReturn || index < 0) return;
        CHTheme.shared.macAppearance = index;
        item.value = appearanceTitles()[index];
        [self.formView reloadItem:item];
    }];
}

- (void)chooseSound:(CHFormValueItem *)item {
    CHLogic *logic = CHLogic.shared;
    CHUserModel *account = logic.me;
    if (!account) return;
    NSArray<NSString *> *names = [@[@"", @"silent"] arrayByAddingObjectsFromArray:CHLogic.notificationSoundNames];
    NSPopUpButton *choices = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 230, 26) pullsDown:NO];
    for (NSString *name in names) {
        [choices addItemWithTitle:notificationSoundTitle(name)];
        choices.lastItem.representedObject = name;
    }
    NSString *current = [logic.nsDataSource notificationSoundForUID:account.uid];
    NSUInteger index = [names indexOfObject:current ?: @""];
    [choices selectItemAtIndex:index == NSNotFound ? 0 : index];
    choices.target = self;
    choices.action = @selector(previewSound:);

    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Default Notification Sound".localized;
    alert.accessoryView = choices;
    [alert addButtonWithTitle:@"Save".localized];
    [alert addButtonWithTitle:@"Cancel".localized];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        [self.soundPreview stop];
        self.soundPreview = nil;
        if (result != NSAlertFirstButtonReturn || logic.me != account) return;
        NSString *name = choices.selectedItem.representedObject;
        [logic.nsDataSource updateNotificationSound:name uid:account.uid];
        item.value = notificationSoundTitle(name);
        [self.formView reloadItem:item];
    }];
}

- (void)previewSound:(NSPopUpButton *)sender {
    [self.soundPreview stop];
    self.soundPreview = nil;
    NSString *name = sender.selectedItem.representedObject;
    if (!name.length) {
        NSBeep();
    } else if ([CHLogic.notificationSoundNames containsObject:name]) {
        self.soundPreview = [NSSound soundNamed:name];
        [self.soundPreview play];
    }
}


- (void)exportAccount {
    CHUserModel *account = CHLogic.shared.me;
    if (!account) return;
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.nameFieldStringValue = @"Chanify-Backup.png";
    panel.message = @"Keep this backup private. Anyone with it can sign in to your account.".localized;
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK || account != CHLogic.shared.me) return;
        NSString *key = account.key.seckey.base64Code;
        if (!key.length) {
            [CHRouter.shared makeToast:@"Export failed".localized];
            return;
        }
        NSString *backup = [@"chanify://offline/user?key=" stringByAppendingString:key];
        CIFilter *filter = [CIFilter filterWithName:@"CIQRCodeGenerator"];
        [filter setValue:[backup dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
        CIImage *qr = filter.outputImage;
        qr = [qr imageByCompositingOverImage:[CIImage imageWithColor:CIColor.whiteColor]];
        CGRect bounds = CGRectInset(filter.outputImage.extent, -4, -4);
        qr = [[qr imageByCroppingToRect:bounds] imageByApplyingTransform:CGAffineTransformMakeScale(8, 8)];
        CGImageRef image = [[CIContext context] createCGImage:qr fromRect:qr.extent];
        NSData *png = nil;
        if (image != NULL) {
            NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithCGImage:image];
            png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            CGImageRelease(image);
        }
        BOOL saved = [png writeToURL:panel.URL options:NSDataWritingAtomic error:nil];
        [CHRouter.shared makeToast:(saved ? @"Export success".localized : @"Export failed".localized)];
    }];
}

- (void)confirmDeleteAccount {
    CHUserModel *account = CHLogic.shared.me;
    if (!account || self.deletingAccount) return;
    [CHRouter.shared showAlertWithTitle:@"Permanently delete this account and its data?".localized
        action:@"Delete Account".localized handler:^{
        if (account != CHLogic.shared.me || self.deletingAccount) return;
        self.deletingAccount = YES;
        [CHLogic.shared deleteAccountWithCompletion:^(CHLCode result) {
            self.deletingAccount = NO;
            if (result == CHLCodeOK) {
                [CHRouter.shared routeTo:@"/page/login" withParams:@{@"noauth": @YES}];
            } else {
                [CHRouter.shared makeToast:@"Could not delete account. Try again when all nodes are reachable.".localized];
            }
        }];
    }];
}

@end
