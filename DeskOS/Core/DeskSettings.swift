//
//  DeskSettings.swift
//  DeskOS
//

import Foundation
import UIKit

extension Notification.Name {
    static let deskSettingsDidChange = Notification.Name("com.deskos.settingsDidChange")
}

enum DocumentOpenMode: String, Codable, CaseIterable {
    case builtIn = "builtIn"
    case quickLook = "quickLook"
    case externalShare = "externalShare"

    var title: String {
        switch self {
        case .builtIn: return "内置极简批注/阅读"
        case .quickLook: return "系统 QuickLook 极速预览"
        case .externalShare: return "调用第三方 App 打开"
        }
    }
}

enum WallpaperPreset: String, CaseIterable {
    case monterey = "monterey"
    case sonoma = "sonoma"
    case midnight = "midnight"
    case nordic = "nordic"
    case dawn = "dawn"
    case custom = "custom"

    var title: String {
        switch self {
        case .monterey: return "星夜深蓝"
        case .sonoma: return "极光青蓝"
        case .midnight: return "石墨暗夜"
        case .nordic: return "北欧雾灰"
        case .dawn: return "晨曦暖光"
        case .custom: return "自定义相册壁纸"
        }
    }

    var gradientColors: [CGColor] {
        switch self {
        case .monterey:
            return [
                UIColor(red: 0.08, green: 0.11, blue: 0.24, alpha: 1).cgColor,
                UIColor(red: 0.18, green: 0.14, blue: 0.36, alpha: 1).cgColor,
                UIColor(red: 0.07, green: 0.22, blue: 0.34, alpha: 1).cgColor
            ]
        case .sonoma:
            return [
                UIColor(red: 0.05, green: 0.18, blue: 0.28, alpha: 1).cgColor,
                UIColor(red: 0.09, green: 0.35, blue: 0.44, alpha: 1).cgColor,
                UIColor(red: 0.15, green: 0.25, blue: 0.38, alpha: 1).cgColor
            ]
        case .midnight:
            return [
                UIColor(red: 0.09, green: 0.10, blue: 0.12, alpha: 1).cgColor,
                UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 1).cgColor,
                UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1).cgColor
            ]
        case .nordic:
            return [
                UIColor(red: 0.19, green: 0.24, blue: 0.30, alpha: 1).cgColor,
                UIColor(red: 0.29, green: 0.35, blue: 0.42, alpha: 1).cgColor,
                UIColor(red: 0.22, green: 0.28, blue: 0.35, alpha: 1).cgColor
            ]
        case .dawn:
            return [
                UIColor(red: 0.18, green: 0.15, blue: 0.28, alpha: 1).cgColor,
                UIColor(red: 0.44, green: 0.24, blue: 0.36, alpha: 1).cgColor,
                UIColor(red: 0.62, green: 0.38, blue: 0.32, alpha: 1).cgColor
            ]
        case .custom:
            return WallpaperPreset.monterey.gradientColors
        }
    }
}

enum IconGridDensity: String, CaseIterable {
    case compact = "compact"
    case comfortable = "comfortable"
    case large = "large"

    var title: String {
        switch self {
        case .compact: return "紧凑 (适合文件较多)"
        case .comfortable: return "舒适 (iPad Air 2 推荐)"
        case .large: return "大图标"
        }
    }

    var cellSize: CGSize {
        switch self {
        case .compact: return CGSize(width: 92, height: 102)
        case .comfortable: return CGSize(width: 106, height: 114)
        case .large: return CGSize(width: 122, height: 128)
        }
    }

    var iconDimension: CGFloat {
        switch self {
        case .compact: return 54
        case .comfortable: return 62
        case .large: return 72
        }
    }
}

final class DeskSettings {
    static let shared = DeskSettings()
    private let defaults = UserDefaults.standard

    private init() {}

    // MARK: - Appearance & Performance
    var wallpaperPreset: WallpaperPreset {
        get { WallpaperPreset(rawValue: defaults.string(forKey: "wallpaperPreset") ?? "") ?? .monterey }
        set { defaults.set(newValue.rawValue, forKey: "wallpaperPreset"); notify() }
    }

    var iconDensity: IconGridDensity {
        get { IconGridDensity(rawValue: defaults.string(forKey: "iconDensity") ?? "") ?? .comfortable }
        set { defaults.set(newValue.rawValue, forKey: "iconDensity"); notify() }
    }

    /// Ultra-lightweight mode: replaces GPU-heavy UIVisualEffectView blur with crisp translucent solid fills
    /// Recommended ON by default for iPad Air 2 (A8X) for 60fps locked fluidity.
    var performanceMode: Bool {
        get {
            if defaults.object(forKey: "performanceMode") == nil { return true }
            return defaults.bool(forKey: "performanceMode")
        }
        set { defaults.set(newValue, forKey: "performanceMode"); notify() }
    }

    // MARK: - Modular Desktop Widgets
    var showClockWidget: Bool {
        get {
            if defaults.object(forKey: "showClockWidget") == nil { return true }
            return defaults.bool(forKey: "showClockWidget")
        }
        set { defaults.set(newValue, forKey: "showClockWidget"); notify() }
    }

    var showSystemMonitorWidget: Bool {
        get {
            if defaults.object(forKey: "showSystemMonitorWidget") == nil { return true }
            return defaults.bool(forKey: "showSystemMonitorWidget")
        }
        set { defaults.set(newValue, forKey: "showSystemMonitorWidget"); notify() }
    }

    var showScratchpadWidget: Bool {
        get {
            if defaults.object(forKey: "showScratchpadWidget") == nil { return true }
            return defaults.bool(forKey: "showScratchpadWidget")
        }
        set { defaults.set(newValue, forKey: "showScratchpadWidget"); notify() }
    }

    var scratchpadText: String {
        get { defaults.string(forKey: "scratchpadText") ?? "今日待办：\n• 整理学习资料文件夹\n• 批注 PDF 讲义" }
        set { defaults.set(newValue, forKey: "scratchpadText") }
    }

    func savedWidgetOrigin(for key: String) -> CGPoint? {
        guard let str = defaults.string(forKey: "widgetPos.\(key)") else { return nil }
        let parts = str.split(separator: ",")
        guard parts.count == 2, let x = Double(parts[0]), let y = Double(parts[1]) else { return nil }
        return CGPoint(x: x, y: y)
    }

    func saveWidgetOrigin(_ origin: CGPoint, for key: String) {
        defaults.set("\(origin.x),\(origin.y)", forKey: "widgetPos.\(key)")
    }

    func resetWidgetPositions() {
        for key in ["clock", "system", "scratchpad"] {
            defaults.removeObject(forKey: "widgetPos.\(key)")
        }
        notify()
    }

    // MARK: - Desktop 2D Grid Slot Persistence
    func savedDesktopIconSlot(for fileName: String) -> (col: Int, row: Int)? {
        guard let map = defaults.dictionary(forKey: "desktopIconSlots") as? [String: String],
              let val = map[fileName] else { return nil }
        let parts = val.split(separator: ",")
        guard parts.count == 2, let c = Int(parts[0]), let r = Int(parts[1]) else { return nil }
        return (c, r)
    }

    func saveDesktopIconSlot(col: Int, row: Int, for fileName: String) {
        var map = (defaults.dictionary(forKey: "desktopIconSlots") as? [String: String]) ?? [:]
        map[fileName] = "\(col),\(row)"
        defaults.set(map, forKey: "desktopIconSlots")
    }

    // MARK: - Per-Format Default Open Handlers
    func defaultOpenMode(for kind: DeskFileKind) -> DocumentOpenMode {
        let key = "openMode.\(kind.rawValue)"
        if let raw = defaults.string(forKey: key), let mode = DocumentOpenMode(rawValue: raw) {
            return mode
        }
        // Smart defaults: PDF & Notes use built-in ultra-light reader/annotator; PPT/Word/Excel use QuickLook
        switch kind {
        case .pdf, .note:
            return .builtIn
        case .ppt, .word, .excel, .image, .audio, .video:
            return .quickLook
        default:
            return .quickLook
        }
    }

    func setDefaultOpenMode(_ mode: DocumentOpenMode, for kind: DeskFileKind) {
        defaults.set(mode.rawValue, forKey: "openMode.\(kind.rawValue)")
        notify()
    }

    // MARK: - Pinned Dock Apps
    var pinnedDockBundleIDs: [String] {
        get {
            defaults.stringArray(forKey: "pinnedDockBundleIDs") ?? [
                "com.apple.mobilesafari",
                "com.apple.mobilenotes",
                "com.apple.DocumentsApp",
                "com.apple.Preferences"
            ]
        }
        set {
            defaults.set(newValue, forKey: "pinnedDockBundleIDs")
            notify()
        }
    }

    private func notify() {
        NotificationCenter.default.post(name: .deskSettingsDidChange, object: nil)
    }
}
