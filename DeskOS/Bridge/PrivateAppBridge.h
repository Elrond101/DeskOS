//
//  PrivateAppBridge.h
//  DeskOS
//
//  Lightweight Objective-C bridge for TrollStore / Jailbreak private APIs:
//  - LSApplicationWorkspace (enumerate & launch installed iPad apps)
//  - UIImage _applicationIconImageForBundleIdentifier:format:scale:
//  - Darwin notifications to communicate with DeskOSLauncher SpringBoard tweak
//  - Low-overhead Mach/VM memory telemetry for iPad Air 2 (2GB RAM)
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface DeskInstalledApp : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, assign) BOOL isSystemApp;
@end

@interface PrivateAppBridge : NSObject

/// Returns all user & visible system apps installed on the iPad (requires TrollStore / unsandboxed entitlements).
+ (NSArray<DeskInstalledApp *> *)installedApplications;

/// Launches an app by its bundle identifier via LSApplicationWorkspace.
+ (BOOL)launchApplicationWithBundleID:(NSString *)bundleID;

/// Fetches the crisp native app icon for a bundle identifier (cached by UIKit).
+ (nullable UIImage *)iconForBundleID:(NSString *)bundleID;

/// Sends a Darwin notification to DeskOSLauncher tweak to temporarily yield to stock SpringBoard.
+ (void)exitToStockSpringBoard;

/// Sends a Darwin notification to DeskOSLauncher tweak to toggle boot/Home-button replacement.
+ (void)setSpringBoardReplacementEnabled:(BOOL)enabled;

/// Returns whether DeskOSLauncher SpringBoard replacement is currently enabled.
+ (BOOL)isSpringBoardReplacementEnabled;

/// Returns current DeskOS process resident memory in MB (phys_footprint).
+ (double)processMemoryUsageMB;

/// Returns system-wide free + inactive (available) RAM and total RAM in MB.
+ (void)getSystemMemoryAvailableMB:(double *)availableMB totalMB:(double *)totalMB;

/// Registers Darwin notification listener for double-click Home button from DeskOSLauncher tweak.
+ (void)registerDoubleHomeSwitcherObserver:(void (^)(void))handler;

/// Registers Darwin notification listener for single-click Home button (minimize all open windows).
+ (void)registerSingleHomeMinimizeAllObserver:(void (^)(void))handler;

/// Notifies DeskOSLauncher tweak that DeskOS has become active again (resets temporary SpringBoard yield).
+ (void)notifyDeskOSBecameActive;

/// Asks DeskOSLauncher (running inside SpringBoard) to refresh Documents/DeskOS/springboard_apps.json.
+ (void)requestSpringBoardAppListRefresh;

/// Registers observer called when SpringBoard finishes writing springboard_apps.json.
+ (void)registerAppListReadyObserver:(void (^)(void))handler;

/// Returns a human-readable diagnostic report of all app discovery sources & any filesystem errors.
+ (NSString *)diagnosticAppDiscoveryReport;

@end

NS_ASSUME_NONNULL_END
