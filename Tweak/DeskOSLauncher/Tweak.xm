//
//  Tweak.xm
//  DeskOSLauncher (Dopamine Rootless / iOS 15.8)
//
//  Ultra-safe, zero-boot-overhead SpringBoard Home button hook:
//  - NO boot or lockscreen hooks (prevents passcode/boot lag on A8X).
//  - Single-press Home:
//      * Inside DeskOS: minimizes all open DeskOS windows to reveal the DeskOS Desktop.
//      * Inside other apps: returns directly to DeskOS.
//  - Double-press Home:
//      * Opens DeskOS iOS-style Minimized Windows Switcher.
//  - Respects "返回原版 iPad 桌面" escape notification so user is never locked out.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <notify.h>

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)openApplicationWithBundleID:(NSString *)bundleID;
@end

@interface SpringBoard : UIApplication
- (id)_accessibilityFrontMostApplication;
- (BOOL)launchApplicationWithIdentifier:(NSString *)identifier suspended:(BOOL)suspended;
@end

@interface SBApplication : NSObject
- (NSString *)bundleIdentifier;
@end

static NSString *const kDeskOSBundleID = @"com.deskos.ipad";
static NSString *const kPrefsPath = @"/var/jb/var/mobile/Library/Preferences/com.deskos.launcher.plist";

static BOOL gEnabled = YES;
static BOOL gTemporarilyYielded = NO;

static void reloadPreferences(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath];
    if (prefs && prefs[@"enabled"] != nil) {
        gEnabled = [prefs[@"enabled"] boolValue];
    } else {
        gEnabled = YES;
    }
}

static NSString *currentFrontmostBundleID(void) {
    SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
    if ([sb respondsToSelector:@selector(_accessibilityFrontMostApplication)]) {
        SBApplication *frontApp = [sb _accessibilityFrontMostApplication];
        if ([frontApp respondsToSelector:@selector(bundleIdentifier)]) {
            return [frontApp bundleIdentifier];
        }
    }
    return nil;
}

static void launchDeskOSIfNeeded(void) {
    if (!gEnabled || gTemporarilyYielded) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
        BOOL launched = NO;
        if ([sb respondsToSelector:@selector(launchApplicationWithIdentifier:suspended:)]) {
            launched = [sb launchApplicationWithIdentifier:kDeskOSBundleID suspended:NO];
        }
        if (!launched) {
            Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
            if (wsClass) {
                LSApplicationWorkspace *ws = [wsClass defaultWorkspace];
                if ([ws respondsToSelector:@selector(openApplicationWithBundleID:)]) {
                    [ws openApplicationWithBundleID:kDeskOSBundleID];
                }
            }
        }
    });
}

%hook SBHomeHardwareButtonActions

- (void)performSinglePressUpActions {
    if (gEnabled && !gTemporarilyYielded) {
        NSString *frontID = currentFrontmostBundleID();
        if ([frontID isEqualToString:kDeskOSBundleID]) {
            // Minimize all open DeskOS windows and reveal DeskOS desktop
            notify_post("com.deskos.launcher.minimizeAllWindows");
            return;
        }
        // Only intercept when returning from another app (not while locked on SpringBoard)
        if (frontID.length > 0) {
            launchDeskOSIfNeeded();
            return;
        }
    }
    %orig;
}

- (void)performDoublePressDownActions {
    if (gEnabled && !gTemporarilyYielded) {
        NSString *frontID = currentFrontmostBundleID();
        if ([frontID isEqualToString:kDeskOSBundleID]) {
            notify_post("com.deskos.launcher.toggleMinimizedSwitcher");
            return;
        }
        if (frontID.length > 0) {
            launchDeskOSIfNeeded();
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                notify_post("com.deskos.launcher.toggleMinimizedSwitcher");
            });
            return;
        }
    }
    %orig;
}

%end

%ctor {
    reloadPreferences();

    int reloadToken = 0;
    notify_register_dispatch("com.deskos.launcher.reloadPrefs", &reloadToken, dispatch_get_main_queue(), ^(int token) {
        reloadPreferences();
        if (gEnabled) {
            gTemporarilyYielded = NO;
        }
    });

    int exitToken = 0;
    notify_register_dispatch("com.deskos.launcher.exitToSpringBoard", &exitToken, dispatch_get_main_queue(), ^(int token) {
        gTemporarilyYielded = YES;
    });

    int activeToken = 0;
    notify_register_dispatch("com.deskos.launcher.deskOSActive", &activeToken, dispatch_get_main_queue(), ^(int token) {
        reloadPreferences();
        gTemporarilyYielded = NO;
    });
}
