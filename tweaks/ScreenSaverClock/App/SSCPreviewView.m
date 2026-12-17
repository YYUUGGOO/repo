#import "SSCPreviewView.h"
#import "../Shared/SSCClockView.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kCanvasWidth = 1920.0;
static const CGFloat kCanvasHeight = 1080.0;

@implementation SSCPreviewView {
    UIView *_canvas;
    CAGradientLayer *_gradient;
    UIView *_appleArea;
    CAShapeLayer *_appleBorder;
    UILabel *_appleLabel;
    SSCClockView *_clock;
    UILabel *_offLabel;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) {
        return nil;
    }
    self.clipsToBounds = YES;

    _canvas = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kCanvasWidth, kCanvasHeight)];
    _canvas.backgroundColor = [UIColor clearColor];

    _gradient = [CAGradientLayer layer];
    _gradient.colors = @[
        (id)[UIColor colorWithWhite:0.10 alpha:1].CGColor,
        (id)[UIColor colorWithWhite:0.28 alpha:1].CGColor,
    ];
    _gradient.startPoint = CGPointMake(0.5, 0);
    _gradient.endPoint = CGPointMake(0.5, 1);
    [_canvas.layer insertSublayer:_gradient atIndex:0];

    // Approximate area of the screen saver's description text (bottom left).
    _appleArea = [[UIView alloc] initWithFrame:CGRectMake(90, 780, 900, 220)];
    _appleArea.backgroundColor = [UIColor clearColor];
    _appleBorder = [CAShapeLayer layer];
    _appleBorder.fillColor = [UIColor colorWithWhite:1 alpha:0.06].CGColor;
    _appleBorder.strokeColor = [UIColor colorWithWhite:1 alpha:0.5].CGColor;
    _appleBorder.lineDashPattern = @[@12, @8];
    _appleBorder.lineWidth = 3;
    [_appleArea.layer addSublayer:_appleBorder];
    _appleLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 16, 860, 40)];
    _appleLabel.text = @"Apple's description text (approximate area)";
    _appleLabel.font = [UIFont systemFontOfSize:28 weight:UIFontWeightRegular];
    _appleLabel.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    [_appleArea addSubview:_appleLabel];
    [_canvas addSubview:_appleArea];

    _clock = [[SSCClockView alloc] initWithFrame:_canvas.bounds settings:[SSCSettings defaultSettings]];
    [_canvas addSubview:_clock];
    [_clock startAnimated:NO];

    _offLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 440, kCanvasWidth, 200)];
    _offLabel.text = @"Clock is turned off";
    _offLabel.textAlignment = NSTextAlignmentCenter;
    _offLabel.font = [UIFont systemFontOfSize:60 weight:UIFontWeightLight];
    _offLabel.textColor = [UIColor colorWithWhite:1 alpha:0.7];
    _offLabel.hidden = YES;
    [_canvas addSubview:_offLabel];

    [self addSubview:_canvas];
    return self;
}

- (void)dealloc {
    // SSCClockView stops its own timers on teardown; the preview only needs to remove it.
    [_clock teardownNow];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat scale = MIN(self.bounds.size.width / kCanvasWidth, self.bounds.size.height / kCanvasHeight);
    _canvas.transform = CGAffineTransformIdentity;
    _canvas.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    _canvas.transform = CGAffineTransformMakeScale(scale, scale);

    _gradient.frame = _canvas.bounds;
    CGRect area = _appleArea.bounds;
    _appleBorder.frame = area;
    _appleBorder.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(area, 1.5, 1.5) cornerRadius:16].CGPath;
}

- (void)applySettings:(SSCSettings *)settings {
    [_clock applySettings:settings];
    _clock.hidden = !settings.enabled;
    _offLabel.hidden = settings.enabled;
}

@end
