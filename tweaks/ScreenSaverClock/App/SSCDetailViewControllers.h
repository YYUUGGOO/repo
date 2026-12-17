#import <UIKit/UIKit.h>

// Option list: one row per allowed value of an enumerated setting.
@interface SSCOptionListViewController : UITableViewController
- (instancetype)initWithKey:(NSString *)key title:(NSString *)title;
@end

// -/+ stepper for a numeric setting, clamped and snapped by the settings parser.
@interface SSCStepperViewController : UIViewController
- (instancetype)initWithKey:(NSString *)key title:(NSString *)title min:(NSInteger)min max:(NSInteger)max step:(NSInteger)step unit:(NSString *)unit;
@end

// Free-text custom date pattern with a live sample. Limited to 64 characters.
@interface SSCTextEntryViewController : UIViewController
@end
