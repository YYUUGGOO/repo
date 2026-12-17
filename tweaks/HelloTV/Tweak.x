#import <Foundation/Foundation.h>

// Loads into PineBoard (the tvOS home screen process). Only a constructor is used
// because the PineBoard class names are not in the public SDK, and this sample
// must not invent them.
%ctor {
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
    NSLog(@"[HelloTV] loaded in %@", bundleID);
}
