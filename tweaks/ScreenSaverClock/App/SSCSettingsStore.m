#import "SSCSettingsStore.h"
#import <notify.h>

NSString *const SSCSettingsStoreDidChangeNotification = @"SSCSettingsStoreDidChange";

@implementation SSCSettingsStore {
    SSCSettings *_settings;
}

+ (instancetype)sharedStore {
    static SSCSettingsStore *store = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        store = [[SSCSettingsStore alloc] init];
    });
    return store;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self reload];
    }
    return self;
}

- (SSCSettings *)settings {
    return [_settings copy];
}

- (void)reload {
    NSError *error = nil;
    SSCSettings *loaded = [SSCSettings settingsFromPath:SSCSettingsPath error:&error];
    if (error) {
        NSLog(@"[ScreenSaverClockSettings] could not read settings, using defaults: %@", error.localizedDescription);
    }
    _settings = loaded;
}

- (BOOL)commit:(SSCSettings *)candidate error:(NSError **)error {
    if (![candidate saveToPath:SSCSettingsPath error:error]) {
        return NO;
    }
    _settings = candidate;
    notify_post([SSCChangedNotifyName UTF8String]);
    [[NSNotificationCenter defaultCenter] postNotificationName:SSCSettingsStoreDidChangeNotification object:self];
    return YES;
}

- (BOOL)updateWithBlock:(void (^)(SSCSettings *))block error:(NSError **)error {
    SSCSettings *candidate = [_settings copy];
    block(candidate);
    // Re-validate through the parser, so a block can never store an out-of-range value.
    candidate = [SSCSettings settingsFromDictionary:[candidate dictionaryRepresentation]];
    return [self commit:candidate error:error];
}

- (BOOL)resetToDefaultsWithError:(NSError **)error {
    return [self commit:[SSCSettings defaultSettings] error:error];
}

- (void)requestScreenSaverPreview {
    notify_post([SSCPreviewNotifyName UTF8String]);
}

@end
