//
//  CHMessageCellView.m
//  Chanify
//
//  Created by WizJin on 2021/4/15.
//

#import "CHMessageCellView.h"
#if TARGET_OS_OSX
#import "CHTheme.h"
#endif
#import "CHMsgCellConfiguration.h"

@implementation CHMessageCellView

#if TARGET_OS_OSX
- (void)setSelected:(BOOL)selected {
    [super setSelected:selected];
    [self.view setBackgroundColor:(selected ? CHTheme.shared.selectedCellBackgroundColor : nil)];
}
#endif

- (void)updateConfigurationUsingState:(CHCellConfigurationState *)state {
    [super updateConfigurationUsingState:state];
    if ([self.contentView isKindOfClass:CHMsgCellContentView.class]) {
        [(CHMsgCellContentView *)self.contentView updateConfigurationUsingState:state];
    }
}


@end
