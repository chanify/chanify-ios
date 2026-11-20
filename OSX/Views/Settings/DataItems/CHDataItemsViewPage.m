#import "CHDataItemsViewPage.h"
#import "CHWebCacheManager.h"
#import "CHWebLinkManager.h"
#import "CHRouter+OSX.h"

@interface CHDataItemsViewPage () <NSTableViewDataSource, NSTableViewDelegate, CHWebCacheManagerDelegate>
@property (nonatomic, weak) CHWebCacheManager *manager;
@property (nonatomic, strong) NSTableView *table;
@property (nonatomic, strong) NSMutableArray<NSURL *> *items;
@property (nonatomic, strong, nullable) NSDirectoryEnumerator<NSURL *> *enumerator;
@property (nonatomic, strong) NSButton *more;
@end

@implementation CHDataItemsViewPage

- (instancetype)initWithTitle:(NSString *)title manager:(CHWebCacheManager *)manager {
    if (self = [super init]) {
        self.title = title;
        _manager = manager;
        _items = [NSMutableArray new];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.table = [NSTableView new];
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"name"];
    column.resizingMask = NSTableColumnAutoresizingMask;
    [self.table addTableColumn:column];
    self.table.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;
    self.table.headerView = nil;
    self.table.delegate = self;
    self.table.dataSource = self;
    self.table.target = self;
    self.table.doubleAction = @selector(openItem:);

    NSScrollView *scroll = [NSScrollView new];
    scroll.documentView = self.table;
    scroll.hasVerticalScroller = YES;
    NSButton *open = [NSButton buttonWithTitle:@"Open".localized target:self action:@selector(openItem:)];
    NSButton *remove = [NSButton buttonWithTitle:@"Delete Cached Item".localized target:self action:@selector(removeItem:)];
    self.more = [NSButton buttonWithTitle:@"Load More".localized target:self action:@selector(loadMore:)];
    NSStackView *buttons = [NSStackView stackViewWithViews:@[open, remove, self.more]];
    NSStackView *stack = [NSStackView stackViewWithViews:@[scroll, buttons]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.edgeInsets = NSEdgeInsetsMake(12, 12, 12, 12);
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [scroll.widthAnchor constraintEqualToAnchor:stack.widthAnchor constant:-24],
    ]];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.manager addDelegate:self];
    [self.items removeAllObjects];
    self.enumerator = self.manager.fileEnumerator;
    [self loadMore:nil];
}

- (void)viewDidDisappear:(BOOL)animated {
    [self.manager removeDelegate:self];
    [super viewDidDisappear:animated];
}

- (void)loadMore:(id)sender {
    NSUInteger remaining = 50;
    while (remaining > 0) {
        NSURL *url = self.enumerator.nextObject;
        if (!url) {
            self.enumerator = nil;
            break;
        }
        NSNumber *regular = nil;
        if ([url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil] && regular.boolValue) {
            [self.items addObject:url];
            --remaining;
        }
    }
    self.more.enabled = self.enumerator != nil;
    [self.table reloadData];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return self.items.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSURL *url = self.items[row];
    NSDictionary *info = [self.manager infoWithURL:url];
    NSString *title = info[@"title"];
    NSString *link = [info[@"link"] description];
    return [NSTextField labelWithString:(title.length ? title : (link.length ? link : url.lastPathComponent))];
}

- (NSURL *)selectedURL {
    NSInteger row = self.table.selectedRow;
    return row >= 0 && row < (NSInteger)self.items.count ? self.items[row] : nil;
}

- (void)openItem:(id)sender {
    NSURL *url = [self selectedURL];
    if (!url) return;
    if ([self.manager isKindOfClass:CHWebLinkManager.class]) {
        id value = [self.manager infoWithURL:url][@"link"];
        NSURL *link = [value isKindOfClass:NSURL.class] ? value : ([value isKindOfClass:NSString.class] ? [NSURL URLWithString:value] : nil);
        if (link.host.length && [@[@"http", @"https"] containsObject:link.scheme.lowercaseString]) {
            [[NSWorkspace sharedWorkspace] openURL:link];
        } else {
            [CHRouter.shared makeToast:@"Link unavailable".localized];
        }
    } else {
        [CHRouter.shared routeTo:@"/action/previewfile" withParams:@{@"url": url}];
    }
}

- (void)removeItem:(id)sender {
    NSURL *url = [self selectedURL];
    CHWebCacheManager *manager = self.manager;
    if (!url || !manager) return;
    [CHRouter.shared showAlertWithTitle:@"Delete this cached item?".localized action:@"Delete".localized handler:^{
        [manager removeWithURLs:@[url]];
    }];
}

- (void)webCacheAllocatedFileSizeChanged:(CHWebCacheManager *)manager {
    if (manager != self.manager) return;
    NSIndexSet *missing = [self.items indexesOfObjectsPassingTest:^BOOL(NSURL *item, NSUInteger index, BOOL *stop) {
        return ![NSFileManager.defaultManager fileExistsAtPath:item.path];
    }];
    [self.items removeObjectsAtIndexes:missing];
    [self.table reloadData];
}

@end
