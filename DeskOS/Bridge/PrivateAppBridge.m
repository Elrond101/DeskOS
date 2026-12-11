//
//  PrivateAppBridge.m
//  DeskOS
//

#import "PrivateAppBridge.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <mach/mach.h>
#import <notify.h>

@implementation DeskInstalledApp
@end

// Private MobileCoreServices / CoreServices forward declarations
@interface LSApplicationProxy : NSObject
+ (nullable instancetype)applicationProxyForIdentifier:(NSString *)identifier;
@property (nonatomic, readonly) NSString *applicationIdentifier;
@property (nonatomic, readonly) NSString *bundleIdentifier;
@property (nonatomic, readonly) NSString *localizedName;
@property (nonatomic, readonly) NSString *itemName;
@property (nonatomic, readonly) NSString *applicationType;
@property (nonatomic, readonly) NSArray<NSString *> *appTags;
@property (nonatomic, readonly) NSURL *bundleURL;
- (nullable NSString *)localizedNameForContext:(nullable id)context;
@end

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (NSArray<LSApplicationProxy *> *)allInstalledApplications;
- (NSArray<LSApplicationProxy *> *)allApplications;
- (BOOL)openApplicationWithBundleID:(NSString *)bundleID;
@end

@interface UIImage (PrivateIcon)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundleIdentifier
                                               format:(int)format
                                                scale:(CGFloat)scale;
@end

static NSString *const kDeskOSTweakPrefsPath = @"/var/jb/var/mobile/Library/Preferences/com.deskos.launcher.plist";
static NSString *const kDeskOSTweakPrefsFallbackPath = @"/var/mobile/Library/Preferences/com.deskos.launcher.plist";

@implementation PrivateAppBridge

/// Recursively extracts all app bundle identifiers from SpringBoard's IconState.plist (Dock, pages, and folders).
+ (void)collectBundleIDsFromIconNode:(id)node into:(NSMutableOrderedSet<NSString *> *)bundleIDs {
    if ([node isKindOfClass:[NSString class]]) {
        NSString *str = (NSString *)node;
        if (str.length > 0 && [str containsString:@"."]) {
            [bundleIDs addObject:str];
        }
    } else if ([node isKindOfClass:[NSArray class]]) {
        for (id child in (NSArray *)node) {
            [self collectBundleIDsFromIconNode:child into:bundleIDs];
        }
    } else if ([node isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)node;
        if (dict[@"buttonBar"]) {
            [self collectBundleIDsFromIconNode:dict[@"buttonBar"] into:bundleIDs];
        }
        if (dict[@"iconLists"]) {
            [self collectBundleIDsFromIconNode:dict[@"iconLists"] into:bundleIDs];
        }
    }
}

/// Reads the localized display name of an .app bundle from disk (zh_CN / zh-Hans InfoPlist.strings -> Info.plist).
+ (nullable NSString *)localizedNameForAppBundleAtPath:(NSString *)appPath infoPlist:(NSDictionary *)info {
    for (NSString *lproj in @[@"zh_CN.lproj", @"zh-Hans.lproj", @"zh_Hans.lproj", @"Base.lproj"]) {
        NSString *stringsPath = [[appPath stringByAppendingPathComponent:lproj] stringByAppendingPathComponent:@"InfoPlist.strings"];
        NSDictionary *loc = [NSDictionary dictionaryWithContentsOfFile:stringsPath];
        if ([loc isKindOfClass:[NSDictionary class]]) {
            if ([loc[@"CFBundleDisplayName"] isKindOfClass:[NSString class]] && [loc[@"CFBundleDisplayName"] length] > 0) {
                return loc[@"CFBundleDisplayName"];
            }
            if ([loc[@"CFBundleName"] isKindOfClass:[NSString class]] && [loc[@"CFBundleName"] length] > 0) {
                return loc[@"CFBundleName"];
            }
        }
    }
    NSString *displayName = info[@"CFBundleDisplayName"];
    if ([displayName isKindOfClass:[NSString class]] && displayName.length > 0) return displayName;
    NSString *bundleName = info[@"CFBundleName"];
    if ([bundleName isKindOfClass:[NSString class]] && bundleName.length > 0) return bundleName;
    return [[appPath lastPathComponent] stringByDeletingPathExtension];
}

+ (NSArray<DeskInstalledApp *> *)installedApplications {
    NSMutableArray<DeskInstalledApp *> *result = [NSMutableArray array];
    NSMutableSet<NSString *> *seenBundleIDs = [NSMutableSet set];
    NSString *selfBundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"com.deskos.ipad";

    NSSet<NSString *> *hiddenPrefixes = [NSSet setWithArray:@[
        @"com.apple.webapp",
        @"com.apple.diagnostic",
        @"com.apple.CTCarrier",
        @"com.apple.FieldTest",
        @"com.apple.AccountAuthenticationDialog",
        @"com.apple.AuthKitUIService",
        @"com.apple.CoreAuthUI",
        @"com.apple.HomeUIService",
        @"com.apple.InCallService",
        @"com.apple.PreBoard",
        @"com.apple.PrintKit",
        @"com.apple.ScreenTimeUnlock",
        @"com.apple.SharedWebCredentialViewService",
        @"com.apple.Siri",
        @"com.apple.TrustMe",
        @"com.apple.WebSheet",
        @"com.apple.datadetectors",
        @"com.apple.ios.StoreKitUIService"
    ]];

    // Build an on-disk index of bundleID -> { path, info, isSystem } from real app directories
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableDictionary<NSString *, NSDictionary *> *diskIndex = [NSMutableDictionary dictionary];

    // 1) User & removable Apple apps in /var/containers/Bundle/Application/<UUID>/*.app
    NSString *userAppsRoot = @"/var/containers/Bundle/Application";
    for (NSString *uuid in [fm contentsOfDirectoryAtPath:userAppsRoot error:nil]) {
        NSString *uuidDir = [userAppsRoot stringByAppendingPathComponent:uuid];
        for (NSString *entry in [fm contentsOfDirectoryAtPath:uuidDir error:nil]) {
            if (![entry hasSuffix:@".app"]) continue;
            NSString *appPath = [uuidDir stringByAppendingPathComponent:entry];
            NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[appPath stringByAppendingPathComponent:@"Info.plist"]];
            NSString *bid = info[@"CFBundleIdentifier"];
            if (bid.length > 0) {
                BOOL isSys = [bid hasPrefix:@"com.apple."];
                diskIndex[bid] = @{ @"path": appPath, @"info": info, @"isSystem": @(isSys) };
            }
        }
    }

    // 2) System & Jailbreak apps in /Applications, /System/Applications, /var/jb/Applications
    for (NSString *sysRoot in @[@"/Applications", @"/System/Applications", @"/var/jb/Applications"]) {
        for (NSString *entry in [fm contentsOfDirectoryAtPath:sysRoot error:nil]) {
            if (![entry hasSuffix:@".app"]) continue;
            NSString *appPath = [sysRoot stringByAppendingPathComponent:entry];
            NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[appPath stringByAppendingPathComponent:@"Info.plist"]];
            NSString *bid = info[@"CFBundleIdentifier"];
            if (bid.length > 0 && !diskIndex[bid]) {
                BOOL isSys = [bid hasPrefix:@"com.apple."] || ![sysRoot isEqualToString:@"/var/jb/Applications"];
                diskIndex[bid] = @{ @"path": appPath, @"info": info, @"isSystem": @(isSys) };
            }
        }
    }

    Class proxyClass = NSClassFromString(@"LSApplicationProxy");

    // Helper block to resolve displayName & isSystemApp for any real bundleID
    DeskInstalledApp *(^resolveApp)(NSString *, LSApplicationProxy *) = ^DeskInstalledApp *(NSString *bundleID, LSApplicationProxy *existingProxy) {
        if (bundleID.length == 0 || [bundleID isEqualToString:selfBundleID] || [seenBundleIDs containsObject:bundleID]) {
            return nil;
        }
        for (NSString *prefix in hiddenPrefixes) {
            if ([bundleID hasPrefix:prefix]) return nil;
        }

        LSApplicationProxy *proxy = existingProxy;
        if (!proxy && proxyClass && [proxyClass respondsToSelector:@selector(applicationProxyForIdentifier:)]) {
            proxy = [proxyClass applicationProxyForIdentifier:bundleID];
        }

        NSString *name = nil;
        BOOL isSystem = [bundleID hasPrefix:@"com.apple."];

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
            if (name.length == 0 && [proxy respondsToSelector:@selector(bundleURL)]) {
                NSString *bPath = proxy.bundleURL.path;
                if (bPath.length > 0) {
                    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[bPath stringByAppendingPathComponent:@"Info.plist"]];
                    if (info) {
                        name = [self localizedNameForAppBundleAtPath:bPath infoPlist:info];
                    }
                }
            }
        }

        NSDictionary *diskEntry = diskIndex[bundleID];
        if (diskEntry) {
            if ([diskEntry[@"isSystem"] boolValue]) isSystem = YES;
            if (name.length == 0) {
                name = [self localizedNameForAppBundleAtPath:diskEntry[@"path"] infoPlist:diskEntry[@"info"]];
            }
        }

        if (name.length == 0) {
            name = [bundleID componentsSeparatedByString:@"."].lastObject ?: bundleID;
        }

        [seenBundleIDs addObject:bundleID];
        DeskInstalledApp *item = [[DeskInstalledApp alloc] init];
        item.bundleIdentifier = bundleID;
        item.displayName = name;
        item.isSystemApp = isSystem;
        return item;
    };

    // Source A (Primary & Exact): SpringBoard's real Home Screen IconState.plist!
    // Contains the EXACT apps currently visible on the user's iPad Home Screen (both built-in & third-party, zero deleted apps).
    NSMutableOrderedSet<NSString *> *homeScreenBundleIDs = [NSMutableOrderedSet orderedSet];
    for (NSString *iconStatePath in @[
        @"/var/mobile/Library/SpringBoard/IconState.plist",
        @"/var/mobile/Library/SpringBoard/DesiredIconState.plist"
    ]) {
        NSDictionary *iconState = [NSDictionary dictionaryWithContentsOfFile:iconStatePath];
        if ([iconState isKindOfClass:[NSDictionary class]]) {
            [self collectBundleIDsFromIconNode:iconState into:homeScreenBundleIDs];
            if (homeScreenBundleIDs.count > 0) break;
        }
    }

    for (NSString *bid in homeScreenBundleIDs) {
        DeskInstalledApp *item = resolveApp(bid, nil);
        if (item) [result addObject:item];
    }

    // Source B: LSApplicationWorkspace (catches any newly installed apps not yet flushed to IconState.plist)
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    if (workspaceClass) {
        LSApplicationWorkspace *workspace = [workspaceClass defaultWorkspace];
        NSArray *apps = nil;
        if ([workspace respondsToSelector:@selector(allInstalledApplications)]) {
            apps = [workspace allInstalledApplications];
        }
        if (apps.count == 0 && [workspace respondsToSelector:@selector(allApplications)]) {
            apps = [workspace allApplications];
        }
        for (LSApplicationProxy *proxy in apps) {
            NSString *bid = [proxy respondsToSelector:@selector(applicationIdentifier)] ? proxy.applicationIdentifier : nil;
            if (bid.length == 0 && [proxy respondsToSelector:@selector(bundleIdentifier)]) {
                bid = proxy.bundleIdentifier;
            }
            if ([proxy respondsToSelector:@selector(appTags)] && [proxy.appTags containsObject:@"hidden"]) continue;
            NSString *appType = [proxy respondsToSelector:@selector(applicationType)] ? proxy.applicationType : @"";
            if ([appType isEqualToString:@"Internal"]) continue;

            DeskInstalledApp *item = resolveApp(bid, proxy);
            if (item) [result addObject:item];
        }
    }

    // Source C: Disk index fallback (for any valid app in /Applications, /var/jb/Applications, or /var/containers/Bundle/Application)
    for (NSString *bid in diskIndex) {
        NSDictionary *entry = diskIndex[bid];
        NSDictionary *info = entry[@"info"];
        NSArray *tags = info[@"SBAppTags"];
        if ([tags isKindOfClass:[NSArray class]] && [tags containsObject:@"hidden"]) continue;

        DeskInstalledApp *item = resolveApp(bid, nil);
        if (item) [result addObject:item];
    }

    [result sortUsingComparator:^NSComparisonResult(DeskInstalledApp *a, DeskInstalledApp *b) {
        return [a.displayName localizedCaseInsensitiveCompare:b.displayName];
    }];

    return result;
}

+ (BOOL)launchApplicationWithBundleID:(NSString *)bundleID {
    if (bundleID.length == 0) return NO;
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    if (!workspaceClass) return NO;

    LSApplicationWorkspace *workspace = [workspaceClass defaultWorkspace];
    if ([workspace respondsToSelector:@selector(openApplicationWithBundleID:)]) {
        return [workspace openApplicationWithBundleID:bundleID];
    }
    return NO;
}

+ (nullable UIImage *)iconForBundleID:(NSString *)bundleID {
    if (bundleID.length == 0) return nil;
    if ([UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) {
        CGFloat scale = [UIScreen mainScreen].scale;
        return [UIImage _applicationIconImageForBundleIdentifier:bundleID format:2 scale:scale];
    }
    return nil;
}

+ (void)exitToStockSpringBoard {
    notify_post("com.deskos.launcher.exitToSpringBoard");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIApplication *app = [UIApplication sharedApplication];
        SEL suspendSel = NSSelectorFromString(@"suspend");
        if ([app respondsToSelector:suspendSel]) {
            ((void (*)(id, SEL))objc_msgSend)(app, suspendSel);
        }
    });
}

+ (NSString *)activeTweakPrefsPath {
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:@"/var/jb/var/mobile/Library/Preferences"]) {
        return kDeskOSTweakPrefsPath;
    }
    return kDeskOSTweakPrefsFallbackPath;
}

+ (void)setSpringBoardReplacementEnabled:(BOOL)enabled {
    NSString *path = [self activeTweakPrefsPath];
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithContentsOfFile:path] ?: [NSMutableDictionary dictionary];
    dict[@"enabled"] = @(enabled);
    [dict writeToFile:path atomically:YES];
    notify_post("com.deskos.launcher.reloadPrefs");
}

+ (BOOL)isSpringBoardReplacementEnabled {
    NSString *path = [self activeTweakPrefsPath];
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:path];
    if (dict[@"enabled"] != nil) {
        return [dict[@"enabled"] boolValue];
    }
    return YES;
}

+ (double)processMemoryUsageMB {
    task_vm_info_data_t vmInfo;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    kern_return_t kr = task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vmInfo, &count);
    if (kr == KERN_SUCCESS) {
        return (double)vmInfo.phys_footprint / (1024.0 * 1024.0);
    }
    return 0.0;
}

+ (void)getSystemMemoryAvailableMB:(double *)availableMB totalMB:(double *)totalMB {
    if (totalMB) {
        *totalMB = (double)[NSProcessInfo processInfo].physicalMemory / (1024.0 * 1024.0);
    }
    if (availableMB) {
        vm_statistics64_data_t vmStats;
        mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
        kern_return_t kr = host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)&vmStats, &count);
        if (kr == KERN_SUCCESS) {
            vm_size_t pageSize = 0;
            host_page_size(mach_host_self(), &pageSize);
            uint64_t availableBytes = (uint64_t)(vmStats.free_count + vmStats.inactive_count + vmStats.purgeable_count) * (uint64_t)pageSize;
            *availableMB = (double)availableBytes / (1024.0 * 1024.0);
        } else {
            *availableMB = 0.0;
        }
    }
}

+ (void)registerDoubleHomeSwitcherObserver:(void (^)(void))handler {
    static int switcherToken = 0;
    if (switcherToken != 0) return;
    notify_register_dispatch("com.deskos.launcher.toggleMinimizedSwitcher", &switcherToken, dispatch_get_main_queue(), ^(int token) {
        if (handler) {
            handler();
        }
    });
}

+ (void)registerSingleHomeMinimizeAllObserver:(void (^)(void))handler {
    static int minimizeToken = 0;
    if (minimizeToken != 0) return;
    notify_register_dispatch("com.deskos.launcher.minimizeAllWindows", &minimizeToken, dispatch_get_main_queue(), ^(int token) {
        if (handler) {
            handler();
        }
    });
}

+ (void)notifyDeskOSBecameActive {
    notify_post("com.deskos.launcher.deskOSActive");
}

@end
