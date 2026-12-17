#import <Foundation/Foundation.h>
#import "../Shared/SSCSettings.h"

extern NSString *const SSCSettingsStoreDidChangeNotification;

// The app's single source of truth. Every change is written to disk first. If the write
// fails, the in-memory settings are left unchanged and the error is returned, so the UI
// never shows a value that was not saved.
@interface SSCSettingsStore : NSObject

+ (instancetype)sharedStore;

// A copy of the current settings.
@property (nonatomic, readonly, copy) SSCSettings *settings;

// Re-reads the plist. Corrupt or missing files give defaults.
- (void)reload;

// Applies block to a copy, saves it, and only then makes it current. Posts the Darwin
// notification com.yuugo.screensaverclock.changed on success.
- (BOOL)updateWithBlock:(void (^)(SSCSettings *settings))block error:(NSError **)error;

- (BOOL)resetToDefaultsWithError:(NSError **)error;

// Posts com.yuugo.screensaverclock.preview. The tweak starts the screensaver if it is not
// already running. Returns nothing: the app cannot confirm the result.
- (void)requestScreenSaverPreview;

@end
