// SSCClockView: the clock overlay. Used by the tweak (over the screensaver) and by the
// settings app (preview), so both render identically. Public UIKit API only.
#import <UIKit/UIKit.h>
#import "SSCSettings.h"

NS_ASSUME_NONNULL_BEGIN

@interface SSCClockView : UIView

@property (nonatomic, readonly) BOOL fadingOut;
@property (nonatomic, readonly) BOOL tornDown;
@property (nonatomic, copy, readonly) SSCSettings *settings;

- (instancetype)initWithFrame:(CGRect)frame settings:(SSCSettings *)settings;

// Relayout, restyle and refresh text for new settings. Safe to call at any time.
- (void)applySettings:(SSCSettings *)settings;

// Starts the minute/second timer and locale/time-zone/clock observers. Fades in over 1 s
// when animated is YES.
- (void)startAnimated:(BOOL)animated;

// Stops timers and observers, fades out over 0.4 s, then removes the view. Only this
// instance is removed, so a new overlay created in the meantime is untouched.
- (void)fadeOutAndRemove;

// Stops everything and removes the view immediately.
- (void)teardownNow;

// Keeps the overlay above the scene view.
- (void)bringToFront;

@end

NS_ASSUME_NONNULL_END
