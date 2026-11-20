//
//  CHCollectionView.h
//  OSX
//
//  Created by WizJin on 2021/6/2.
//

#import "CHUI.h"

NS_ASSUME_NONNULL_BEGIN

@interface CHCollectionView : NSCollectionView

@property (nonatomic, copy, nullable) NSMenu * _Nullable (^itemMenu)(NSIndexPath *);

- (instancetype)initWithLayout:(NSCollectionViewFlowLayout *)layout;
- (void)setBackgroundColor:(NSColor *)color;


@end

NS_ASSUME_NONNULL_END
