//
//  CHMsgsDataSource.h
//  OSX
//
//  Created by WizJin on 2021/6/7.
//

#import "CHUI.h"

NS_ASSUME_NONNULL_BEGIN

@class CHMessageModel;
@class CHCellConfiguration;

@interface CHMsgsDataSource : NSCollectionViewDiffableDataSource<NSString *, CHCellConfiguration *>

@property (nonatomic, nullable, weak) NSScrollView *scroller;
@property (nonatomic, readonly, getter=isBrowsingHistory) BOOL browsingHistory;

+ (instancetype)dataSourceWithCollectionView:(NSCollectionView *)collectionView channelID:(NSString *)cid;
- (void)reset:(BOOL)animated;
- (BOOL)showMessageWithMID:(NSString *)mid;
- (CGSize)sizeForItemAtIndexPath:(NSIndexPath *)indexPath;
- (CGSize)sizeForHeaderInSection:(NSInteger)section;
- (void)clearActivedCellItem;
- (void)scrollViewDidScroll;
- (void)loadNewerMessages;
- (void)loadLatestMessage:(BOOL)animated;
- (void)messagesUpdated:(NSArray<NSString *> *)mids;
- (void)deleteMessage:(nullable CHMessageModel *)model animated:(BOOL)animated;
- (void)deleteMessages:(NSArray<NSString *> *)mids animated:(BOOL)animated;
- (NSSet<NSIndexPath *> *)messageIndexPathsFromIndexPaths:(NSSet<NSIndexPath *> *)indexPaths;
- (NSArray<NSString *> *)selectedMessageIDs;


@end

NS_ASSUME_NONNULL_END
