#import "SSCAppDelegate.h"
#import "SSCRootViewController.h"
#import "SSCSettingsStore.h"

@implementation SSCAppDelegate

// No scene manifest: the app uses a single window owned by the app delegate.
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [SSCSettingsStore sharedStore];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [[SSCRootViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}

@end
