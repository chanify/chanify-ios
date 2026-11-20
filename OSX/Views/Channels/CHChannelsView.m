//
//  CHChannelsView.m
//  OSX
//
//  Created by WizJin on 2021/5/31.
//

#import "CHChannelsView.h"
#import "CHChannelCellView.h"
#import "CHCollectionView.h"
#import "CHScrollView.h"
#import "CHUserDataSource.h"
#import "CHMessageModel.h"
#import "CHMessageSearch.h"
#import "CHPageView.h"
#import "CHRouter+OSX.h"
#import "CHRouter.h"
#import "CHLogic.h"
#import "CHTheme.h"

@interface CHMacMessageSearchPage : CHPageView <NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate>
@property (nonatomic, strong) CHUserDataSource *account;
@property (nonatomic, strong) NSSearchField *field;
@property (nonatomic, strong) NSTableView *table;
@property (nonatomic, strong) NSTextField *status;
@property (nonatomic, strong) NSButton *moreButton;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *results;
@property (nonatomic) NSUInteger revision;
@property (nonatomic) BOOL loading;
@property (nonatomic) BOOL needsRefresh;
@property (nonatomic) BOOL showingFirstPage;
@end

@implementation CHMacMessageSearchPage

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Search messages".localized;
    self.account = CHLogic.shared.userDataSource;
    self.results = [NSMutableArray new];
    self.field = [NSSearchField new];
    self.field.placeholderString = self.title;
    self.field.delegate = self;
    self.field.target = self;
    self.field.action = @selector(refreshSearch:);

    self.table = [NSTableView new];
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"message"];
    column.resizingMask = NSTableColumnAutoresizingMask;
    [self.table addTableColumn:column];
    self.table.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;
    self.table.headerView = nil;
    self.table.rowHeight = 48;
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.target = self;
    self.table.doubleAction = @selector(openResult:);

    NSScrollView *scroll = [NSScrollView new];
    scroll.documentView = self.table;
    scroll.hasVerticalScroller = YES;
    self.status = [NSTextField labelWithString:@""];
    self.moreButton = [NSButton buttonWithTitle:@"Load More".localized target:self action:@selector(loadMore:)];
    self.moreButton.enabled = NO;
    NSButton *open = [NSButton buttonWithTitle:@"Open".localized target:self action:@selector(openResult:)];
    NSStackView *buttons = [NSStackView stackViewWithViews:@[open, self.moreButton]];
    NSStackView *layout = [NSStackView stackViewWithViews:@[self.field, scroll, self.status, buttons]];
    layout.orientation = NSUserInterfaceLayoutOrientationVertical;
    layout.alignment = NSLayoutAttributeLeading;
    layout.edgeInsets = NSEdgeInsetsMake(12, 12, 12, 12);
    layout.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:layout];
    [NSLayoutConstraint activateConstraints:@[
        [layout.topAnchor constraintEqualToAnchor:self.topAnchor],
        [layout.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [layout.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [layout.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.field.widthAnchor constraintEqualToAnchor:layout.widthAnchor constant:-24],
        [scroll.widthAnchor constraintEqualToAnchor:self.field.widthAnchor],
        [self.status.widthAnchor constraintLessThanOrEqualToAnchor:self.field.widthAnchor],
    ]];
    [self.account.messageSearch setHistoryIndexingEnabled:YES];
    if (self.account.messageSearch) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(indexUpdated:)
            name:@"CHMessageSearchDidUpdate" object:self.account.messageSearch];
    }
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.window makeFirstResponder:self.field];
    if (self.field.stringValue.length) [self refreshSearch:nil];
}

- (void)viewDidDisappear:(BOOL)animated {
    ++self.revision;
    self.loading = NO;
    self.needsRefresh = NO;
    [self.account.messageSearch cancelSearch];
    [super viewDidDisappear:animated];
}

- (void)controlTextDidChange:(NSNotification *)notification {
    [self refreshSearch:nil];
}

- (void)refreshSearch:(id)sender {
    [self.account.messageSearch cancelSearch];
    [self.results removeAllObjects];
    [self.table reloadData];
    [self loadPageBefore:nil];
}

- (void)indexUpdated:(NSNotification *)notification {
    if (!self.window || !self.showingFirstPage || !self.field.stringValue.length) return;
    if (self.loading) {
        self.needsRefresh = YES;
    } else {
        [self loadPageBefore:nil];
    }
}

- (void)loadMore:(id)sender {
    [self loadPageBefore:self.results.lastObject[@"mid"]];
}

- (void)loadPageBefore:(NSString *)mid {
    NSUInteger revision = ++self.revision;
    self.showingFirstPage = mid == nil;
    self.loading = NO;
    self.needsRefresh = NO;
    self.moreButton.enabled = NO;
    NSString *query = [self.field.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    self.status.stringValue = @"";
    if (!query.length || self.account != CHLogic.shared.userDataSource) return;
    CHMessageSearch *search = self.account.messageSearch;
    if (!search) {
        self.status.stringValue = @"Message search is unavailable".localized;
        return;
    }
    self.loading = YES;
    __weak typeof(self) weakSelf = self;
    [search search:query before:mid limit:30 completion:^(NSArray<NSDictionary *> *results, BOOL more, BOOL incomplete, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || revision != self.revision || self.account != CHLogic.shared.userDataSource) return;
        self.loading = NO;
        if (error) {
            self.moreButton.enabled = mid != nil;
            self.status.stringValue = @"Search could not finish. Try a longer keyword or try again.".localized;
            return;
        }
        if (!mid) [self.results removeAllObjects];
        [self.results addObjectsFromArray:results];
        [self.table reloadData];
        self.moreButton.enabled = more;
        self.status.stringValue = incomplete ? @"Some messages are not yet searchable".localized
            : (self.results.count ? @"" : @"No matching messages".localized);
        if (self.needsRefresh) [self loadPageBefore:nil];
    }];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return self.results.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSDictionary *result = self.results[row];
    NSString *title = result[@"title"];
    NSString *text = result[@"text"];
    NSString *channel = result[@"channel"];
    NSTextField *label = [NSTextField labelWithString:[NSString stringWithFormat:@"%@\n%@", channel, title.length ? title : text]];
    label.maximumNumberOfLines = 2;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

- (void)openResult:(id)sender {
    NSInteger row = self.table.selectedRow;
    if (row < 0 || row >= (NSInteger)self.results.count || self.account != CHLogic.shared.userDataSource) return;
    NSString *mid = self.results[row][@"mid"];
    CHMessageModel *message = [self.account messageWithMID:mid];
    if (!message.channel.length) {
        self.status.stringValue = @"This message is no longer available".localized;
        return;
    }
    [CHRouter.shared routeTo:@"/page/channel" withParams:@{@"cid": message.channel.base64Code, @"mid": mid, @"show": @"detail"}];
}

@end

static NSString *const cellIdentifier = @"CHChannelCellView";

typedef NSCollectionViewDiffableDataSource<NSString *, CHChannelModel *> CHChannelDataSource;
typedef NSDiffableDataSourceSnapshot<NSString *, CHChannelModel *> CHChannelDiffableSnapshot;

@interface CHChannelsView () <NSCollectionViewDelegate, NSCollectionViewDelegateFlowLayout, CHLogicDelegate>

@property (nonatomic, assign) BOOL showAllChannels;
@property (nonatomic, readonly, strong) CHScrollView *scrollView;
@property (nonatomic, readonly, strong) CHCollectionView *listView;
@property (nonatomic, readonly, strong) CHChannelDataSource *dataSource;
@property (nonatomic, nullable, strong) CHChannelModel *selected;

@end

@implementation CHChannelsView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if (self = [super initWithFrame:frameRect]) {
        _selected = nil;
        _showAllChannels = NO;
        
        CHTheme *theme = CHTheme.shared;
        self.backgroundColor = theme.groupedBackgroundColor;
        self.rightBarButtonItem = [CHBarButtonItem itemWithTitle:@"⋯" target:self action:@selector(actionShowChannelMenu:)];

        NSCollectionViewFlowLayout *layout = [NSCollectionViewFlowLayout new];
        layout.minimumLineSpacing = 1;
        CHCollectionView *listView = [[CHCollectionView alloc] initWithLayout:layout];
        _listView = listView;
        [listView registerClass:CHChannelCellView.class forItemWithIdentifier:cellIdentifier];
        listView.backgroundColor = theme.groupedBackgroundColor;
        listView.allowsMultipleSelection = NO;
        listView.allowsEmptySelection = NO;
        listView.selectable = YES;
        listView.delegate = self;

        CHScrollView *scrollView = [CHScrollView new];
        [self addSubview:(_scrollView = scrollView)];
        scrollView.documentView = listView;
        scrollView.hasVerticalScroller = YES;
        scrollView.hasHorizontalScroller = NO;
        
        @weakify(self);
        _dataSource = [[CHChannelDataSource alloc] initWithCollectionView:listView itemProvider:^NSCollectionViewItem * _Nullable(NSCollectionView * collectionView, NSIndexPath * indexPath, CHChannelModel * model) {
            CHChannelCellView *item = [collectionView makeItemWithIdentifier:cellIdentifier forIndexPath:indexPath];
            if (item != nil) {
                @strongify(self);
                item.model = model;
                item.selected = ([self.selected isEqualTo:model]);
            }
            return item;
        }];
        listView.itemMenu = ^NSMenu *(NSIndexPath *path) {
            @strongify(self);
            CHChannelModel *channel = [self.dataSource itemIdentifierForIndexPath:path];
            return channel ? [self menuForChannel:channel] : nil;
        };
        [CHLogic.shared addDelegate:self];
    }
    return self;
}

- (void)dealloc {
    [CHLogic.shared removeDelegate:self];
}

- (void)layout {
    [super layout];
    self.scrollView.frame = self.bounds;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self reloadData];
}

- (void)reloadData {
    NSArray<CHChannelModel *> *items = [CHLogic.shared.userDataSource loadChannelsIncludeHidden:self.showAllChannels];
    CHChannelDiffableSnapshot *snapshot = [CHChannelDiffableSnapshot new];
    [snapshot appendSectionsWithIdentifiers:@[@"main"]];
    [snapshot appendItemsWithIdentifiers:[items sortedArrayUsingSelector:@selector(channelCompare:)]];
    [self.dataSource applySnapshot:snapshot animatingDifferences:NO];
    [self fixSelectChannel];
}

#pragma mark - NSCollectionViewDelegate
- (void)collectionView:(NSCollectionView *)collectionView didSelectItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths {
    CHChannelModel *item = [self.dataSource itemIdentifierForIndexPath:indexPaths.anyObject];
    if (item != nil && ![item isEqual:self.selected]) {
        _selected = item;
        [CHRouter.shared routeTo:@"/page/channel" withParams:@{ @"cid": item.cid, @"show": @"detail" }];
    }
}

#pragma mark - NSCollectionViewDelegateFlowLayout
- (NSSize)collectionView:(NSCollectionView *)collectionView layout:(NSCollectionViewLayout*)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    return CGSizeMake(collectionView.safeAreaRect.size.width, 60);
}

#pragma mark - CHLogicDelegate
- (void)logicChannelUpdated:(NSString *)cid {
    CHChannelModel *chan =  [CHLogic.shared.userDataSource channelWithCID:cid];
    if (chan != nil) {
        [self reloadData];
        //CHChannelDiffableSnapshot *snapshot = self.dataSource.snapshot;
        //[snapshot reloadItemsWithIdentifiers:@[chan]];
        //[self.dataSource applySnapshot:snapshot animatingDifferences:NO];
    }
}

- (void)logicChannelsUpdated:(NSArray<NSString *> *)cids {
    [self reloadData];
}

- (void)logicChannelListUpdated:(NSArray<NSString *> *)cids {
    [self reloadData];
}

- (void)logicMessagesUpdated:(NSArray<NSString *> *)mids {
    CHUserDataSource *usrDS = CHLogic.shared.userDataSource;
    CHChannelDiffableSnapshot *snapshot = self.dataSource.snapshot;
    NSArray<CHChannelModel *> *items = [snapshot itemIdentifiersInSectionWithIdentifier:@"main"];
    if (!items.count) return;
    NSHashTable *reloadItems = [NSHashTable weakObjectsHashTable];
    for (NSString *mid in mids) {
        CHMessageModel *model = [usrDS messageWithMID:mid];
        NSString *cid = model.channel.base64Code;
        for (CHChannelModel *c in items) {
            if ([c.cid isEqualToString:cid]) {
                c.mid = mid;
                [reloadItems addObject:c];
                break;
            }
        }
    }
    if (reloadItems.count != 1 || reloadItems.anyObject != items.firstObject) {
        // TODO: sort items
        [snapshot deleteSectionsWithIdentifiers:@[@"main"]];
        [snapshot appendSectionsWithIdentifiers:@[@"main"]];
        [snapshot appendItemsWithIdentifiers:[items sortedArrayUsingSelector:@selector(channelCompare:)]];
    }
    [snapshot reloadItemsWithIdentifiers:reloadItems.allObjects];
    [self.dataSource applySnapshot:snapshot animatingDifferences:NO];
    [self fixSelectChannel];
}

#pragma mark - Action Methods
- (void)actionShowChannelMenu:(NSButton *)sender {
    NSMenu *menu = [NSMenu new];
    [menu addItemWithTitle:@"New Channel".localized action:@selector(actionAddChannel:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"Search messages".localized action:@selector(actionSearch:) keyEquivalent:@""].target = self;
    NSMenuItem *hidden = [menu addItemWithTitle:@"Show Hidden Channels".localized action:@selector(actionToggleHidden:) keyEquivalent:@""];
    hidden.target = self;
    hidden.state = self.showAllChannels ? NSControlStateValueOn : NSControlStateValueOff;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight(sender.bounds)) inView:sender];
}

- (NSMenu *)menuForChannel:(CHChannelModel *)channel {
    NSMenu *menu = [NSMenu new];
    NSMenuItem *details = [menu addItemWithTitle:@"Channel Details".localized action:@selector(openChannelDetails:) keyEquivalent:@""];
    details.target = self;
    details.representedObject = channel.cid;
    BOOL hidden = [CHLogic.shared.userDataSource channelIsHidden:channel.cid];
    NSMenuItem *toggle = [menu addItemWithTitle:(hidden ? @"Show Channel".localized : @"Hide Channel".localized)
        action:@selector(toggleChannel:) keyEquivalent:@""];
    toggle.target = self;
    toggle.representedObject = channel.cid;
    return menu;
}

- (void)openChannelDetails:(NSMenuItem *)sender {
    [CHRouter.shared routeTo:@"/page/channel/detail" withParams:@{@"cid": sender.representedObject, @"show": @"detail"}];
}

- (void)toggleChannel:(NSMenuItem *)sender {
    NSString *cid = sender.representedObject;
    CHLogic *logic = CHLogic.shared;
    [logic updateChannelHidden:![logic.userDataSource channelIsHidden:cid] cid:cid];
}

- (void)actionSearch:(id)sender {
    [CHRouter.shared pushViewController:[CHMacMessageSearchPage new] animated:YES];
}

- (void)actionToggleHidden:(id)sender {
    self.showAllChannels = !self.showAllChannels;
    [self reloadData];
}

- (void)actionAddChannel:(id)sender {
    [CHRouter.shared routeTo:@"/page/channel/new" withParams:@{ @"show": @"present" }];
}

#pragma mark - Private Methods
- (void)fixSelectChannel {
    if (self.selected != nil && [self.dataSource indexPathForItemIdentifier:self.selected] == nil) {
        _selected = nil;
        self.listView.selectionIndexPaths = [NSSet set];
    }
    if (self.listView.selectionIndexes.count <= 0 && self.dataSource.snapshot.numberOfItems > 0) {
        if (self.selected != nil) {
            NSIndexPath *indexPath = [self.dataSource indexPathForItemIdentifier:self.selected];
            if (indexPath == nil) {
                _selected = nil;
            } else {
                NSSet<NSIndexPath *> *indexPaths = [NSSet setWithObject:indexPath];
                [self.listView selectItemsAtIndexPaths:indexPaths scrollPosition:NSCollectionViewScrollPositionNone];
            }
        }
        if (self.selected == nil) {
            NSIndexPath *indexPath = [NSIndexPath indexPathForItem:0 inSection:0];
            NSSet<NSIndexPath *> *indexPaths = [NSSet setWithObject:indexPath];
            [self.listView selectItemsAtIndexPaths:indexPaths scrollPosition:NSCollectionViewScrollPositionNone];
            [self collectionView:self.listView didSelectItemsAtIndexPaths:indexPaths];
        }
    }
}


@end
