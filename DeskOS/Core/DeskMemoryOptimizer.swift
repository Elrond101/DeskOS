//
//  DeskMemoryOptimizer.swift
//  DeskOS
//
//  Strict memory budget manager tailored for iPad Air 2 (2GB RAM).
//

import UIKit

final class DeskMemoryOptimizer {
    static let shared = DeskMemoryOptimizer()

    /// Bounded NSCache for rendered vector icons & app icons (capped at 10 MB)
    let iconCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 120
        cache.totalCostLimit = 10 * 1024 * 1024
        return cache
    }()

    /// Bounded NSCache for small image thumbnails (capped at 8 MB)
    let thumbnailCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 40
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()

    private init() {}

    func purgeCaches() {
        iconCache.removeAllObjects()
        thumbnailCache.removeAllObjects()
        URLCache.shared.removeAllCachedResponses()
    }

    func processMemoryMB() -> Double {
        PrivateAppBridge.processMemoryUsageMB()
    }

    func systemMemoryStats() -> (availableMB: Double, totalMB: Double) {
        var avail: Double = 0
        var total: Double = 0
        PrivateAppBridge.getSystemMemoryAvailableMB(&avail, totalMB: &total)
        return (avail, total)
    }
}
