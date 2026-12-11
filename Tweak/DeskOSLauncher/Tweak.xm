//
//  Tweak.xm
//  DeskOSLauncher (Dopamine Rootless / iOS 15.8)
//
//  Ultra-lightweight SpringBoard hook:
//  - Auto-launches DeskOS (com.deskos.ipad) after boot / respring.
//  - Redirects Home button press back to DeskOS when enabled.
//  - Respects "返回原版 iPad 桌面" escape notification from DeskOS so user is never locked out.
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

static void reloadPreferences(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath];
    if (prefs && prefs[@"enabled"] != nil) {
        gEnabled = [prefs[@"enabled"] boolValue];
    } else {
        gEnabled = YES;
    }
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

    // Launch DeskOS shortly after SpringBoard finishes booting
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        launchDeskOSIfNeeded();
    });
}

%end

%hook SBUIController

- (BOOL)clickedMenuButton {
    if (!gEnabled || gTemporarilyYielded) {
        return %orig;
    }

    SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
    SBApplication *frontApp = [sb respondsToSelector:@selector(_accessibilityFrontMostApplication)]
        ? [sb _accessibilityFrontMostApplication]
        : nil;
    NSString *frontID = [frontApp respondsToSelector:@selector(bundleIdentifier)] ? [frontApp bundleIdentifier] : nil;

    // If user is already inside DeskOS, keep DeskOS active; otherwise return to DeskOS instead of stock Home Screen
    if (![frontID isEqualToString:kDeskOSBundleID]) {
        launchDeskOSIfNeeded();
        return YES;
    }
    return YES;
}

%end

%hook SBHomeHardwareButtonActions

- (void)performDoublePressDownActions {
    if (gEnabled && !gTemporarilyYielded) {
        SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
        SBApplication *frontApp = [sb respondsToSelector:@selector(_accessibilityFrontMostApplication)]
            ? [sb _accessibilityFrontMostApplication]
            : nil;
        NSString *frontID = [frontApp respondsToSelector:@selector(bundleIdentifier)] ? [frontApp bundleIdentifier] : nil;

        if ([frontID isEqualToString:kDeskOSBundleID]) {
            notify_post("com.deskos.launcher.toggleMinimizedSwitcher");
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
        // Temporarily yield to stock SpringBoard until next respring or until user re-enables
        gTemporarilyYielded = YES;
    });
}
