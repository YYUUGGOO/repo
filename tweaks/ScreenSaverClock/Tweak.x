// ScreenSaverClock: overlays a configurable clock and date on the tvOS screensaver inside
// PineBoard. Settings come from the plist written by the settings app.
//
// Hooks (verified live on tvOS 26.6.1; the selectors are checked at load time):
//   PBScreenSaverContentPresentingViewController
//     - presentContentAnimated:clientOptions:withCompletion:   show overlay after %orig
//     - dismissContentAnimated:clientOptions:withCompletion:   fade out and remove after %orig
//     - sceneDidDeactivate:withError:                           remove immediately
//   PBScreenSaverManager
//     - _activateScreenSaverForReason:forPosterBundleID:completion:  decides per activation whether to show
//
// Darwin notifications (ctor):
//   com.yuugo.screensaverclock.changed   reload settings into visible overlays
//   com.yuugo.screensaverclock.preview   start the screensaver now (only if not already presenting)
//
// Safety: every hook body runs inside @try, so an exception in this tweak cannot unwind into PineBoard.
// Each hook group is only initialised when its classes and selectors exist.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>
#import "Shared/SSCSettings.h"
#import "Shared/SSCClockView.h"

#define SSC_LOG(fmt, ...) NSLog(@"[ScreenSaverClock] " fmt, ##__VA_ARGS__)

static const void *kSSCOverlayKey = &kSSCOverlayKey;

// Set by the manager hook on every activation. YES means the activation is for a
// portrait clock poster, which already draws its own clock, so no overlay is shown.
static BOOL gSSCSuppressNextPresentation = NO;

// Last PBScreenSaverManager seen in an activation. Used by the preview request.
static id gSSCManager = nil;

// Overlays currently on screen, held weakly, for live settings updates.
static NSHashTable<SSCClockView *> *gSSCLiveOverlays = nil;

static void SSCSafely(void (^work)(void)) {
    @try {
        work();
    } @catch (NSException *exception) {
        SSC_LOG("exception ignored: %@", exception);
    }
}

static BOOL SSCClassHasInstanceSelector(Class cls, SEL sel) {
    return cls != Nil && sel != NULL && class_getInstanceMethod(cls, sel) != NULL;
}

#pragma mark - Controller helpers

static SSCClockView *SSCOverlayForController(UIViewController *controller) {
    return objc_getAssociatedObject(controller, kSSCOverlayKey);
}

static void SSCShowOverlayOnMain(UIViewController *controller) {
    if (!controller.isViewLoaded) {
        return;
    }
    UIView *view = controller.view;
    if (!view) {
        return;
    }

    NSError *error = nil;
    SSCSettings *settings = [SSCSettings settingsFromPath:SSCSettingsPath error:&error];
    if (error) {
        SSC_LOG("settings unreadable, using defaults: %@", error.localizedDescription);
    }
    if (!settings.enabled) {
        SSC_LOG("clock disabled in settings; not shown");
        return;
    }

    SSCClockView *existing = SSCOverlayForController(controller);
    if (existing && !existing.fadingOut && !existing.tornDown) {
        // Idempotent: reuse the overlay already on screen, with the latest settings.
        [existing applySettings:settings];
        [existing bringToFront];
        return;
    }

    SSCClockView *overlay = [[SSCClockView alloc] initWithFrame:view.bounds settings:settings];
    [view addSubview:overlay];
    [view bringSubviewToFront:overlay];
    objc_setAssociatedObject(controller, kSSCOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [gSSCLiveOverlays addObject:overlay];
    [overlay startAnimated:YES];
    SSC_LOG("show overlay (position=%@ size=%ld)", settings.position, (long)settings.fontSize);
}

static void SSCHideOverlayOnMain(UIViewController *controller) {
    SSCClockView *overlay = SSCOverlayForController(controller);
    if (!overlay) {
        return;
    }
    // Drop the controller's reference now, so a later show creates a fresh overlay.
    objc_setAssociatedObject(controller, kSSCOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [overlay fadeOutAndRemove];
    SSC_LOG("hide overlay (fade)");
}

static void SSCHideOverlayImmediately(UIViewController *controller) {
    SSCClockView *overlay = SSCOverlayForController(controller);
    if (!overlay) {
        return;
    }
    objc_setAssociatedObject(controller, kSSCOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [overlay teardownNow];
    SSC_LOG("hide overlay (immediate)");
}

// Runs the show or hide on the main thread. Synchronous when already on main.
static void SSCOnMain(void (^work)(void)) {
    if ([NSThread isMainThread]) {
        SSCSafely(work);
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            SSCSafely(work);
        });
    }
}

#pragma mark - Darwin notifications

static void SSCReloadLiveOverlaysOnMain(void) {
    NSError *error = nil;
    SSCSettings *settings = [SSCSettings settingsFromPath:SSCSettingsPath error:&error];
    if (error) {
        SSC_LOG("reload: settings unreadable, using defaults: %@", error.localizedDescription);
    }
    for (SSCClockView *overlay in [gSSCLiveOverlays allObjects]) {
        if (overlay.fadingOut || overlay.tornDown) {
            continue;
        }
        if (!settings.enabled) {
            [overlay fadeOutAndRemove];
        } else {
            [overlay applySettings:settings];
        }
    }
    SSC_LOG("reloaded settings (enabled=%d, live=%lu)", settings.enabled, (unsigned long)gSSCLiveOverlays.count);
}

static id SSCScreenSaverManagerInstance(void) {
    if (gSSCManager) {
        return gSSCManager;
    }
    Class cls = objc_getClass("PBScreenSaverManager");
    if (!cls) {
        return nil;
    }
    // Only use class accessors that actually exist on this OS version.
    for (NSString *name in @[@"sharedManager", @"sharedInstance", @"defaultManager"]) {
        SEL sel = NSSelectorFromString(name);
        if ([cls respondsToSelector:sel]) {
            id instance = ((id (*)(id, SEL))objc_msgSend)(cls, sel);
            if (instance) {
                return instance;
            }
        }
    }
    return nil;
}

static void SSCRequestPreviewOnMain(void) {
    id manager = SSCScreenSaverManagerInstance();
    if (!manager) {
        SSC_LOG("preview: screensaver manager not available yet (needs one activation first)");
        return;
    }
    SEL isPresenting = NSSelectorFromString(@"isPresenting");
    if ([manager respondsToSelector:isPresenting] &&
        ((BOOL (*)(id, SEL))objc_msgSend)(manager, isPresenting)) {
        SSC_LOG("preview: already presenting, not starting again");
        return;
    }
    SEL activate = NSSelectorFromString(@"activateScreenSaverForReason:forPosterBundleID:completion:");
    if (![manager respondsToSelector:activate]) {
        SSC_LOG("preview: activate selector missing on this OS version");
        return;
    }
    // Non-nil no-op completion; the block receives a BOOL and is never wrapped.
    void (^completion)(BOOL) = ^(BOOL success) {
        SSC_LOG("preview completion success=%d", success);
    };
    SSC_LOG("preview: requesting screensaver");
    ((void (*)(id, SEL, unsigned long long, id, id))objc_msgSend)(manager, activate, 0ULL, nil, completion);
}

#pragma mark - Hooks

%group ScreenSaverContentGroup

%hook PBScreenSaverContentPresentingViewController

- (void)presentContentAnimated:(BOOL)animated clientOptions:(id)options withCompletion:(id)completion {
    %orig(animated, options, completion);
    if (gSSCSuppressNextPresentation) {
        SSC_LOG("presentation skipped (portrait clock poster)");
        return;
    }
    __weak UIViewController *weakController = (UIViewController *)self;
    SSCOnMain(^{
        UIViewController *controller = weakController;
        if (controller) {
            SSCShowOverlayOnMain(controller);
        }
    });
}

- (void)dismissContentAnimated:(BOOL)animated clientOptions:(id)options withCompletion:(id)completion {
    %orig(animated, options, completion);
    __weak UIViewController *weakController = (UIViewController *)self;
    SSCOnMain(^{
        UIViewController *controller = weakController;
        if (controller) {
            SSCHideOverlayOnMain(controller);
        }
    });
}

- (void)sceneDidDeactivate:(id)scene withError:(id)error {
    %orig(scene, error);
    __weak UIViewController *weakController = (UIViewController *)self;
    SSCOnMain(^{
        UIViewController *controller = weakController;
        if (controller) {
            SSCHideOverlayImmediately(controller);
        }
    });
}

%end

%end

%group ScreenSaverManagerGroup

%hook PBScreenSaverManager

- (void)_activateScreenSaverForReason:(unsigned long long)reason
                    forPosterBundleID:(id)posterID
                           completion:(id)completion {
    SSCSafely(^{
        gSSCManager = self;
        BOOL isString = [posterID isKindOfClass:[NSString class]];
        NSString *posterString = isString ? (NSString *)posterID : nil;
        gSSCSuppressNextPresentation = posterString != nil &&
            [posterString rangeOfString:@"PortraitClock"].location != NSNotFound;
        SSC_LOG("activate reason=%llu poster=%@ suppress=%d",
                reason,
                posterString ?: @"(nil or unknown)",
                (int)gSSCSuppressNextPresentation);
    });
    %orig(reason, posterID, completion);
}

%end

%end

%ctor {
    @autoreleasepool {
        gSSCLiveOverlays = [NSHashTable weakObjectsHashTable];

        Class presenting = objc_getClass("PBScreenSaverContentPresentingViewController");
        Class manager = objc_getClass("PBScreenSaverManager");

        BOOL presentingOK = presenting != Nil &&
            SSCClassHasInstanceSelector(presenting, @selector(presentContentAnimated:clientOptions:withCompletion:)) &&
            SSCClassHasInstanceSelector(presenting, @selector(dismissContentAnimated:clientOptions:withCompletion:)) &&
            SSCClassHasInstanceSelector(presenting, @selector(sceneDidDeactivate:withError:));

        BOOL managerOK = manager != Nil &&
            SSCClassHasInstanceSelector(manager, NSSelectorFromString(@"_activateScreenSaverForReason:forPosterBundleID:completion:"));

        if (presentingOK) {
            %init(ScreenSaverContentGroup);
        } else {
            SSC_LOG("screensaver controller not found or selectors missing; overlay disabled");
        }
        if (managerOK) {
            %init(ScreenSaverManagerGroup);
        } else {
            SSC_LOG("screensaver manager not found or selector missing; portrait check disabled");
        }

        // Settings changes and preview requests from the settings app. Registered once.
        static int changedToken = 0;
        static int previewToken = 0;
        notify_register_dispatch([SSCChangedNotifyName UTF8String], &changedToken, dispatch_get_main_queue(), ^(int token) {
            SSCSafely(^{ SSCReloadLiveOverlaysOnMain(); });
        });
        notify_register_dispatch([SSCPreviewNotifyName UTF8String], &previewToken, dispatch_get_main_queue(), ^(int token) {
            SSCSafely(^{ SSCRequestPreviewOnMain(); });
        });

        SSC_LOG("loaded (overlay=%d, portraitCheck=%d)", presentingOK, managerOK);
    }
}
