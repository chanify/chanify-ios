//
//  CHMsgsDataSource.m
//  OSX
//
//  Created by WizJin on 2021/6/7.
//

#import "CHMsgsDataSource.h"
#import "CHUserDataSource.h"
#import "CHUnknownMsgCellConfiguration.h"
#import "CHDateCellConfiguration.h"
#import "CHWebImageManager.h"
#import "CHLoadMoreView.h"
#import "CHPreviewItem.h"
#import "CHRouter.h"
#import "CHLogic.h"
#import "CHMessageModel.h"

@interface CHMsgsDataSource () <CHMessageSource>

@property (nonatomic, readwrite, getter=isBrowsingHistory) BOOL browsingHistory;
@property (nonatomic) NSUInteger pagingGeneration;

@property (nonatomic, readonly, strong) NSString *cid;
@property (nonatomic, nullable, strong) CHLoadMoreView *headerView;
@property (nonatomic, readonly, weak) NSCollectionView *collectionView;
@property (nonatomic, nullable, weak) id<CHMsgCellItem> lastMsgCellItem;

@end

@implementation CHMsgsDataSource

typedef NSDiffableDataSourceSnapshot<NSString *, CHCellConfiguration *> CHConversationDiffableSnapshot;

+ (instancetype)dataSourceWithCollectionView:(NSCollectionView *)collectionView channelID:(NSString *)cid {
    return [[self.class alloc] initWithCollectionView:collectionView channelID:cid];
}

- (instancetype)initWithCollectionView:(NSCollectionView *)collectionView channelID:(NSString *)cid {
    NSDictionary<NSString *, CHCollectionViewCellRegistration *> *cellRegistrations = [CHCellConfiguration cellRegistrations];
    loadRegistrationsToCollectionVoew(collectionView, cellRegistrations.allValues);
    CHCollectionViewCellRegistration *unknownCellRegistration = [cellRegistrations objectForKey:NSStringFromClass(CHUnknownMsgCellConfiguration.class)];
    NSCollectionViewDiffableDataSourceItemProvider cellProvider = ^NSCollectionViewItem *(NSCollectionView *collectionView, NSIndexPath *indexPath, CHCellConfiguration *item) {
        CHCollectionViewCellRegistration *cellRegistration = [cellRegistrations objectForKey:NSStringFromClass(item.class)];
        if (cellRegistration != nil) {
            return loadCell(collectionView, cellRegistration, indexPath, item);
        }
        return loadCell(collectionView, unknownCellRegistration, indexPath, item);
    };
    if (self = [super initWithCollectionView:collectionView itemProvider:cellProvider]) {
        _cid = cid;
        _lastMsgCellItem = nil;
        _collectionView = collectionView;
        collectionView.alpha = 0;
        [collectionView registerClass:CHLoadMoreView.class forSupplementaryViewOfKind:NSCollectionElementKindSectionHeader withIdentifier:@"CHLoadMoreView"];
        @weakify(self);
        self.supplementaryViewProvider = ^NSView * _Nullable(NSCollectionView *collectionView, NSString *kind, NSIndexPath *indexPath) {
            @strongify(self);
            if (self.headerView == nil) {
                self.headerView = [collectionView makeSupplementaryViewOfKind:kind withIdentifier:@"CHLoadMoreView" forIndexPath:indexPath];
                [self updateHeaderView];
            }
            return self.headerView;
        };
    }
    return self;
}

- (void)reset:(BOOL)animated {
    ++self.pagingGeneration;
    self.browsingHistory = NO;
    self.headerView.status = CHLoadStatusNormal;
    CHConversationDiffableSnapshot *snapshot = [CHConversationDiffableSnapshot new];
    [snapshot appendSectionsWithIdentifiers:@[@"main"]];
    [self applySnapshot:snapshot animatingDifferences:NO];
    
    [self loadLatestMessage:animated];
}

- (BOOL)showMessageWithMID:(NSString *)mid {
    NSArray<CHMessageModel *> *messages = [CHLogic.shared.userDataSource messagesNearMID:mid channelID:self.cid count:kCHMessageListPageSize];
    NSArray<CHCellConfiguration *> *cells = [self calcItems:messages last:nil];
    CHCellConfiguration *target = nil;
    for (CHCellConfiguration *cell in cells) {
        if ([cell.mid isEqualToString:mid] && ![cell isKindOfClass:CHDateCellConfiguration.class]) {
            target = cell;
            break;
        }
    }
    if (target == nil) return NO;

    ++self.pagingGeneration;
    self.browsingHistory = YES;
    self.headerView.status = CHLoadStatusNormal;
    CHConversationDiffableSnapshot *snapshot = [CHConversationDiffableSnapshot new];
    [snapshot appendSectionsWithIdentifiers:@[@"main"]];
    [snapshot appendItemsWithIdentifiers:cells];
    [self applySnapshot:snapshot animatingDifferences:NO];
    [self.collectionView layoutSubtreeIfNeeded];
    NSIndexPath *path = [self indexPathForItemIdentifier:target];
    if (path != nil) {
        [self.collectionView scrollToItemsAtIndexPaths:[NSSet setWithObject:path] scrollPosition:NSCollectionViewScrollPositionCenteredVertically];
    }
    [self updateHeaderView];
    return YES;
}

- (CGSize)sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGSize size = CGSizeMake(self.collectionView.bounds.size.width, 30);
    CHCellConfiguration *item = [self itemIdentifierForIndexPath:indexPath];
    if (item != nil) {
        size.height = [item calcSize:size].height;
    }
    return size;
}

- (CGSize)sizeForHeaderInSection:(NSInteger)section {
    return CGSizeMake(self.collectionView.bounds.size.width, 30);
}

- (void)clearActivedCellItem {
    [self activeMsgCellItem:nil];
}

- (void)scrollViewDidScroll {
    if (self.headerView != nil && self.headerView.status == CHLoadStatusNormal) {
        self.headerView.status = ([self.collectionView numberOfItemsInSection:0] > 0 ? CHLoadStatusLoading : CHLoadStatusFinish);
        NSUInteger generation = self.pagingGeneration;
        @weakify(self);
        dispatch_main_after(kCHLoadingDuration, ^{
            @strongify(self);
            if (generation != self.pagingGeneration) return;
            [self loadEarlistMessage];
        });
    }
}

- (void)loadNewerMessages {
    if (!self.isBrowsingHistory) return;
    CHConversationDiffableSnapshot *snapshot = self.snapshot;
    CHCellConfiguration *last = snapshot.itemIdentifiers.lastObject;
    if (last == nil) {
        [self reset:NO];
        return;
    }
    NSArray<CHMessageModel *> *messages = [CHLogic.shared.userDataSource messagesAfterMID:last.mid
        channelID:self.cid count:kCHMessageListPageSize + 1];
    self.browsingHistory = messages.count > kCHMessageListPageSize;
    if (!messages.count) return;
    if (self.isBrowsingHistory) {
        messages = [messages subarrayWithRange:NSMakeRange(1, kCHMessageListPageSize)];
    }
    NSPoint offset = self.scroller.documentVisibleRect.origin;
    [snapshot appendItemsWithIdentifiers:[self calcItems:messages last:last.date]];
    [self applySnapshot:snapshot animatingDifferences:NO];
    [self.scroller layoutSubtreeIfNeeded];
    [self.scroller.documentView scrollPoint:offset];
}

- (void)loadLatestMessage:(BOOL)animated {
    if (self.isBrowsingHistory) return;
    NSDate *last = nil;
    NSString *to = @"";
    NSString *from = @"7FFFFFFFFFFFFFFF";
    NSInteger count = [self.collectionView numberOfItemsInSection:0];
    if (count > 0) {
        CHCellConfiguration *item = [self itemIdentifierForIndexPath:[NSIndexPath indexPathForItem:count - 1 inSection:0]];
        to = item.mid;
        last = item.date;
    }
    NSArray<CHMessageModel *> *items = [CHLogic.shared.userDataSource messageWithCID:self.cid from:from to:to count:kCHMessageListPageSize];
    if (items.count > 0) {
        CHConversationDiffableSnapshot *snapshot = self.snapshot;
        [snapshot appendItemsWithIdentifiers:[self calcItems:items last:last]];
        [self applySnapshot:snapshot animatingDifferences:animated];
        @weakify(self);
        dispatch_main_async(^{
            @strongify(self);
            if (self.isBrowsingHistory) return;
            [self scrollToBottom:animated];
            [self updateHeaderView];
        });
    }
}

- (void)messagesUpdated:(NSArray<NSString *> *)mids {
    CHConversationDiffableSnapshot *snapshot = self.snapshot;
    NSMutableArray<CHCellConfiguration *> *messages = [NSMutableArray new];
    NSMutableSet<NSString *> *displayed = [NSMutableSet new];
    for (CHCellConfiguration *cell in snapshot.itemIdentifiers) {
        if (![cell isKindOfClass:CHDateCellConfiguration.class]) {
            [messages addObject:cell];
            [displayed addObject:cell.mid];
        }
    }
    NSString *first = messages.firstObject.mid;
    NSString *last = messages.lastObject.mid;
    BOOL inserted = NO;
    for (NSString *mid in mids) {
        if (first == nil || [displayed containsObject:mid] ||
            [mid compare:first] == NSOrderedAscending || [mid compare:last] == NSOrderedDescending) continue;
        CHMessageModel *message = [CHLogic.shared.userDataSource messageWithMID:mid];
        if (![message.channel.base64Code isEqualToString:self.cid]) continue;
        [messages addObject:[CHCellConfiguration cellConfiguration:message]];
        [displayed addObject:mid];
        inserted = YES;
    }
    if (inserted) {
        NSArray<NSString *> *selection = self.selectedMessageIDs;
        NSPoint offset = self.scroller.documentVisibleRect.origin;
        [messages sortUsingComparator:^NSComparisonResult(CHCellConfiguration *left, CHCellConfiguration *right) {
            return [left.mid compare:right.mid];
        }];
        CHConversationDiffableSnapshot *updated = [CHConversationDiffableSnapshot new];
        [updated appendSectionsWithIdentifiers:@[@"main"]];
        [updated appendItemsWithIdentifiers:[self cellsByAddingDates:messages last:nil]];
        [self applySnapshot:updated animatingDifferences:NO];
        [self.scroller layoutSubtreeIfNeeded];
        [self.scroller.documentView scrollPoint:offset];
        if (self.collectionView.isSelectable) {
            NSMutableSet<NSIndexPath *> *paths = [NSMutableSet new];
            for (CHCellConfiguration *cell in messages) {
                if (![selection containsObject:cell.mid]) continue;
                NSIndexPath *path = [self indexPathForItemIdentifier:cell];
                if (path != nil) [paths addObject:path];
            }
            self.collectionView.selectionIndexPaths = paths;
        }
    }
    [self loadLatestMessage:YES];
}

- (void)deleteMessage:(nullable CHMessageModel *)model animated:(BOOL)animated {
    if (model != nil) {
        CHConversationDiffableSnapshot *snapshot = self.snapshot;
        CHCellConfiguration *item = [CHCellConfiguration cellConfiguration:model];
        NSMutableArray<CHCellConfiguration *> *deleteItems = [NSMutableArray arrayWithObject:item];
        NSInteger idx = [snapshot indexOfItemIdentifier:item];
        if (idx == NSNotFound) return;
        if (idx > 0) {
            NSArray<CHCellConfiguration *> *items = snapshot.itemIdentifiers;
            CHCellConfiguration *prev = [items objectAtIndex:idx - 1];
            if ([prev isKindOfClass:CHDateCellConfiguration.class]) {
                if (idx + 1 >= items.count) {
                    [deleteItems addObject:prev];
                } else {
                    CHCellConfiguration *next = [items objectAtIndex:idx + 1];
                    if ([next isKindOfClass:CHDateCellConfiguration.class]) {
                        [deleteItems addObject:prev];
                    }
                }
            }
        }
        [snapshot deleteItemsWithIdentifiers:deleteItems];
        [self applySnapshot:snapshot animatingDifferences:animated];
    }
}

- (void)deleteMessages:(NSArray<NSString *> *)mids animated:(BOOL)animated {
    if (mids.count > 0) {
        CHCellConfiguration *last = nil;
        CHConversationDiffableSnapshot *snapshot = self.snapshot;
        NSMutableArray<CHCellConfiguration *> *deleteItems = [NSMutableArray arrayWithCapacity:mids.count];
        for (CHCellConfiguration *cell in snapshot.itemIdentifiers) {
            if ([cell isKindOfClass:CHDateCellConfiguration.class]) {
                if (last != nil) {
                    [deleteItems addObject:last];
                }
                last = cell;
            } else {
                if ([mids containsObject:cell.mid]) {
                    [deleteItems addObject:cell];
                } else {
                    last = nil;
                }
            }
        }
        if (last != nil) {
            [deleteItems addObject:last];
        }
        [snapshot deleteItemsWithIdentifiers:deleteItems];
        [self applySnapshot:snapshot animatingDifferences:animated];
    }
}

- (NSSet<NSIndexPath *> *)messageIndexPathsFromIndexPaths:(NSSet<NSIndexPath *> *)indexPaths {
    NSMutableSet<NSIndexPath *> *messages = [NSMutableSet setWithCapacity:indexPaths.count];
    for (NSIndexPath *path in indexPaths) {
        CHCellConfiguration *cell = [self itemIdentifierForIndexPath:path];
        if (cell != nil && ![cell isKindOfClass:CHDateCellConfiguration.class]) {
            [messages addObject:path];
        }
    }
    return messages;
}

- (NSArray<NSString *> *)selectedMessageIDs {
    NSMutableArray<NSString *> *mids = [NSMutableArray new];
    for (NSIndexPath *path in [self messageIndexPathsFromIndexPaths:self.collectionView.selectionIndexPaths]) {
        CHCellConfiguration *cell = [self itemIdentifierForIndexPath:path];
        [mids addObject:cell.mid];
    }
    return mids;
}

#pragma mark - CHMessageSource
- (void)activeMsgCellItem:(nullable id<CHMsgCellItem>)cellItem {
    id<CHMsgCellItem> lastItem = self.lastMsgCellItem;
    if (lastItem != cellItem) {
        if ([lastItem respondsToSelector:@selector(msgCellItemWillUnactive:)]) {
            [lastItem msgCellItemWillUnactive:lastItem];
        }
        self.lastMsgCellItem = cellItem;
    }
}

- (void)setNeedRecalcLayoutItem:(CHCellConfiguration *)cell {
    [cell setNeedRecalcLayout];
    [self.collectionView.collectionViewLayout invalidateLayout];
}

- (void)beginEditingWithItem:(CHCellConfiguration *)cell {
    [self clearActivedCellItem];
}

- (void)previewImageWithMID:(NSString *)mid {
    for (CHCellConfiguration *cell in self.snapshot.itemIdentifiers) {
        if ([cell.mid isEqualToString:mid]) {
            NSString *thumbnailUrl = cell.mediaThumbnailURL;
            if (thumbnailUrl.length > 0) {
                NSURL *url = [CHLogic.shared.webImageManager localFileURL:thumbnailUrl];
                if (url != nil) {
                    CHPreviewItem *item = [CHPreviewItem itemWithURL:url title:cell.date.mediumFormat uti:@"image"];
                    [CHRouter.shared showPreviewPanel:item];
                }
            }
            break;
        }
    }
}

- (BOOL)isEditing {
    return NO;
}

#pragma mark - Private Methods
- (void)updateHeaderView {
    if (self.headerView != nil && self.headerView.status != CHLoadStatusLoading) {
        self.headerView.status = ([self.collectionView numberOfItemsInSection:0] < kCHMessageListPageSize ? CHLoadStatusFinish : CHLoadStatusNormal);
    }
}

- (void)scrollToBottom:(BOOL)animated {
    NSCollectionView *collectionView = self.collectionView;
    if (collectionView.alpha != 1) {
        collectionView.alpha = 1;
    }
    NSInteger count = [collectionView numberOfItemsInSection:0];
    if (count > 0) {
        [collectionView layoutSubtreeIfNeeded];
        [collectionView scrollToItemsAtIndexPaths:[NSSet setWithObject:[NSIndexPath indexPathForItem:count-1 inSection:0]] scrollPosition:NSCollectionViewScrollPositionBottom];
    }
}

- (void)performAndKeepOffset:(void (NS_NOESCAPE ^)(void))actions {
    if (actions != NULL) {
        if (self.scroller == nil) {
            actions();
        } else {
            CGPoint offset = self.scroller.documentVisibleRect.origin;
            [self.scroller.documentView scrollPoint:offset];
            CGFloat height = self.scroller.documentView.frame.size.height;
            actions();
            [self.scroller layoutSubtreeIfNeeded];
            offset.y += self.scroller.documentView.frame.size.height - height;
            [self.scroller.documentView scrollPoint:offset];
        }
    }
}

- (void)loadEarlistMessage {
    if ([self.collectionView numberOfItemsInSection:0] <= 0) {
        [self loadLatestMessage:YES];
    } else {
        CHCellConfiguration *item = [self itemIdentifierForIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
        NSArray<CHMessageModel *> *items = [CHLogic.shared.userDataSource messageWithCID:self.cid from:item.mid to:@"" count:kCHMessageListPageSize];
        self.headerView.status = (items.count < kCHMessageListPageSize ? CHLoadStatusFinish : CHLoadStatusNormal);
        if (items.count > 0) {
            NSMutableArray<CHCellConfiguration *> *selectedCells = [NSMutableArray new];
            for (NSIndexPath *path in [self messageIndexPathsFromIndexPaths:self.collectionView.selectionIndexPaths]) {
                [selectedCells addObject:[self itemIdentifierForIndexPath:path]];
            }
            [self performAndKeepOffset:^{
                NSArray<CHCellConfiguration *> *cells = [self calcItems:items last:nil];
                CHConversationDiffableSnapshot *snapshot = self.snapshot;
                [snapshot insertItemsWithIdentifiers:cells beforeItemWithIdentifier:item];
                [self applySnapshot:snapshot animatingDifferences:NO];
            }];
            NSMutableSet<NSIndexPath *> *selection = [NSMutableSet setWithCapacity:selectedCells.count];
            for (CHCellConfiguration *cell in selectedCells) {
                NSIndexPath *path = [self indexPathForItemIdentifier:cell];
                if (path != nil) [selection addObject:path];
            }
            if (self.collectionView.isSelectable) self.collectionView.selectionIndexPaths = selection;
        }
    }
}

- (NSArray<CHCellConfiguration *> *)calcItems:(NSArray<CHMessageModel *> *)items last:(NSDate *)last {
    NSMutableArray<CHCellConfiguration *> *cells = [NSMutableArray arrayWithCapacity:items.count];
    for (CHMessageModel *message in items.reverseObjectEnumerator) {
        [cells addObject:[CHCellConfiguration cellConfiguration:message]];
    }
    return [self cellsByAddingDates:cells last:last];
}

- (NSArray<CHCellConfiguration *> *)cellsByAddingDates:(NSArray<CHCellConfiguration *> *)messages last:(NSDate *)last {
    NSMutableArray<CHCellConfiguration *> *cells = [NSMutableArray arrayWithCapacity:messages.count];
    for (CHCellConfiguration *item in messages) {
        if (last == nil || [item.date timeIntervalSinceDate:last] > kCHMessageListDateDiff) {
            CHCellConfiguration *itm = [CHDateCellConfiguration cellConfiguration:item.mid];
            last = itm.date;
            [cells addObject:itm];
        }
        [cells addObject:item];
    }
    return cells;
}

static inline void loadRegistrationsToCollectionVoew(NSCollectionView * collectionView, NSArray<CHCollectionViewCellRegistration *> *cellRegistrations) {
    for (CHCollectionViewCellRegistration *registration in cellRegistrations) {
        [registration registerCollectionView:collectionView];
    }
}

static inline NSCollectionViewItem* loadCell(NSCollectionView *collectionView, CHCollectionViewCellRegistration *registration, NSIndexPath *indexPath, CHCellConfiguration *item) {
    CHCollectionViewCell *cell = [collectionView makeItemWithIdentifier:registration.itemIdentifier forIndexPath:indexPath];
    registration.configurationHandler(cell, indexPath, item);
    CHView *contentView = cell.contentView;
    if ([contentView isKindOfClass:CHMsgCellContentView.class]) {
        id source = collectionView.dataSource;
        if ([source isKindOfClass:CHMsgsDataSource.class]) {
            [(CHMsgCellContentView *)contentView setSource:(CHMsgsDataSource *)collectionView.dataSource];
        }
    }
    return cell;
}


@end
