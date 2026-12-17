#import "SSCSettingsListViewController.h"
#import "SSCDetailViewControllers.h"
#import "SSCSettingsStore.h"
#import "SSCValueCell.h"
#import "SSCTheme.h"
#import "../Shared/SSCSettings.h"

static NSString *const kCellID = @"SSCSettingCell";

// Row kinds: switch (toggles in place), option (list), stepper, text, action.
static NSDictionary *SSCRow(NSString *title, NSString *key, NSString *kind) {
    return @{@"title": title, @"key": key, @"kind": kind};
}

static NSDictionary *SSCStepperRow(NSString *title, NSString *key, NSInteger min, NSInteger max, NSInteger step, NSString *unit) {
    return @{@"title": title, @"key": key, @"kind": @"stepper",
             @"min": @(min), @"max": @(max), @"step": @(step), @"unit": unit};
}

@implementation SSCSettingsListViewController {
    NSArray<NSDictionary *> *_sections;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"Screen Saver Clock";
        _sections = @[
            @{@"header": @"Clock", @"rows": @[
                SSCRow(@"Show clock", @"enabled", @"switch")]},
            @{@"header": @"Placement", @"rows": @[
                SSCRow(@"Position", @"position", @"option"),
                SSCStepperRow(@"Horizontal offset", @"offsetX", -300, 300, 10, @" pt"),
                SSCStepperRow(@"Vertical offset", @"offsetY", -300, 300, 10, @" pt"),
                SSCRow(@"Date above time", @"dateAboveTime", @"switch")]},
            @{@"header": @"Text", @"rows": @[
                SSCRow(@"Font", @"fontFamily", @"option"),
                SSCRow(@"Weight", @"fontWeight", @"option"),
                SSCStepperRow(@"Size", @"fontSize", 60, 240, 10, @" pt")]},
            @{@"header": @"Time", @"rows": @[
                SSCRow(@"Time format", @"timeFormat", @"option"),
                SSCRow(@"Show seconds", @"showSeconds", @"switch"),
                SSCRow(@"Show AM/PM (12-hour)", @"showAMPM", @"switch")]},
            @{@"header": @"Date", @"rows": @[
                SSCRow(@"Date format", @"dateFormat", @"option"),
                SSCRow(@"Custom pattern", @"customDateFormat", @"text")]},
            @{@"header": @"Appearance", @"rows": @[
                SSCRow(@"Colour", @"color", @"option"),
                SSCStepperRow(@"Opacity", @"opacity", 20, 100, 10, @" %"),
                SSCRow(@"Shadow", @"shadow", @"switch"),
                SSCRow(@"Drift against burn-in", @"drift", @"switch")]},
            @{@"header": @"Actions", @"rows": @[
                SSCRow(@"Show screen saver now", @"preview", @"action"),
                SSCRow(@"Reset to defaults", @"reset", @"action")]},
        ];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(settingsDidChange:)
                                                     name:SSCSettingsStoreDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[SSCValueCell class] forCellReuseIdentifier:kCellID];
}

// Update the values of visible rows in place. A full reloadData would drop the remote focus.
- (void)settingsDidChange:(NSNotification *)note {
    for (NSIndexPath *indexPath in [self.tableView indexPathsForVisibleRows]) {
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
        if (cell) {
            [self configureCell:cell atIndexPath:indexPath];
        }
    }
}

- (void)showMessageTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSDictionary *)rowAtIndexPath:(NSIndexPath *)indexPath {
    return _sections[indexPath.section][@"rows"][indexPath.row];
}

- (NSString *)optionTitleForKey:(NSString *)key value:(NSString *)value {
    for (NSDictionary *option in [SSCSettings optionsForKey:key]) {
        if ([option[@"key"] isEqualToString:value]) {
            return option[@"title"];
        }
    }
    return value;
}

#pragma mark UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [_sections[section][@"rows"] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _sections[section][@"header"];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kCellID forIndexPath:indexPath];
    [self configureCell:cell atIndexPath:indexPath];
    return cell;
}

- (void)configureCell:(UITableViewCell *)cell atIndexPath:(NSIndexPath *)indexPath {
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.textLabel.text = nil;
    cell.detailTextLabel.text = nil;

    NSDictionary *row = [self rowAtIndexPath:indexPath];
    NSString *kind = row[@"kind"];
    NSString *key = row[@"key"];
    SSCSettings *settings = [[SSCSettingsStore sharedStore] settings];
    cell.textLabel.text = row[@"title"];

    if ([kind isEqualToString:@"switch"]) {
        // UISwitch is not available on tvOS: show the state as text; select toggles it in place.
        BOOL on = [[settings valueForKey:key] boolValue];
        cell.detailTextLabel.text = on ? @"On" : @"Off";
        cell.accessoryType = UITableViewCellAccessoryNone;
    } else if ([kind isEqualToString:@"option"]) {
        cell.detailTextLabel.text = [self optionTitleForKey:key value:[settings valueForKey:key]];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if ([kind isEqualToString:@"stepper"]) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%@", [settings valueForKey:key], row[@"unit"]];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if ([kind isEqualToString:@"text"]) {
        cell.detailTextLabel.text = settings.customDateFormat;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
}

#pragma mark UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *row = [self rowAtIndexPath:indexPath];
    NSString *kind = row[@"kind"];
    NSString *key = row[@"key"];
    SSCSettingsStore *store = [SSCSettingsStore sharedStore];

    if ([kind isEqualToString:@"switch"]) {
        BOOL current = [[[store settings] valueForKey:key] boolValue];
        NSError *error = nil;
        BOOL ok = [store updateWithBlock:^(SSCSettings *s) {
            [s setValue:@(!current) forKey:key];
        } error:&error];
        if (!ok) {
            [self showMessageTitle:@"Could not save" message:error.localizedDescription ?: @"Unknown error."];
        }
    } else if ([kind isEqualToString:@"option"]) {
        SSCOptionListViewController *options = [[SSCOptionListViewController alloc] initWithKey:key title:row[@"title"]];
        [self.navigationController pushViewController:options animated:YES];
    } else if ([kind isEqualToString:@"stepper"]) {
        SSCStepperViewController *stepper = [[SSCStepperViewController alloc] initWithKey:key
                                                                                    title:row[@"title"]
                                                                                      min:[row[@"min"] integerValue]
                                                                                      max:[row[@"max"] integerValue]
                                                                                     step:[row[@"step"] integerValue]
                                                                                     unit:row[@"unit"]];
        [self.navigationController pushViewController:stepper animated:YES];
    } else if ([kind isEqualToString:@"text"]) {
        SSCTextEntryViewController *text = [[SSCTextEntryViewController alloc] init];
        [self.navigationController pushViewController:text animated:YES];
    } else if ([key isEqualToString:@"preview"]) {
        [store requestScreenSaverPreview];
        [self showMessageTitle:@"Requested"
                       message:@"The screen saver should start on the Apple TV shortly. If it does not, the clock tweak may not be running."];
    } else if ([key isEqualToString:@"reset"]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset all settings?"
                                                                       message:@"Every clock setting goes back to its default."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            NSError *error = nil;
            if (![store resetToDefaultsWithError:&error]) {
                [self showMessageTitle:@"Could not save" message:error.localizedDescription ?: @"Unknown error."];
            }
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}

@end
