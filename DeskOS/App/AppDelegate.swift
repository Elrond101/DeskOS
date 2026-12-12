//
//  AppDelegate.swift
//  DeskOS
//

import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?
    private var desktopVC: DesktopViewController?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // Ensure workspace directories exist on disk
        DeskFileManager.shared.bootstrapDirectories()

        let win = UIWindow(frame: UIScreen.main.bounds)
        win.overrideUserInterfaceStyle = .dark
        let rootVC = DesktopViewController()
        self.desktopVC = rootVC
        win.rootViewController = rootVC
        win.backgroundColor = UIColor(red: 0.07, green: 0.09, blue: 0.14, alpha: 1.0)
        win.makeKeyAndVisible()
        self.window = win
        PrivateAppBridge.notifyDeskOSBecameActive()
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Reactivate DeskOSLauncher Home button hooks & sync any files saved via WeChat -> Files/DeskOS
        PrivateAppBridge.notifyDeskOSBecameActive()
        desktopVC?.reloadDesktop()
    }

    func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        if url.scheme == "deskos" {
            return true
        }
        // Import incoming shared file directly onto the Desktop as a copy
        if url.isFileURL {
            _ = DeskFileManager.shared.importExternalFile(from: url, into: DeskFileManager.shared.desktopURL)
            desktopVC?.reloadDesktop()
            return true
        }
        return false
    }

    func applicationDidReceiveMemoryWarning(_ application: UIApplication) {
        // Immediately purge non-essential image/icon caches on iPad Air 2 (2GB RAM)
        DeskMemoryOptimizer.shared.purgeCaches()
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        return .landscape
    }
}
