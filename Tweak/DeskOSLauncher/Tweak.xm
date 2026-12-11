//
//  Tweak.xm
//  DeskOSLauncher (Dopamine Rootless / iOS 15.8)
//
//  Lightweight SpringBoard hook for iOS 15.8:
//  - Auto-launches DeskOS (com.deskos.ipad) on boot/respring AND right after unlocking Lock Screen.
//  - Single-press Home returns directly to DeskOS from any app or stock Home Screen.
//  - Double-press Home opens DeskOS Minimized Windows Switcher (even from external apps).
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
@end

@interface SBApplication : NSObject
- (NSString *)bundleIdentifier;
@end

static NSString *const kDeskOSBundleID = @"com.deskos.ipad";
static NSString *const kPrefsPath = @"/var/jb/var/mobile/Library/Preferences/com.deskos.launcher.plist";

static BOOL gEnabled = YES;
static BOOL gTemporarilyYielded = NO;
static BOOL gDidLaunchAfterUnlock = NO;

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
        Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
        if (wsClass) {
            LSApplicationWorkspace *ws = [wsClass defaultWorkspace];
            if ([ws respondsToSelector:@selector(openApplicationWithBundleID:)]) {
                [ws openApplicationWithBundleID:kDeskOSBundleID];
            }
        }
    });
}

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    reloadPreferences();
    gTemporarilyYielded = NO;
    gDidLaunchAfterUnlock = NO;

    // Attempt auto-launch after SpringBoard finishes booting (for devices without passcode)
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        launchDeskOSIfNeeded();
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (![currentFrontmostBundleID() isEqualToString:kDeskOSBundleID]) {
            launchDeskOSIfNeeded();
        }
    });
}

%end

%hook SBCoverSheetPresentationManager

- (void)setCoverSheetPresented:(BOOL)presented animated:(BOOL)animated withCompletion:(id)completion {
    %orig;
    // Right after unlocking the Lock Screen on boot/respring, launch DeskOS automatically
    if (!presented && !gDidLaunchAfterUnlock && gEnabled && !gTemporarilyYielded) {
        gDidLaunchAfterUnlock = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (![currentFrontmostBundleID() isEqualToString:kDeskOSBundleID]) {
                launchDeskOSIfNeeded();
            }
        });
    }
}

%end

%hook SBHomeHardwareButtonActions

- (void)performSinglePressUpActions {
    if (gEnabled && !gTemporarilyYielded) {
        NSString *frontID = currentFrontmostBundleID();
        if (![frontID isEqualToString:kDeskOSBundleID]) {
            launchDeskOSIfNeeded();
            return;
        }
        // Already inside DeskOS -> stay in DeskOS instead of dropping to stock SpringBoard
        return;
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
        // If inside an external app (e.g. Safari), return to DeskOS and show DeskOS Minimized Switcher
        launchDeskOSIfNeeded();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            notify_post("com.deskos.launcher.toggleMinimizedSwitcher");
        });
        return;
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
}
