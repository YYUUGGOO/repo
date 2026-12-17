#import "SSCValueCell.h"

@implementation SSCValueCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    // Value1 style guarantees a detailTextLabel. The default style has none, so values never show.
    self = [super initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:reuseIdentifier];
    if (self) {
        self.detailTextLabel.numberOfLines = 1;
        self.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        self.detailTextLabel.textAlignment = NSTextAlignmentRight;
        self.textLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    CGFloat height = self.contentView.bounds.size.height;
    CGFloat margin = 20.0;
    CGFloat gap = 24.0;

    UILabel *detail = self.detailTextLabel;
    CGFloat maxDetail = floor((width - 2 * margin) * 0.5);
    CGFloat detailWidth = 0;
    if (detail.text.length > 0) {
        CGFloat wanted = ceil([detail sizeThatFits:CGSizeMake(CGFLOAT_MAX, height)].width);
        detailWidth = MIN(wanted, maxDetail);
    }
    CGFloat detailX = width - margin - detailWidth;
    detail.frame = CGRectMake(detailX, 0, detailWidth, height);

    CGFloat titleRight = detail.text.length > 0 ? detailX - gap : width - margin;
    self.textLabel.frame = CGRectMake(margin, 0, MAX(0, titleRight - margin), height);
}

@end
