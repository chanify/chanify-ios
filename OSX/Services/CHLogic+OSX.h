//
//  CHLogic+OSX.h
//  OSX
//
//  Created by WizJin on 2021/5/2.
//

#import "CHLogic.h"

NS_ASSUME_NONNULL_BEGIN

@interface CHLogic : CHAppLogic

+ (instancetype)shared;
+ (NSArray<NSString *> *)notificationSoundNames;


@end

NS_ASSUME_NONNULL_END
