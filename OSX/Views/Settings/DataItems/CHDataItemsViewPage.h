#import "CHPageView.h"

NS_ASSUME_NONNULL_BEGIN

@class CHWebCacheManager;

@interface CHDataItemsViewPage : CHPageView

- (instancetype)initWithTitle:(NSString *)title manager:(CHWebCacheManager *)manager;

@end

NS_ASSUME_NONNULL_END
