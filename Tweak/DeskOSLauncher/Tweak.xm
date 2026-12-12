//
//  Tweak.xm
//  DeskOSLauncher (Dopamine Rootless / iOS 15.8)
//
//  Ultra-safe, zero-boot-overhead SpringBoard companion tweak:
//  - NO boot or lockscreen hooks (zero passcode/boot lag).
//  - Exports the EXACT stock Home Screen app list (IconState.plist + LSApplicationWorkspace)
//    directly into DeskOS's own Documents/DeskOS/springboard_apps.json (bypasses all sandbox issues!).
//  - Handles Single-press Home (minimize all DeskOS windows / return to DeskOS from any app).
//  - Handles Double-press Home (open DeskOS Minimized Windows Switcher).
//  - Handles reliable app launching from DeskOS via SpringBoard native launchApplicationWithIdentifier.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <notify.h>

@interface LSApplicationProxy : NSObject
+ (nullable instancetype)applicationProxyForIdentifier:(NSString *)identifier;
@property (nonatomic, readonly) NSString *applicationIdentifier;
@property (nonatomic, readonly) NSString *bundleIdentifier;
@property (nonatomic, readonly) NSString *localizedName;
@property (nonatomic, readonly) NSString *itemName;
@property (nonatomic, readonly) NSString *applicationType;
@property (nonatomic, readonly) NSArray<NSString *> *appTags;
@property (nonatomic, readonly) NSURL *dataContainerURL;
- (nullable NSString *)localizedNameForContext:(nullable id)context;
@end

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (NSArray<LSApplicationProxy *> *)allInstalledApplications;
- (BOOL)openApplicationWithBundleID:(NSString *)bundleID;
@end

@interface SpringBoard : UIApplication
- (id)_accessibilityFrontMostApplication;
- (BOOL)launchApplicationWithIdentifier:(NSString *)identifier suspended:(BOOL)suspended;
@end

@interface SBApplication : NSObject
- (NSString *)bundleIdentifier;
@end

@interface SBCoverSheetPresentationManager : NSObject
+ (instancetype)sharedInstance;
- (BOOL)isPresented;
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

static void launchAppByBundleID(NSString *bundleID) {
    if (bundleID.length == 0) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
        BOOL launched = NO;
        if ([sb respondsToSelector:@selector(launchApplicationWithIdentifier:suspended:)]) {
            launched = [sb launchApplicationWithIdentifier:bundleID suspended:NO];
        }
        if (!launched) {
            Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
            if (wsClass) {
                LSApplicationWorkspace *ws = [wsClass defaultWorkspace];
                if ([ws respondsToSelector:@selector(openApplicationWithBundleID:)]) {
                    [ws openApplicationWithBundleID:bundleID];
                }
            }
        }
    });
}

static void launchDeskOSIfNeeded(void) {
    if (!gEnabled || gTemporarilyYielded) {
        return;
    }
    launchAppByBundleID(kDeskOSBundleID);
}

static BOOL isLockScreenPresented(void) {
    Class csClass = NSClassFromString(@"SBCoverSheetPresentationManager");
    if (csClass && [csClass respondsToSelector:@selector(sharedInstance)]) {
        id mgr = [csClass sharedInstance];
        if ([mgr respondsToSelector:@selector(isPresented)]) {
            return [mgr isPresented];
        }
    }
    return NO;
}

static NSString *deskOSDocumentsDir(void) {
    Class proxyClass = NSClassFromString(@"LSApplicationProxy");
    if (proxyClass && [proxyClass respondsToSelector:@selector(applicationProxyForIdentifier:)]) {
        LSApplicationProxy *deskProxy = [proxyClass applicationProxyForIdentifier:kDeskOSBundleID];
        if (deskProxy && [deskProxy respondsToSelector:@selector(dataContainerURL)]) {
            NSString *container = deskProxy.dataContainerURL.path;
            if (container.length > 0) {
                return [container stringByAppendingPathComponent:@"Documents/.DeskOSMeta"];
            }
        }
    }
    return @"/var/mobile/Documents/.DeskOSMeta";
}

static void collectIconStateBundleIDs(id node, NSMutableOrderedSet<NSString *> *outIDs) {
    if ([node isKindOfClass:[NSString class]]) {
        NSString *s = (NSString *)node;
        if (s.length > 0 && [s containsString:@"."]) {
            [outIDs addObject:s];
        }
    } else if ([node isKindOfClass:[NSArray class]]) {
        for (id child in (NSArray *)node) {
            collectIconStateBundleIDs(child, outIDs);
        }
    } else if ([node isKindOfClass:[NSDictionary class]]) {
        NSDictionary *d = (NSDictionary *)node;
        if (d[@"buttonBar"]) collectIconStateBundleIDs(d[@"buttonBar"], outIDs);
        if (d[@"iconLists"]) collectIconStateBundleIDs(d[@"iconLists"], outIDs);
    }
}

/// Runs inside unsandboxed SpringBoard: reads exact Home Screen apps and writes JSON into DeskOS's Documents/DeskOS/
static void exportHomeScreenAppsToDeskOS(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *targetDir = deskOSDocumentsDir();
        [[NSFileManager defaultManager] createDirectoryAtPath:targetDir withIntermediateDirectories:YES attributes:nil error:nil];

        NSMutableOrderedSet<NSString *> *homeIDs = [NSMutableOrderedSet orderedSet];
        for (NSString *path in @[
            @"/var/mobile/Library/SpringBoard/IconState.plist",
            @"/var/mobile/Library/SpringBoard/DesiredIconState.plist"
        ]) {
            NSDictionary *iconState = [NSDictionary dictionaryWithContentsOfFile:path];
            if ([iconState isKindOfClass:[NSDictionary class]]) {
                collectIconStateBundleIDs(iconState, homeIDs);
                if (homeIDs.count > 0) break;
            }
        }

        // Also index LSApplicationWorkspace for accurate localized names & any brand-new apps
        NSMutableDictionary<NSString *, LSApplicationProxy *> *proxyMap = [NSMutableDictionary dictionary];
        Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
        if (wsClass) {
            LSApplicationWorkspace *ws = [wsClass defaultWorkspace];
            if ([ws respondsToSelector:@selector(allInstalledApplications)]) {
                for (LSApplicationProxy *p in [ws allInstalledApplications]) {
                    NSString *bid = [p respondsToSelector:@selector(applicationIdentifier)] ? p.applicationIdentifier : p.bundleIdentifier;
                    if (bid.length > 0) {
                        proxyMap[bid] = p;
                    }
                }
            }
        }

        // If IconState.plist was empty for any reason, populate from LSApplicationWorkspace (excluding hidden/internal)
        if (homeIDs.count == 0) {
            for (NSString *bid in proxyMap) {
                LSApplicationProxy *p = proxyMap[bid];
                if ([p respondsToSelector:@selector(appTags)] && [p.appTags containsObject:@"hidden"]) continue;
                NSString *appType = [p respondsToSelector:@selector(applicationType)] ? p.applicationType : @"";
                if ([appType isEqualToString:@"Internal"]) continue;
                [homeIDs addObject:bid];
            }
        }

        Class proxyClass = NSClassFromString(@"LSApplicationProxy");
        NSMutableArray<NSDictionary *> *exportList = [NSMutableArray array];

        for (NSString *bid in homeIDs) {
            if ([bid isEqualToString:kDeskOSBundleID]) continue;

            LSApplicationProxy *proxy = proxyMap[bid];
            if (!proxy && proxyClass && [proxyClass respondsToSelector:@selector(applicationProxyForIdentifier:)]) {
                proxy = [proxyClass applicationProxyForIdentifier:bid];
            }

            NSString *name = nil;
            BOOL isSystem = [bid hasPrefix:@"com.apple."];
            if (proxy) {
                NSString *appType = [proxy respondsToSelector:@selector(applicationType)] ? proxy.applicationType : nil;
                if ([appType isEqualToString:@"System"]) isSystem = YES;
                if ([proxy respondsToSelector:@selector(localizedNameForContext:)]) {
                    name = [proxy localizedNameForContext:nil];
                }
                if (name.length == 0 && [proxy respondsToSelector:@selector(localizedName)]) {
                    name = proxy.localizedName;
                }
                if (name.length == 0 && [proxy respondsToSelector:@selector(itemName)]) {
                    name = proxy.itemName;
                }
            }
            if (name.length == 0) {
                name = [bid componentsSeparatedByString:@"."].lastObject ?: bid;
            }

            [exportList addObject:@{
                @"bundleID": bid,
                @"name": name,
                @"isSystem": @(isSystem)
            }];
        }

        NSData *jsonData = [NSJSONSerialization dataWithJSONObject:exportList options:0 error:nil];
        if (jsonData) {
            NSString *outPath = [targetDir stringByAppendingPathComponent:@"springboard_apps.json"];
            [jsonData writeToFile:outPath atomically:YES];
            notify_post("com.deskos.launcher.appListReady");
        }
    });
}

%hook SBHomeHardwareButtonActions

- (void)performSinglePressUpActions {
    if (gEnabled && !gTemporarilyYielded && !isLockScreenPresented()) {
        NSString *frontID = currentFrontmostBundleID();
        if ([frontID isEqualToString:kDeskOSBundleID]) {
            notify_post("com.deskos.launcher.minimizeAllWindows");
            return;
        }
        // Always return straight to DeskOS while unlocked (never drop to stock SpringBoard)
        launchDeskOSIfNeeded();
        return;
    }
    %orig;
}

- (void)performDoublePressDownActions {
    if (gEnabled && !gTemporarilyYielded && !isLockScreenPresented()) {
        NSString *frontID = currentFrontmostBundleID();
        if ([frontID isEqualToString:kDeskOSBundleID]) {
            notify_post("com.deskos.launcher.toggleMinimizedSwitcher");
            return;
        }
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

    int activeToken = 0;
    notify_register_dispatch("com.deskos.launcher.deskOSActive", &activeToken, dispatch_get_main_queue(), ^(int token) {
        reloadPreferences();
        gTemporarilyYielded = NO;
        exportHomeScreenAppsToDeskOS();
    });

    int reqAppsToken = 0;
    notify_register_dispatch("com.deskos.launcher.requestAppList", &reqAppsToken, dispatch_get_main_queue(), ^(int token) {
        exportHomeScreenAppsToDeskOS();
    });

    int launchToken = 0;
    notify_register_dispatch("com.deskos.launcher.launchApp", &launchToken, dispatch_get_main_queue(), ^(int token) {
        NSString *reqPath = [deskOSDocumentsDir() stringByAppendingPathComponent:@"launch_request.txt"];
        NSString *bid = [[NSString stringWithContentsOfFile:reqPath encoding:NSUTF8StringEncoding error:nil]
                         stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (bid.length > 0) {
            launchAppByBundleID(bid);
        }
    });
}
