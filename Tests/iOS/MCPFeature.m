#import "CHFeature.h"

// Run on an iOS simulator with the app's Base and zh-Hans .lproj paths.
int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc != 3 || [CHFeature featureIconWithName:@"mcp"] == nil) {
            return 1;
        }
        NSArray *labels = @[@"MCP support", @"支持 MCP"];
        for (int i = 1; i < argc; i++) {
            NSBundle *bundle = [NSBundle bundleWithPath:[NSString stringWithUTF8String:argv[i]]];
            NSString *title = [bundle localizedStringForKey:@"mcp" value:@"" table:nil];
            if (![title isEqualToString:labels[i - 1]]) {
                return 1;
            }
        }
        return 0;
    }
}
