#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// Runs once SpringBoard has finished launching.
%hook SpringBoard

- (void)applicationDidFinishLaunching:(UIApplication *)application {
    %orig;
    NSLog(@"[HelloiOS] loaded");
}

%end
