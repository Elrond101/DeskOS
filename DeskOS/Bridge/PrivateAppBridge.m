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
@property (nonatomic, readonly) NSString *applicationIdentifier;
@property (nonatomic, readonly) NSString *bundleIdentifier;
@property (nonatomic, readonly) NSString *localizedName;
@property (nonatomic, readonly) NSString *itemName;
@property (nonatomic, readonly) NSString *applicationType;
@property (nonatomic, readonly) NSArray<NSString *> *appTags;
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

+ (NSArray<DeskInstalledApp *> *)installedApplications {
    NSMutableArray<DeskInstalledApp *> *result = [NSMutableArray array];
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

    NSString *selfBundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"com.deskos.ipad";
    NSMutableSet<NSString *> *seenBundleIDs = [NSMutableSet set];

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
            NSString *bundleID = nil;
            if ([proxy respondsToSelector:@selector(applicationIdentifier)]) {
                bundleID = proxy.applicationIdentifier;
            } else if ([proxy respondsToSelector:@selector(bundleIdentifier)]) {
                bundleID = proxy.bundleIdentifier;
            }
            if (bundleID.length == 0 || [bundleID isEqualToString:selfBundleID] || [seenBundleIDs containsObject:bundleID]) {
                continue;
            }

            if ([proxy respondsToSelector:@selector(appTags)]) {
                NSArray *tags = proxy.appTags;
                if ([tags containsObject:@"hidden"]) {
                    continue;
                }
            }

            BOOL shouldSkip = NO;
            for (NSString *prefix in hiddenPrefixes) {
                if ([bundleID hasPrefix:prefix]) {
                    shouldSkip = YES;
                    break;
                }
            }
            if (shouldSkip) continue;

            NSString *appType = [proxy respondsToSelector:@selector(applicationType)] ? proxy.applicationType : @"";
            if ([appType isEqualToString:@"Internal"]) continue;

            NSString *name = nil;
            if ([proxy respondsToSelector:@selector(localizedNameForContext:)]) {
                name = [proxy localizedNameForContext:nil];
            }
            if (name.length == 0 && [proxy respondsToSelector:@selector(localizedName)]) {
                name = proxy.localizedName;
            }
            if (name.length == 0 && [proxy respondsToSelector:@selector(itemName)]) {
                name = proxy.itemName;
            }
            if (name.length == 0) {
                name = [bundleID componentsSeparatedByString:@"."].lastObject ?: bundleID;
            }

            [seenBundleIDs addObject:bundleID];
            DeskInstalledApp *item = [[DeskInstalledApp alloc] init];
            item.bundleIdentifier = bundleID;
            item.displayName = name;
            item.isSystemApp = [appType isEqualToString:@"System"] || [bundleID hasPrefix:@"com.apple."];
            [result addObject:item];
        }
    }

    // Always supplement with unsandboxed filesystem scan so BOTH third-party and iPad system apps appear reliably
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray<NSDictionary *> *scanTargets = [NSMutableArray array];

    // 1) User & TrollStore apps under /var/containers/Bundle/Application/<UUID>/*.app
    NSString *userAppsRoot = @"/var/containers/Bundle/Application";
    NSArray<NSString *> *uuids = [fm contentsOfDirectoryAtPath:userAppsRoot error:nil];
    for (NSString *uuid in uuids) {
        NSString *uuidDir = [userAppsRoot stringByAppendingPathComponent:uuid];
        NSArray<NSString *> *sub = [fm contentsOfDirectoryAtPath:uuidDir error:nil];
        for (NSString *entry in sub) {
            if ([entry hasSuffix:@".app"]) {
                [scanTargets addObject:@{ @"path": [uuidDir stringByAppendingPathComponent:entry], @"isSystem": @NO }];
            }
        }
    }

    // 2) System & Jailbreak apps under /Applications, /System/Applications, and /var/jb/Applications
    for (NSString *sysRoot in @[@"/Applications", @"/System/Applications", @"/var/jb/Applications"]) {
        NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:sysRoot error:nil];
        for (NSString *entry in entries) {
            if ([entry hasSuffix:@".app"]) {
                BOOL isSys = ![sysRoot isEqualToString:@"/var/jb/Applications"];
                [scanTargets addObject:@{ @"path": [sysRoot stringByAppendingPathComponent:entry], @"isSystem": @(isSys) }];
            }
        }
    }

    NSDictionary<NSString *, NSString *> *knownSystemNames = @{
        @"com.apple.mobilesafari": @"Safari 浏览器",
        @"com.apple.Preferences": @"设置",
        @"com.apple.mobilenotes": @"备忘录",
        @"com.apple.DocumentsApp": @"文件",
        @"com.apple.mobileslideshow": @"照片",
        @"com.apple.camera": @"相机",
        @"com.apple.mobilecal": @"日历",
        @"com.apple.reminders": @"提醒事项",
        @"com.apple.mobiletimer": @"时钟",
        @"com.apple.AppStore": @"App Store",
        @"com.apple.iBooks": @"图书",
        @"com.apple.Maps": @"地图",
        @"com.apple.Music": @"音乐",
        @"com.apple.mobilemail": @"邮件",
        @"com.apple.MobileSMS": @"信息",
        @"com.apple.facetime": @"FaceTime 通话",
        @"com.apple.shortcuts": @"快捷指令",
        @"com.apple.podcasts": @"播客",
        @"com.apple.VoiceMemos": @"语音备忘录",
        @"com.apple.PhotoBooth": @"Photo Booth",
        @"com.apple.MobileAddressBook": @"通讯录",
        @"com.apple.tv": @"视频 / TV"
    };

    for (NSDictionary *target in scanTargets) {
        NSString *appPath = target[@"path"];
        NSString *plistPath = [appPath stringByAppendingPathComponent:@"Info.plist"];
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:plistPath];
        NSString *bundleID = info[@"CFBundleIdentifier"];
        if (bundleID.length == 0 || [bundleID isEqualToString:selfBundleID] || [seenBundleIDs containsObject:bundleID]) {
            continue;
        }
        BOOL shouldSkip = NO;
        for (NSString *prefix in hiddenPrefixes) {
            if ([bundleID hasPrefix:prefix]) {
                shouldSkip = YES;
                break;
            }
        }
        if (shouldSkip) continue;

        NSArray *tags = info[@"SBAppTags"];
        if ([tags isKindOfClass:[NSArray class]] && [tags containsObject:@"hidden"]) continue;

        NSString *name = knownSystemNames[bundleID];
        if (name.length == 0) {
            for (NSString *lproj in @[@"zh_CN.lproj", @"zh-Hans.lproj", @"zh_Hans.lproj"]) {
                NSString *stringsPath = [[appPath stringByAppendingPathComponent:lproj] stringByAppendingPathComponent:@"InfoPlist.strings"];
                NSDictionary *loc = [NSDictionary dictionaryWithContentsOfFile:stringsPath];
                if (loc[@"CFBundleDisplayName"]) {
                    name = loc[@"CFBundleDisplayName"];
                    break;
                }
                if (loc[@"CFBundleName"]) {
                    name = loc[@"CFBundleName"];
                    break;
                }
            }
        }
        if (name.length == 0) name = info[@"CFBundleDisplayName"];
        if (name.length == 0) name = info[@"CFBundleName"];
        if (name.length == 0) name = [[appPath lastPathComponent] stringByDeletingPathExtension];

        [seenBundleIDs addObject:bundleID];
        DeskInstalledApp *item = [[DeskInstalledApp alloc] init];
        item.bundleIdentifier = bundleID;
        item.displayName = name;
        item.isSystemApp = [target[@"isSystem"] boolValue] || [bundleID hasPrefix:@"com.apple."];
        [result addObject:item];
    }

    // Guaranteed core iPad system apps check: ensures built-in apps always appear even if /Applications is restricted
    LSApplicationWorkspace *wsCheck = workspaceClass ? [workspaceClass defaultWorkspace] : nil;
    SEL isInstalledSel = NSSelectorFromString(@"applicationIsInstalled:");
    for (NSString *sysBundleID in knownSystemNames) {
        if ([seenBundleIDs containsObject:sysBundleID]) continue;

        BOOL available = NO;
        if (wsCheck && [wsCheck respondsToSelector:isInstalledSel]) {
            available = ((BOOL (*)(id, SEL, NSString *))objc_msgSend)(wsCheck, isInstalledSel, sysBundleID);
        }
        if (!available) {
            // Fallback: check if system icon exists for this bundle ID
            available = ([self iconForBundleID:sysBundleID] != nil);
        }
        if (available) {
            [seenBundleIDs addObject:sysBundleID];
            DeskInstalledApp *item = [[DeskInstalledApp alloc] init];
            item.bundleIdentifier = sysBundleID;
            item.displayName = knownSystemNames[sysBundleID];
            item.isSystemApp = YES;
            [result addObject:item];
        }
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
        // format 2 = 60x60 / iPad standard icon, scale = screen scale (2.0 on iPad Air 2)
        CGFloat scale = [UIScreen mainScreen].scale;
        return [UIImage _applicationIconImageForBundleIdentifier:bundleID format:2 scale:scale];
    }
    return nil;
}

+ (void)exitToStockSpringBoard {
    notify_post("com.deskos.launcher.exitToSpringBoard");
    // Also suspend app gracefully as fallback if tweak is not installed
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
