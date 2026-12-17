#import <UIKit/UIKit.h>

// Adaptive background for light and dark appearance. UIColor.systemBackgroundColor is
// unavailable on tvOS, so this is built from a dynamic provider instead.
static inline UIColor *SSCBackgroundColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:0.08 alpha:1.0]
            : [UIColor colorWithWhite:0.94 alpha:1.0];
    }];
}
