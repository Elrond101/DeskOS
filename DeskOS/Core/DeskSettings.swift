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

enum WidgetAccentTheme: String, CaseIterable {
    case blue = "blue"
    case teal = "teal"
    case amber = "amber"
    case rose = "rose"
    case mint = "mint"
    case minimalWhite = "minimalWhite"

    var title: String {
        switch self {
        case .blue: return "星海蓝"
        case .teal: return "极光青"
        case .amber: return "琥珀金"
        case .rose: return "樱花粉"
        case .mint: return "翡翠绿"
        case .minimalWhite: return "极简白"
        }
    }

    var color: UIColor {
        switch self {
        case .blue: return UIColor(red: 0.28, green: 0.66, blue: 1.0, alpha: 1.0)
        case .teal: return UIColor(red: 0.22, green: 0.84, blue: 0.86, alpha: 1.0)
        case .amber: return UIColor(red: 1.0, green: 0.80, blue: 0.28, alpha: 1.0)
        case .rose: return UIColor(red: 1.0, green: 0.48, blue: 0.66, alpha: 1.0)
        case .mint: return UIColor(red: 0.30, green: 0.84, blue: 0.56, alpha: 1.0)
        case .minimalWhite: return UIColor(white: 0.96, alpha: 1.0)
        }
    }
}

enum WidgetCardStyle: String, CaseIterable {
    case darkGlass = "darkGlass"
    case indigoGlass = "indigoGlass"
    case charcoalGlass = "charcoalGlass"
    case ultraClear = "ultraClear"

    var title: String {
        switch self {
        case .darkGlass: return "深空暗黑磨砂"
        case .indigoGlass: return "极光深靛蓝"
        case .charcoalGlass: return "暖炭雾灰"
        case .ultraClear: return "高通透极简玻璃"
        }
    }

    var backgroundColor: UIColor {
        switch self {
        case .darkGlass: return UIColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 0.82)
        case .indigoGlass: return UIColor(red: 0.11, green: 0.15, blue: 0.28, alpha: 0.78)
        case .charcoalGlass: return UIColor(red: 0.17, green: 0.17, blue: 0.18, alpha: 0.82)
        case .ultraClear: return UIColor(red: 0.14, green: 0.16, blue: 0.22, alpha: 0.42)
        }
    }
}

struct DeskTodoItem: Codable, Equatable {
    let id: String
    var title: String
    var isDone: Bool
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

    var showTodoWidget: Bool {
        get {
            if defaults.object(forKey: "showTodoWidget") == nil { return false }
            return defaults.bool(forKey: "showTodoWidget")
        }
        set { defaults.set(newValue, forKey: "showTodoWidget"); notify() }
    }

    var showClockSeconds: Bool {
        get { defaults.bool(forKey: "showClockSeconds") }
        set { defaults.set(newValue, forKey: "showClockSeconds"); notify() }
    }

    var widgetAccentTheme: WidgetAccentTheme {
        get { WidgetAccentTheme(rawValue: defaults.string(forKey: "widgetAccentTheme") ?? "") ?? .blue }
        set { defaults.set(newValue.rawValue, forKey: "widgetAccentTheme"); notify() }
    }

    var widgetCardStyle: WidgetCardStyle {
        get { WidgetCardStyle(rawValue: defaults.string(forKey: "widgetCardStyle") ?? "") ?? .darkGlass }
        set { defaults.set(newValue.rawValue, forKey: "widgetCardStyle"); notify() }
    }

    var todoItems: [DeskTodoItem] {
        get {
            if let data = defaults.data(forKey: "deskTodoItems"),
               let items = try? JSONDecoder().decode([DeskTodoItem].self, from: data) {
                return items
            }
            return [
                DeskTodoItem(id: "t1", title: "整理今日课程 PDF 笔记", isDone: false),
                DeskTodoItem(id: "t2", title: "复习重点章节", isDone: false)
            ]
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: "deskTodoItems")
            }
        }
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
        for key in ["clock", "system", "scratchpad", "todo"] {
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
