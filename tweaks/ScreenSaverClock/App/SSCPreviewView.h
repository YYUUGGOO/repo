#import <UIKit/UIKit.h>
#import "../Shared/SSCSettings.h"

// Shows the clock on a 1920x1080 canvas scaled to fit, with the area where Apple's own
// description text appears marked at the bottom left.
@interface SSCPreviewView : UIView
- (void)applySettings:(SSCSettings *)settings;
@end
