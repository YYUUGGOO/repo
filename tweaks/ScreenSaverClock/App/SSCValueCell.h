#import <UIKit/UIKit.h>

// Title on the left, current value on the right. The value is capped at half the cell width,
// so a long custom pattern is truncated at the tail and never shrinks the title.
@interface SSCValueCell : UITableViewCell
@end
