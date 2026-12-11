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
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    if (!workspaceClass) {
        return result;
    }

    LSApplicationWorkspace *workspace = [workspaceClass defaultWorkspace];
    NSArray *apps = nil;
    if ([workspace respondsToSelector:@selector(allInstalledApplications)]) {
        apps = [workspace allInstalledApplications];
    }
    if (apps.count == 0 && [workspace respondsToSelector:@selector(allApplications)]) {
        apps = [workspace allApplications];
    }
    if (apps.count == 0) {
        return result;
    }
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

    for (LSApplicationProxy *proxy in apps) {
        NSString *bundleID = nil;
        if ([proxy respondsToSelector:@selector(applicationIdentifier)]) {
            bundleID = proxy.applicationIdentifier;
        } else if ([proxy respondsToSelector:@selector(bundleIdentifier)]) {
            bundleID = proxy.bundleIdentifier;
        }
        if (bundleID.length == 0 || [bundleID isEqualToString:selfBundleID]) {
            continue;
        }

        // Skip hidden system UI services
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
        if (shouldSkip) {
            continue;
        }

        NSString *appType = [proxy respondsToSelector:@selector(applicationType)] ? proxy.applicationType : @"";
        if ([appType isEqualToString:@"Internal"]) {
            continue;
        }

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

        DeskInstalledApp *item = [[DeskInstalledApp alloc] init];
        item.bundleIdentifier = bundleID;
        item.displayName = name;
        item.isSystemApp = [appType isEqualToString:@"System"];
        [result addObject:item];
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

@end
