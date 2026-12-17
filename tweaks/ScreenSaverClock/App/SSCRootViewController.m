#import "SSCRootViewController.h"
#import "SSCSettingsListViewController.h"
#import "SSCPreviewView.h"
#import "SSCSettingsStore.h"
#import "SSCTheme.h"

@implementation SSCRootViewController {
    UINavigationController *_navigation;
    SSCPreviewView *_preview;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SSCBackgroundColor();

    SSCSettingsListViewController *list = [[SSCSettingsListViewController alloc] init];
    _navigation = [[UINavigationController alloc] initWithRootViewController:list];
    [self addChildViewController:_navigation];
    [self.view addSubview:_navigation.view];
    [_navigation didMoveToParentViewController:self];

    _preview = [[SSCPreviewView alloc] initWithFrame:CGRectZero];
    [self.view addSubview:_preview];
    [_preview applySettings:[[SSCSettingsStore sharedStore] settings]];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(settingsDidChange:)
                                                 name:SSCSettingsStoreDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)settingsDidChange:(NSNotification *)note {
    [_preview applySettings:[[SSCSettingsStore sharedStore] settings]];
}

// Left pane: settings. Right pane: preview at 16:9, vertically centred.
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat leftWidth = floor(bounds.size.width * 0.46);
    _navigation.view.frame = CGRectMake(0, 0, leftWidth, bounds.size.height);

    CGFloat previewWidth = bounds.size.width - leftWidth - 80;
    CGFloat previewHeight = floor(previewWidth * 9.0 / 16.0);
    _preview.frame = CGRectMake(leftWidth + 40,
                                floor((bounds.size.height - previewHeight) / 2.0),
                                previewWidth,
                                previewHeight);
}

@end
