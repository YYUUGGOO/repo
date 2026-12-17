#import "SSCClockView.h"
#import <QuartzCore/QuartzCore.h>

// Margins from the 1920x1080 canvas edges.
static const CGFloat kSideMargin = 90.0;
static const CGFloat kTopMargin = 60.0;
static const CGFloat kBottomMargin = 60.0;
static const CGFloat kLineGap = 8.0;
static const CGFloat kMaxDX = 24.0;
static const CGFloat kMaxDY = 16.0;
static const CGFloat kDateScale = 0.32;

// SFNT feature identifiers for tabular (monospaced) digits.
static const NSInteger kSFNTNumberSpacingType = 6;
static const NSInteger kSFNTMonospacedNumbersSelector = 1;

#pragma mark - Style mapping

static UIFontWeight SSCWeightFor(NSString *key) {
    if ([key isEqualToString:@"ultralight"]) return UIFontWeightUltraLight;
    if ([key isEqualToString:@"thin"]) return UIFontWeightThin;
    if ([key isEqualToString:@"light"]) return UIFontWeightLight;
    if ([key isEqualToString:@"medium"]) return UIFontWeightMedium;
    if ([key isEqualToString:@"semibold"]) return UIFontWeightSemibold;
    if ([key isEqualToString:@"bold"]) return UIFontWeightBold;
    return UIFontWeightRegular;
}

static UIColor *SSCColorFor(NSString *key, CGFloat alpha) {
    CGFloat r = 1, g = 1, b = 1;
    if ([key isEqualToString:@"warmWhite"]) { r = 1.0; g = 0.93; b = 0.82; }
    else if ([key isEqualToString:@"yellow"]) { r = 1.0; g = 0.9; b = 0.2; }
    else if ([key isEqualToString:@"orange"]) { r = 1.0; g = 0.6; b = 0.1; }
    else if ([key isEqualToString:@"red"]) { r = 1.0; g = 0.3; b = 0.3; }
    else if ([key isEqualToString:@"green"]) { r = 0.4; g = 1.0; b = 0.5; }
    else if ([key isEqualToString:@"cyan"]) { r = 0.4; g = 0.95; b = 1.0; }
    else if ([key isEqualToString:@"blue"]) { r = 0.4; g = 0.6; b = 1.0; }
    else if ([key isEqualToString:@"pink"]) { r = 1.0; g = 0.5; b = 0.75; }
    return [UIColor colorWithRed:r green:g blue:b alpha:alpha];
}

// Named families that may be missing on a given tvOS build. Returns nil to mean "use system".
static NSString *SSCNamedFamilyFor(NSString *key) {
    if ([key isEqualToString:@"helveticaNeue"]) return @"Helvetica Neue";
    if ([key isEqualToString:@"avenirNext"]) return @"Avenir Next";
    if ([key isEqualToString:@"georgia"]) return @"Georgia";
    return nil;
}

static UIFontDescriptorSystemDesign SSCDesignFor(NSString *key) {
    if ([key isEqualToString:@"rounded"]) return UIFontDescriptorSystemDesignRounded;
    if ([key isEqualToString:@"serif"]) return UIFontDescriptorSystemDesignSerif;
    if ([key isEqualToString:@"monospaced"]) return UIFontDescriptorSystemDesignMonospaced;
    return nil;
}

// Chooses the font for the settings. Falls back to the system font if a named family is
// not installed or the weight cannot be applied.
static UIFont *SSCFontFor(NSString *family, NSString *weightKey, CGFloat size) {
    UIFontWeight weight = SSCWeightFor(weightKey);
    UIFont *font = nil;

    UIFontDescriptorSystemDesign design = SSCDesignFor(family);
    NSString *named = SSCNamedFamilyFor(family);
    if (design) {
        UIFontDescriptor *base = [[UIFont systemFontOfSize:size weight:weight] fontDescriptor];
        UIFontDescriptor *designed = [base fontDescriptorWithDesign:design];
        if (designed) {
            font = [UIFont fontWithDescriptor:designed size:size];
        }
    } else if (named && [[UIFont familyNames] containsObject:named]) {
        UIFontDescriptor *d = [UIFontDescriptor fontDescriptorWithFontAttributes:@{
            UIFontDescriptorFamilyAttribute: named,
            UIFontDescriptorTraitsAttribute: @{UIFontWeightTrait: @(weight)} }];
        UIFont *candidate = [UIFont fontWithDescriptor:d size:size];
        if ([candidate.familyName isEqualToString:named]) {
            font = candidate;
        }
    }
    return font ?: [UIFont systemFontOfSize:size weight:weight];
}

// Adds tabular digits where the face supports them. Unsupported faces are left unchanged.
static UIFont *SSCTabularFont(UIFont *font) {
    UIFontDescriptor *d = [font.fontDescriptor fontDescriptorByAddingAttributes:@{
        UIFontDescriptorFeatureSettingsAttribute: @[@{
            UIFontFeatureTypeIdentifierKey: @(kSFNTNumberSpacingType),
            UIFontFeatureSelectorIdentifierKey: @(kSFNTMonospacedNumbersSelector) }] }];
    UIFont *tabular = [UIFont fontWithDescriptor:d size:font.pointSize];
    return tabular ?: font;
}

#pragma mark - SSCClockView

@implementation SSCClockView {
    UIView *_container;
    UILabel *_timeLabel;
    UILabel *_dateLabel;
    NSTimer *_timer;
    NSArray *_observerTokens;
    NSInteger _lastMinute;
    BOOL _running;
    BOOL _fadingOut;
    BOOL _tornDown;
}

@synthesize fadingOut = _fadingOut;
@synthesize tornDown = _tornDown;
@synthesize settings = _settings;

- (instancetype)initWithFrame:(CGRect)frame settings:(SSCSettings *)settings {
    self = [super initWithFrame:frame];
    if (!self) {
        return nil;
    }
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    self.backgroundColor = [UIColor clearColor];
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.layer.zPosition = 10000;

    _container = [[UIView alloc] initWithFrame:CGRectZero];
    _container.userInteractionEnabled = NO;
    _container.backgroundColor = [UIColor clearColor];
    _container.layer.shouldRasterize = YES;
    _container.layer.rasterizationScale = [UIScreen mainScreen].scale;
    [self addSubview:_container];

    _timeLabel = [self makeLabel];
    _dateLabel = [self makeLabel];
    [_container addSubview:_timeLabel];
    [_container addSubview:_dateLabel];

    _settings = [settings copy] ?: [SSCSettings defaultSettings];
    [self restyle];
    return self;
}

- (UILabel *)makeLabel {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.numberOfLines = 1;
    label.lineBreakMode = NSLineBreakByClipping;
    label.adjustsFontSizeToFitWidth = NO;
    label.backgroundColor = [UIColor clearColor];
    return label;
}

- (void)dealloc {
    [self stopTimersAndObservers];
}

- (BOOL)canBecomeFocused {
    return NO;
}

- (BOOL)isAccessibilityElement {
    return NO;
}

#pragma mark Settings and layout

- (void)applySettings:(SSCSettings *)settings {
    _settings = [settings copy] ?: [SSCSettings defaultSettings];
    if (!_settings.drift) {
        // Turning drift off returns the clock to its anchor at once, not at the next minute.
        _container.transform = CGAffineTransformIdentity;
    }
    [self restyle];
    [self refreshText];
    [self setNeedsLayout];
    if (_running && !_fadingOut && !_tornDown) {
        [self scheduleNextTick];
    }
}

- (void)restyle {
    SSCSettings *s = _settings;
    CGFloat alpha = (CGFloat)s.opacity / 100.0;
    UIColor *textColor = SSCColorFor(s.color, alpha);

    CGFloat timeSize = (CGFloat)s.fontSize;
    UIFont *timeFont = SSCTabularFont(SSCFontFor(s.fontFamily, s.fontWeight, timeSize));
    UIFont *dateFont = SSCFontFor(s.fontFamily, @"regular", round(timeSize * kDateScale));

    _timeLabel.font = timeFont;
    _dateLabel.font = dateFont;
    _timeLabel.textColor = textColor;
    _dateLabel.textColor = textColor;

    CALayer *layer = _container.layer;
    layer.shadowColor = [UIColor blackColor].CGColor;
    layer.shadowOpacity = s.shadow ? 0.45f : 0.0f;
    layer.shadowRadius = 6.0f;
    layer.shadowOffset = CGSizeMake(0, 2);
}

- (void)refreshText {
    NSLocale *locale = [NSLocale currentLocale];
    NSDate *now = [NSDate date];
    _timeLabel.text = [SSCSettings timeStringForDate:now settings:_settings locale:locale];
    NSString *date = [SSCSettings dateStringForDate:now settings:_settings locale:locale];
    _dateLabel.text = date;
    _dateLabel.hidden = (date == nil);
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self relayout];
}

- (void)relayout {
    SSCSettings *s = _settings;
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    if (width <= 0 || height <= 0) {
        return;
    }

    [_timeLabel sizeToFit];
    CGSize timeSize = [_timeLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    CGSize dateSize = CGSizeZero;
    BOOL hasDate = !_dateLabel.hidden;
    if (hasDate) {
        dateSize = [_dateLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    }

    // Block is measured from the text, so nothing is truncated.
    CGFloat blockWidth = ceil(MAX(timeSize.width, dateSize.width));
    CGFloat timeHeight = ceil(timeSize.height);
    CGFloat dateHeight = hasDate ? ceil(dateSize.height) : 0;
    CGFloat blockHeight = timeHeight + (hasDate ? kLineGap + dateHeight : 0);

    NSString *column = [s.position hasSuffix:@"Left"] ? @"left"
        : ([s.position hasSuffix:@"Right"] ? @"right" : @"center");
    NSString *row = [s.position hasPrefix:@"top"] ? @"top"
        : ([s.position hasPrefix:@"middle"] ? @"middle" : @"bottom");

    CGFloat x;
    if ([column isEqualToString:@"left"]) x = kSideMargin;
    else if ([column isEqualToString:@"right"]) x = width - kSideMargin - blockWidth;
    else x = (width - blockWidth) / 2.0;

    CGFloat y;
    if ([row isEqualToString:@"top"]) y = kTopMargin;
    else if ([row isEqualToString:@"middle"]) y = (height - blockHeight) / 2.0;
    else y = height - kBottomMargin - blockHeight;

    x += (CGFloat)s.offsetX;
    y += (CGFloat)s.offsetY;
    // Keep the whole block on screen whatever the offsets.
    x = MIN(MAX(0, x), MAX(0, width - blockWidth));
    y = MIN(MAX(0, y), MAX(0, height - blockHeight));

    NSTextAlignment alignment = NSTextAlignmentCenter;
    if ([column isEqualToString:@"left"]) alignment = NSTextAlignmentLeft;
    else if ([column isEqualToString:@"right"]) alignment = NSTextAlignmentRight;
    _timeLabel.textAlignment = alignment;
    _dateLabel.textAlignment = alignment;

    // Keep the drift offset while relayouting: lay out at identity, then reapply.
    CGAffineTransform drift = _container.transform;
    _container.transform = CGAffineTransformIdentity;
    _container.frame = CGRectMake(x, y, blockWidth, blockHeight);
    _container.transform = drift;

    CGFloat timeTop = s.dateAboveTime && hasDate ? (dateHeight + kLineGap) : 0;
    CGFloat dateTop = s.dateAboveTime && hasDate ? 0 : (timeHeight + kLineGap);
    _timeLabel.frame = CGRectMake(0, timeTop, blockWidth, timeHeight);
    _dateLabel.frame = CGRectMake(0, dateTop, blockWidth, dateHeight);
}

#pragma mark Timing

- (void)tick {
    if (_tornDown || _fadingOut) {
        return;
    }
    [self refreshText];
    NSInteger minute = (NSInteger)floor([[NSDate date] timeIntervalSince1970] / 60.0);
    if (minute != _lastMinute) {
        // Drift and bring to front once a minute only, even when seconds are shown.
        _lastMinute = minute;
        if (_settings.drift) {
            [self shiftPosition];
        } else {
            _container.transform = CGAffineTransformIdentity;
        }
        [self bringToFront];
    }
    [self scheduleNextTick];
}

- (void)scheduleNextTick {
    [_timer invalidate];
    _timer = nil;
    if (_tornDown || _fadingOut) {
        return;
    }

    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSTimeInterval next = _settings.showSeconds
        ? floor(now) + 1.0
        : floor(now / 60.0) * 60.0 + 60.0;
    NSTimeInterval delay = next - now;
    if (delay < 0.05) delay = 0.05;
    if (delay > 60.0) delay = 60.0;

    __weak SSCClockView *weakSelf = self;
    NSTimer *timer = [NSTimer timerWithTimeInterval:delay repeats:NO block:^(NSTimer *fired) {
        SSCClockView *strongSelf = weakSelf;
        // Never let an exception escape into the run loop of the host process.
        @try {
            [strongSelf tick];
        } @catch (NSException *exception) {
            NSLog(@"[ScreenSaverClock] tick failed: %@", exception);
        }
    }];
    // Common modes keep updating while the run loop is in other modes.
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    _timer = timer;
}

- (void)shiftPosition {
    uint32_t spanX = (uint32_t)(2.0 * kMaxDX) + 1;
    uint32_t spanY = (uint32_t)(2.0 * kMaxDY) + 1;
    CGFloat dx = (CGFloat)arc4random_uniform(spanX) - kMaxDX;
    CGFloat dy = (CGFloat)arc4random_uniform(spanY) - kMaxDY;
    UIView *container = _container;
    CGAffineTransform target = CGAffineTransformMakeTranslation(dx, dy);
    [UIView animateWithDuration:3.0
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ container.transform = target; }
                     completion:nil];
}

- (void)registerObservers {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    NSArray *names = @[NSCurrentLocaleDidChangeNotification,
                       NSSystemTimeZoneDidChangeNotification,
                       NSSystemClockDidChangeNotification];
    __weak SSCClockView *weakSelf = self;
    NSMutableArray *tokens = [NSMutableArray arrayWithCapacity:names.count];
    for (NSString *name in names) {
        id token = [center addObserverForName:name
                                       object:nil
                                        queue:[NSOperationQueue mainQueue]
                                   usingBlock:^(NSNotification *note) {
            SSCClockView *strongSelf = weakSelf;
            if (!strongSelf || strongSelf->_tornDown || strongSelf->_fadingOut) {
                return;
            }
            @try {
                [SSCSettings invalidateFormatterCache];
                [strongSelf refreshText];
                [strongSelf scheduleNextTick];
            } @catch (NSException *exception) {
                NSLog(@"[ScreenSaverClock] locale/clock update failed: %@", exception);
            }
        }];
        [tokens addObject:token];
    }
    _observerTokens = [tokens copy];
}

- (void)stopTimersAndObservers {
    _running = NO;
    [_timer invalidate];
    _timer = nil;
    for (id token in _observerTokens) {
        [[NSNotificationCenter defaultCenter] removeObserver:token];
    }
    _observerTokens = nil;
}

#pragma mark Lifecycle

- (void)startAnimated:(BOOL)animated {
    if (_tornDown || _fadingOut) {
        return;
    }
    _running = YES;
    _lastMinute = (NSInteger)floor([[NSDate date] timeIntervalSince1970] / 60.0);
    [self refreshText];
    [self registerObservers];
    [self scheduleNextTick];

    if (animated) {
        self.alpha = 0.0;
        [UIView animateWithDuration:1.0
                              delay:0.0
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ self.alpha = 1.0; }
                         completion:nil];
    } else {
        self.alpha = 1.0;
    }
}

- (void)bringToFront {
    UIView *superview = self.superview;
    if (superview) {
        [superview bringSubviewToFront:self];
    }
    self.layer.zPosition = 10000;
}

- (void)fadeOutAndRemove {
    if (_fadingOut || _tornDown) {
        return;
    }
    _fadingOut = YES;
    [self stopTimersAndObservers];
    [UIView animateWithDuration:0.4
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self.alpha = 0.0; }
                     completion:^(BOOL finished) {
                         [self teardownNow];
                     }];
}

- (void)teardownNow {
    if (_tornDown) {
        return;
    }
    _tornDown = YES;
    _fadingOut = YES;
    [self stopTimersAndObservers];
    [self removeFromSuperview];
}

@end
