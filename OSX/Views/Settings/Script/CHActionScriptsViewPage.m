#import "CHActionScriptsViewPage.h"
#import "CHFormView.h"
#import "CHLogic.h"
#import "CHRouter.h"
#import "CHScriptModel.h"
#import "CHUserDataSource.h"

@interface CHActionScriptsViewPage () <CHLogicDelegate>
@property (nonatomic, strong) CHFormView *formView;
@end

@implementation CHActionScriptsViewPage

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Action Scripts".localized;
    self.rightBarButtonItem = [CHBarButtonItem itemWithIcon:@"plus" target:self action:@selector(createScript:)];
    self.formView = [[CHFormView alloc] initWithFrame:self.bounds];
    self.formView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self addSubview:self.formView];
    [CHLogic.shared addDelegate:self];
    [self reloadScripts];
}

- (void)dealloc {
    [CHLogic.shared removeDelegate:self];
}

- (void)logicScriptListUpdated:(NSArray<NSString *> *)names {
    [self reloadScripts];
}

- (void)reloadScripts {
    CHForm *form = [CHForm formWithTitle:self.title];
    CHFormSection *section = [CHFormSection section];
    [form addFormSection:section];
    __weak typeof(self) weakSelf = self;
    for (CHScriptModel *script in [CHLogic.shared.userDataSource loadScripts]) {
        CHFormValueItem *item = [CHFormValueItem itemWithName:script.name title:script.name value:script.type.localized];
        item.action = ^(CHFormItem *sender) {
            CHScriptModel *current = [CHLogic.shared.userDataSource scriptWithName:script.name];
            if (current) [weakSelf editScript:current];
        };
        [section addFormItem:item];
    }
    self.formView.form = form;
}

- (void)createScript:(id)sender {
    [self editScript:nil];
}

- (void)editScript:(CHScriptModel *)script {
    CHUserDataSource *account = CHLogic.shared.userDataSource;
    NSAlert *editor = [NSAlert new];
    editor.messageText = script ? @"Edit Script".localized : @"New Script".localized;
    [editor addButtonWithTitle:@"Save".localized];
    [editor addButtonWithTitle:@"Cancel".localized];
    if (script) [editor addButtonWithTitle:@"Delete".localized];

    NSTextField *name = [NSTextField textFieldWithString:script.name ?: @""];
    name.placeholderString = @"Name".localized;
    name.editable = script == nil;
    NSPopUpButton *type = [NSPopUpButton new];
    [type addItemsWithTitles:@[@"action".localized, @"module".localized]];
    [type selectItemAtIndex:[script.type isEqualToString:@"module"] ? 1 : 0];
    type.enabled = script == nil;

    NSTextView *body = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 420, 166)];
    body.autoresizingMask = NSViewWidthSizable;
    body.verticallyResizable = YES;
    body.textContainer.widthTracksTextView = YES;
    body.richText = NO;
    body.automaticQuoteSubstitutionEnabled = NO;
    body.automaticDashSubstitutionEnabled = NO;
    body.font = [NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular];
    body.string = script.content ?: @"";
    NSScrollView *scroll = [NSScrollView new];
    scroll.documentView = body;
    scroll.hasVerticalScroller = YES;
    scroll.borderType = NSBezelBorder;
    NSStackView *stack = [NSStackView stackViewWithViews:@[name, type, scroll]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.frame = NSMakeRect(0, 0, 420, 230);
    [NSLayoutConstraint activateConstraints:@[
        [name.widthAnchor constraintEqualToConstant:420],
        [scroll.widthAnchor constraintEqualToAnchor:name.widthAnchor],
        [scroll.heightAnchor constraintEqualToConstant:166],
    ]];
    editor.accessoryView = stack;
    [editor beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (account != CHLogic.shared.userDataSource) return;
        if (result == NSAlertFirstButtonReturn) {
            BOOL saved = NO;
            if (script) {
                saved = [CHLogic.shared updateScript:script.name content:body.string];
            } else {
                NSString *title = [name.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                CHScriptModel *model = [CHScriptModel modelWithName:title type:(type.indexOfSelectedItem ? @"module" : @"action") lastupdate:NSDate.now];
                model.content = body.string;
                saved = title.length > 0 && [CHLogic.shared insertScript:model];
            }
            if (!saved) [CHRouter.shared makeToast:@"Could not save script".localized];
        } else if (result == NSAlertThirdButtonReturn && script) {
            [CHRouter.shared showAlertWithTitle:@"Delete this script?".localized action:@"Delete".localized handler:^{
                if (account == CHLogic.shared.userDataSource && ![CHLogic.shared deleteScript:script.name]) {
                    [CHRouter.shared makeToast:@"Could not delete script".localized];
                }
            }];
        }
    }];
}

@end
