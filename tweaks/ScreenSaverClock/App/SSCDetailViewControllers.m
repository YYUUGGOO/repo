#import "SSCDetailViewControllers.h"
#import "SSCSettingsStore.h"
#import "SSCTheme.h"
#import "SSCValueCell.h"
#import "../Shared/SSCSettings.h"

static void SSCShowAlert(UIViewController *host, NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [host presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Option list

@implementation SSCOptionListViewController {
    NSString *_key;
    NSArray<NSDictionary<NSString *, NSString *> *> *_options;
}

- (instancetype)initWithKey:(NSString *)key title:(NSString *)title {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _key = [key copy];
        _options = [SSCSettings optionsForKey:key];
        self.title = title;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[SSCValueCell class] forCellReuseIdentifier:@"option"];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _options.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"option" forIndexPath:indexPath];
    NSDictionary *option = _options[indexPath.row];
    cell.textLabel.text = option[@"title"];
    NSString *current = [[[SSCSettingsStore sharedStore] settings] valueForKey:_key];
    cell.accessoryType = [option[@"key"] isEqualToString:current] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *value = _options[indexPath.row][@"key"];
    NSString *key = _key;
    NSError *error = nil;
    BOOL ok = [[SSCSettingsStore sharedStore] updateWithBlock:^(SSCSettings *s) {
        [s setValue:value forKey:key];
    } error:&error];
    if (!ok) {
        SSCShowAlert(self, @"Could not save", error.localizedDescription ?: @"Unknown error.");
        return;
    }
    [self.navigationController popViewControllerAnimated:YES];
}

@end

#pragma mark - Stepper

@implementation SSCStepperViewController {
    NSString *_key;
    NSString *_unit;
    NSInteger _min;
    NSInteger _max;
    NSInteger _step;
    UILabel *_valueLabel;
    UIButton *_minus;
    UIButton *_plus;
}

- (instancetype)initWithKey:(NSString *)key title:(NSString *)title min:(NSInteger)min max:(NSInteger)max step:(NSInteger)step unit:(NSString *)unit {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _key = [key copy];
        _unit = [unit copy] ?: @"";
        _min = min;
        _max = max;
        _step = step;
        self.title = title;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SSCBackgroundColor();

    _valueLabel = [[UILabel alloc] init];
    _valueLabel.font = [UIFont monospacedDigitSystemFontOfSize:96 weight:UIFontWeightLight];
    _valueLabel.textAlignment = NSTextAlignmentCenter;
    _valueLabel.textColor = [UIColor labelColor];
    [self.view addSubview:_valueLabel];

    _minus = [UIButton buttonWithType:UIButtonTypeSystem];
    [_minus setTitle:@"−" forState:UIControlStateNormal];
    _minus.titleLabel.font = [UIFont systemFontOfSize:60 weight:UIFontWeightRegular];
    [_minus addTarget:self action:@selector(decrement) forControlEvents:UIControlEventPrimaryActionTriggered];
    [self.view addSubview:_minus];

    _plus = [UIButton buttonWithType:UIButtonTypeSystem];
    [_plus setTitle:@"+" forState:UIControlStateNormal];
    _plus.titleLabel.font = [UIFont systemFontOfSize:60 weight:UIFontWeightRegular];
    [_plus addTarget:self action:@selector(increment) forControlEvents:UIControlEventPrimaryActionTriggered];
    [self.view addSubview:_plus];

    [self refreshValue];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat cx = CGRectGetMidX(b);
    CGFloat cy = CGRectGetMidY(b);
    _valueLabel.frame = CGRectMake(0, cy - 150, b.size.width, 130);
    _minus.frame = CGRectMake(cx - 260, cy + 20, 200, 120);
    _plus.frame = CGRectMake(cx + 60, cy + 20, 200, 120);
}

- (void)refreshValue {
    NSInteger value = [[[[SSCSettingsStore sharedStore] settings] valueForKey:_key] integerValue];
    _valueLabel.text = [NSString stringWithFormat:@"%ld%@", (long)value, _unit];
    _minus.enabled = value > _min;
    _plus.enabled = value < _max;
}

- (void)changeBy:(NSInteger)delta {
    NSInteger current = [[[[SSCSettingsStore sharedStore] settings] valueForKey:_key] integerValue];
    NSInteger next = MIN(_max, MAX(_min, current + delta));
    NSString *key = _key;
    NSError *error = nil;
    BOOL ok = [[SSCSettingsStore sharedStore] updateWithBlock:^(SSCSettings *s) {
        [s setValue:@(next) forKey:key];
    } error:&error];
    if (!ok) {
        SSCShowAlert(self, @"Could not save", error.localizedDescription ?: @"Unknown error.");
    }
    [self refreshValue];
}

- (void)increment {
    [self changeBy:_step];
}

- (void)decrement {
    [self changeBy:-_step];
}

@end

#pragma mark - Custom date pattern

@implementation SSCTextEntryViewController {
    UITextField *_field;
    UILabel *_sample;
    UILabel *_hint;
    UIButton *_save;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Custom pattern";
    self.view.backgroundColor = SSCBackgroundColor();

    _field = [[UITextField alloc] init];
    _field.borderStyle = UITextBorderStyleRoundedRect;
    _field.font = [UIFont monospacedSystemFontOfSize:36 weight:UIFontWeightRegular];
    _field.placeholder = @"EEE d MMM yyyy";
    _field.text = [[[SSCSettingsStore sharedStore] settings] customDateFormat];
    _field.autocorrectionType = UITextAutocorrectionTypeNo;
    _field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    [_field addTarget:self action:@selector(textChanged) forControlEvents:UIControlEventEditingChanged];
    [self.view addSubview:_field];

    _sample = [[UILabel alloc] init];
    _sample.font = [UIFont systemFontOfSize:34 weight:UIFontWeightRegular];
    _sample.textColor = [UIColor secondaryLabelColor];
    _sample.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_sample];

    _hint = [[UILabel alloc] init];
    _hint.numberOfLines = 0;
    _hint.font = [UIFont systemFontOfSize:28 weight:UIFontWeightRegular];
    _hint.textColor = [UIColor secondaryLabelColor];
    _hint.text = @"Letters: y year, M month, d day, E weekday, H hour (24h), h hour (12h), m minute, s second, a AM/PM. Up to 64 characters.";
    [self.view addSubview:_hint];

    _save = [UIButton buttonWithType:UIButtonTypeSystem];
    [_save setTitle:@"Save" forState:UIControlStateNormal];
    _save.titleLabel.font = [UIFont systemFontOfSize:34 weight:UIFontWeightMedium];
    [_save addTarget:self action:@selector(save) forControlEvents:UIControlEventPrimaryActionTriggered];
    [self.view addSubview:_save];

    [self textChanged];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    _field.frame = CGRectMake(40, 40, w - 80, 90);
    _sample.frame = CGRectMake(40, 150, w - 80, 60);
    _hint.frame = CGRectMake(40, 240, w - 80, 160);
    _save.frame = CGRectMake(40, 430, 240, 90);
}

- (NSString *)sampleFor:(NSString *)pattern {
    SSCSettings *s = [[[SSCSettingsStore sharedStore] settings] copy];
    s.dateFormat = @"custom";
    s.customDateFormat = pattern;
    return [SSCSettings dateStringForDate:[NSDate date] settings:s locale:[NSLocale currentLocale]] ?: @"";
}

- (void)textChanged {
    NSString *text = _field.text ?: @"";
    if (text.length > (NSUInteger)SSCCustomDateMaxLength) {
        text = [text substringToIndex:(NSUInteger)SSCCustomDateMaxLength];
        _field.text = text;
    }
    _sample.text = text.length ? [NSString stringWithFormat:@"Sample: %@", [self sampleFor:text]] : @"Empty pattern: the default is used";
}

- (void)save {
    NSString *text = [_field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0 || text.length > (NSUInteger)SSCCustomDateMaxLength) {
        SSCShowAlert(self, @"Invalid pattern", @"Enter 1 to 64 characters.");
        return;
    }
    NSError *error = nil;
    BOOL ok = [[SSCSettingsStore sharedStore] updateWithBlock:^(SSCSettings *s) {
        s.customDateFormat = text;
        s.dateFormat = @"custom";
    } error:&error];
    if (!ok) {
        SSCShowAlert(self, @"Could not save", error.localizedDescription ?: @"Unknown error.");
        return;
    }
    [self.navigationController popViewControllerAnimated:YES];
}

@end
