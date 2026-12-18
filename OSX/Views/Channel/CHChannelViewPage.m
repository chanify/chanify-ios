//
//  CHChannelViewPage.m
//  OSX
//
//  Created by WizJin on 2021/6/1.
//

#import "CHChannelViewPage.h"
#import "CHCollectionView.h"
#import "CHUserDataSource.h"
#import "CHMsgsDataSource.h"
#import "CHChannelModel.h"
#import "CHMessageModel.h"
#import "CHScrollView.h"
#import "CHRouter.h"
#import "CHLogic.h"
#import "CHTheme.h"

#define kCHChannelViewBottomMargin  30

@interface CHChannelViewPage () <NSCollectionViewDelegate, NSCollectionViewDelegateFlowLayout, CHScrollViewDelegate, CHLogicDelegate>

@property (nonatomic, readonly, strong) CHChannelModel *model;
@property (nonatomic, readonly, strong) CHScrollView *scrollView;
@property (nonatomic, readonly, strong) CHCollectionView *listView;
@property (nonatomic, readonly, strong) CHMsgsDataSource *dataSource;
@property (nonatomic, copy, nullable) NSString *targetMID;

@end

@implementation CHChannelViewPage

- (instancetype)initWithParameters:(NSDictionary *)params {
    if (self = [super initWithFrame:NSZeroRect]) {
        _model = [CHLogic.shared.userDataSource channelWithCID:[params valueForKey:@"cid"]];

        CHTheme *theme = CHTheme.shared;
        
        self.title = self.model.title;
        self.backgroundColor = theme.backgroundColor;
        self.rightBarButtonItem = [CHBarButtonItem itemWithTitle:@"⋯" target:self action:@selector(actionShowMenu:)];

        NSCollectionViewFlowLayout *layout = [NSCollectionViewFlowLayout new];
        layout.minimumLineSpacing = 16;
        CHCollectionView *listView = [[CHCollectionView alloc] initWithLayout:layout];
        _listView = listView;
        listView.backgroundColor = theme.groupedBackgroundColor;
        listView.allowsMultipleSelection = YES;
        listView.selectable = NO;
        listView.delegate = self;
        
        CHScrollView *scrollView = [CHScrollView new];
        [self addSubview:(_scrollView = scrollView)];
        scrollView.contentInsets = NSEdgeInsetsMake(0, 0, kCHChannelViewBottomMargin, 0);
        scrollView.scrollerInsets = NSEdgeInsetsMake(0, 0, -kCHChannelViewBottomMargin, 0);
        scrollView.backgroundColor = theme.groupedBackgroundColor;
        scrollView.automaticallyAdjustsContentInsets = NO;
        scrollView.documentView = listView;
        scrollView.hasVerticalScroller = YES;
        scrollView.hasHorizontalScroller = NO;
        scrollView.delegate = self;

        _dataSource = [CHMsgsDataSource dataSourceWithCollectionView:listView channelID:self.model.cid];
        self.dataSource.scroller = scrollView;
        
        [CHLogic.shared addDelegate:self];
        
        id mid = params[@"mid"];
        if ([mid isKindOfClass:NSString.class] && [mid length] > 0) {
            self.targetMID = mid;
        } else {
            [self.dataSource reset:NO];
        }
    }
    return self;
}

- (void)dealloc {
    [CHLogic.shared removeDelegate:self];
}

// TODO: try to remove this workaround.
- (void)mouseDown:(NSEvent *)event {
    [self.dataSource clearActivedCellItem];
}

- (BOOL)isEqualWithParameters:(NSDictionary *)params {
    return !params[@"mid"] && !self.dataSource.isBrowsingHistory && [self.model.cid isEqual:params[@"cid"]];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [CHLogic.shared addReadChannel:self.model.cid];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [CHLogic.shared removeReadChannel:self.model.cid];
}

- (void)layout {
    CHScrollView *scroller = self.scrollView;
    CGPoint offset = scroller.documentVisibleRect.origin;
    CGFloat height = NSHeight(scroller.documentVisibleRect);
    CGFloat allH = NSHeight(scroller.documentView.bounds);
    CGFloat insets = scroller.contentInsets.top + scroller.contentInsets.bottom;
    [super layout];
    scroller.frame = self.bounds;
    if (self.targetMID != nil && !NSIsEmptyRect(scroller.bounds)) {
        NSString *mid = self.targetMID;
        self.targetMID = nil;
        if (![self.dataSource showMessageWithMID:mid]) {
            [self.dataSource reset:NO];
            [CHRouter.shared makeToast:@"This message is no longer available".localized];
        }
        return;
    }
    if (offset.y + height >= allH + insets) {
        offset.y += height - NSHeight(scroller.documentVisibleRect);
        [scroller.documentView scrollPoint:offset];
    }
}

#pragma mark - NSCollectionViewDelegate
- (NSSet<NSIndexPath *> *)collectionView:(NSCollectionView *)collectionView shouldSelectItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths {
    return [self.dataSource messageIndexPathsFromIndexPaths:indexPaths];
}

#pragma mark - NSCollectionViewDelegateFlowLayout
- (NSSize)collectionView:(NSCollectionView *)collectionView layout:(NSCollectionViewLayout*)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    return [self.dataSource sizeForItemAtIndexPath:indexPath];
}

- (NSSize)collectionView:(NSCollectionView *)collectionView layout:(NSCollectionViewLayout*)collectionViewLayout referenceSizeForHeaderInSection:(NSInteger)section {
    return [self.dataSource sizeForHeaderInSection:section];
}

#pragma mark - CHScrollViewDelegate
- (void)scrollViewDidScroll:(CHScrollView *)scrollView {
    NSRect visible = scrollView.documentVisibleRect;
    if (NSMinY(visible) <= 0) {
        [self.dataSource scrollViewDidScroll];
    }
    if (NSMaxY(visible) >= NSMaxY(scrollView.documentView.bounds) - 1) {
        [self.dataSource loadNewerMessages];
    }
}

#pragma mark - CHLogicDelegate
- (void)logicMessagesUpdated:(NSArray<NSString *> *)mids {
    if (self.targetMID == nil) [self.dataSource messagesUpdated:mids];
}

- (void)logicMessageDeleted:(CHMessageModel *)model {
    [self.dataSource deleteMessage:model animated:YES];
}

- (void)logicMessagesDeleted:(NSArray<NSString *> *)mids {
    [self.dataSource deleteMessages:mids animated:YES];
}

- (void)logicMessagesCleared:(NSString *)cid {
    if ([self.model.cid isEqualToString:cid]) {
        [self.dataSource reset:YES];
    }
}

#pragma mark - Action Methods
- (void)actionShowMenu:(NSButton *)sender {
    NSMenu *menu = [NSMenu new];
    menu.autoenablesItems = NO;

    NSMenuItem *details = [menu addItemWithTitle:@"Channel Details".localized action:@selector(actionInfo:) keyEquivalent:@""];
    details.target = self;

    BOOL selecting = self.listView.isSelectable;
    NSMenuItem *selection = [menu addItemWithTitle:(selecting ? @"Done".localized : @"Select Messages".localized)
        action:@selector(actionToggleSelection:) keyEquivalent:@""];
    selection.target = self;
    if (selecting) {
        NSMenuItem *remove = [menu addItemWithTitle:@"Delete Selected Messages".localized action:@selector(actionDeleteSelected:) keyEquivalent:@""];
        remove.target = self;
        remove.enabled = self.dataSource.selectedMessageIDs.count > 0;
    }

    NSMenuItem *latest = [menu addItemWithTitle:@"Go to Latest Message".localized action:@selector(actionShowLatest:) keyEquivalent:@""];
    latest.target = self;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight(sender.bounds)) inView:sender];
}

- (void)actionToggleSelection:(id)sender {
    [self.dataSource clearActivedCellItem];
    if (self.listView.isSelectable) self.listView.selectionIndexPaths = [NSSet set];
    self.listView.selectable = !self.listView.isSelectable;
}

- (void)actionDeleteSelected:(id)sender {
    NSArray<NSString *> *mids = self.dataSource.selectedMessageIDs;
    if (mids.count == 0) return;

    CHUserDataSource *account = CHLogic.shared.userDataSource;
    [CHRouter.shared showAlertWithTitle:@"Delete selected messages?".localized action:@"Delete".localized handler:^{
        if (account != CHLogic.shared.userDataSource) return;
        if ([CHLogic.shared deleteMessages:mids]) {
            [self actionToggleSelection:nil];
        } else {
            [CHRouter.shared makeToast:@"Could not delete selected messages".localized];
        }
    }];
}

- (void)actionShowLatest:(id)sender {
    if (self.listView.isSelectable) [self actionToggleSelection:nil];
    [self.dataSource reset:NO];
}

- (void)actionInfo:(id)sender {
    [CHRouter.shared routeTo:@"/page/channel/detail" withParams:@{ @"cid": self.model.cid }];
}


@end
