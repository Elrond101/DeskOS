//
//  DeskFileManager.swift
//  DeskOS
//
//  Maps the DeskOS Desktop directly to the App's Documents/ root directory,
//  which iOS Files App exposes as "我的 iPad / DeskOS" (via UIFileSharingEnabled).
//  Files saved from WeChat / QQ / Safari -> "储存到文件 -> 我的 iPad / DeskOS"
//  automatically appear on the Desktop in their exact folder hierarchy!
//

import Foundation
import UIKit

extension Notification.Name {
    static let deskFileSystemDidChange = Notification.Name("com.deskos.fileSystemDidChange")
}

final class DeskFileManager {
    static let shared = DeskFileManager()

    private let fm = FileManager.default
    private var directoryWatcher: DispatchSourceFileSystemObject?
    private var watchedFD: Int32 = -1
    private var mappedExternalDesktopURL: URL?

    /// App Documents directory
    var documentsRootURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask).first!
    }

    /// Hidden metadata root (.DeskOSMeta) so internal JSON/cache files stay invisible in iOS Files App & Desktop
    var metaRootURL: URL {
        documentsRootURL.appendingPathComponent(".DeskOSMeta", isDirectory: true)
    }

    /// Legacy alias kept for compatibility with internal stores (pdf progress, wallpaper, springboard_apps.json)
    var rootURL: URL {
        metaRootURL
    }

    /// Desktop directory: uses user-bound "我的 iPad / DeskOS" folder if configured, otherwise Documents/
    var desktopURL: URL {
        mappedExternalDesktopURL ?? documentsRootURL
    }

    var boundDesktopFolderName: String? {
        mappedExternalDesktopURL?.lastPathComponent
    }

    var trashURL: URL {
        documentsRootURL.appendingPathComponent(".Trash", isDirectory: true)
    }

    var annotationsURL: URL {
        metaRootURL.appendingPathComponent("Annotations", isDirectory: true)
    }

    var customWallpaperURL: URL {
        metaRootURL.appendingPathComponent("custom_wallpaper.jpg")
    }

    private init() {}

    func bootstrapDirectories() {
        let dirs = [documentsRootURL, metaRootURL, trashURL, annotationsURL]
        for dir in dirs where !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        migrateFromLegacyDesktopIfNeeded()
        restoreBoundExternalDesktopFolder()
        startDesktopDirectoryWatcher()

        // Seed starter folders & welcome guide ONLY on a brand-new install
        let seededKey = "deskos.didSeedInitialDesktop.v1"
        if !UserDefaults.standard.bool(forKey: seededKey) {
            UserDefaults.standard.set(true, forKey: seededKey)
            _ = createFolder(named: "学习资料", in: desktopURL)
            _ = createFolder(named: "办公文档", in: desktopURL)
            let welcomeNote = """
            # 欢迎使用 DeskOS (iPad Air 2 专享版)

            DeskOS 桌面已直接映射为系统「文件」App 中的 **「我的 iPad / DeskOS」** 目录！
            在微信、QQ、Safari 中点击「储存到文件 → 我的 iPad → DeskOS」，文件就会直接出现在桌面上。
            """
            _ = createNote(named: "使用指南.md", content: welcomeNote, in: desktopURL)
        }
    }

    /// Non-destructively migrates v1.0-v1.2 data from Documents/DeskOS/Desktop/ to Documents/ (我的 iPad/DeskOS)
    private func migrateFromLegacyDesktopIfNeeded() {
        let migratedKey = "deskos.didMigrateToDocumentsRoot.v130"
        guard !UserDefaults.standard.bool(forKey: migratedKey) else { return }
        UserDefaults.standard.set(true, forKey: migratedKey)

        let legacyRoot = documentsRootURL.appendingPathComponent("DeskOS", isDirectory: true)
        let legacyDesktop = legacyRoot.appendingPathComponent("Desktop", isDirectory: true)
        let legacyTrash = legacyRoot.appendingPathComponent(".Trash", isDirectory: true)

        if fm.fileExists(atPath: legacyDesktop.path) {
            let oldItems = (try? fm.contentsOfDirectory(at: legacyDesktop, includingPropertiesForKeys: nil, options: [])) ?? []
            for item in oldItems {
                let dest = uniqueURL(for: desktopURL.appendingPathComponent(item.lastPathComponent))
                try? fm.moveItem(at: item, to: dest)
            }
        }
        if fm.fileExists(atPath: legacyTrash.path) {
            let oldTrash = (try? fm.contentsOfDirectory(at: legacyTrash, includingPropertiesForKeys: nil, options: [])) ?? []
            for item in oldTrash {
                let dest = uniqueURL(for: trashURL.appendingPathComponent(item.lastPathComponent))
                try? fm.moveItem(at: item, to: dest)
            }
        }
        // Migrate metadata files (pdf progress, custom wallpaper, springboard_apps.json)
        for metaFile in ["pdf_reading_progress.json", "custom_wallpaper.jpg", "springboard_apps.json"] {
            let oldFile = legacyRoot.appendingPathComponent(metaFile)
            let newFile = metaRootURL.appendingPathComponent(metaFile)
            if fm.fileExists(atPath: oldFile.path) && !fm.fileExists(atPath: newFile.path) {
                try? fm.moveItem(at: oldFile, to: newFile)
            }
        }
        // Remove legacy DeskOS folder only if now empty
        if fm.fileExists(atPath: legacyRoot.path) {
            try? fm.removeItem(at: legacyDesktop)
            try? fm.removeItem(at: legacyTrash)
            let remaining = (try? fm.contentsOfDirectory(at: legacyRoot, includingPropertiesForKeys: nil)) ?? []
            if remaining.isEmpty {
                try? fm.removeItem(at: legacyRoot)
            }
        }
    }

    /// Binds a real folder from iOS Files ("我的 iPad / DeskOS" or iCloud) as the live DeskOS Desktop
    @discardableResult
    func bindExternalDesktopFolder(_ folderURL: URL) -> Bool {
        let accessed = folderURL.startAccessingSecurityScopedResource()
        guard let bookmark = try? folderURL.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else {
            if accessed { folderURL.stopAccessingSecurityScopedResource() }
            return false
        }
        UserDefaults.standard.set(bookmark, forKey: "deskos.mappedDesktopBookmark")
        if let prev = mappedExternalDesktopURL {
            prev.stopAccessingSecurityScopedResource()
        }
        mappedExternalDesktopURL = folderURL
        restartDesktopDirectoryWatcher()
        notifyChange()
        return true
    }

    func unbindExternalDesktopFolder() {
        if let prev = mappedExternalDesktopURL {
            prev.stopAccessingSecurityScopedResource()
        }
        mappedExternalDesktopURL = nil
        UserDefaults.standard.removeObject(forKey: "deskos.mappedDesktopBookmark")
        restartDesktopDirectoryWatcher()
        notifyChange()
    }

    private func restoreBoundExternalDesktopFolder() {
        guard let data = UserDefaults.standard.data(forKey: "deskos.mappedDesktopBookmark") else { return }
        var isStale = false
        if let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale) {
            if url.startAccessingSecurityScopedResource() {
                mappedExternalDesktopURL = url
            }
        }
    }

    private func restartDesktopDirectoryWatcher() {
        directoryWatcher?.cancel()
        directoryWatcher = nil
        startDesktopDirectoryWatcher()
    }

    /// Watches active desktopURL so files saved from WeChat appear on the Desktop immediately
    private func startDesktopDirectoryWatcher() {
        guard directoryWatcher == nil else { return }
        let fd = open(desktopURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        watchedFD = fd
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self] in
            self?.notifyChange()
        }
        source.setCancelHandler { [weak self] in
            if let fd = self?.watchedFD, fd >= 0 {
                close(fd)
                self?.watchedFD = -1
            }
        }
        source.resume()
        directoryWatcher = source
    }

    func items(in directory: URL) -> [DeskFileItem] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .isHiddenKey]
        guard let urls = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            return []
        }

        var list: [DeskFileItem] = []
        list.reserveCapacity(urls.count)

        for url in urls {
            let name = url.lastPathComponent
            if name.hasPrefix(".") || name == "Inbox" { continue }

            let values = try? url.resourceValues(forKeys: Set(keys))
            let isDir = values?.isDirectory ?? false
            let size = Int64(values?.fileSize ?? 0)
            let modDate = values?.contentModificationDate ?? Date.distantPast
            let kind = DeskFileKind.classify(url: url, isDirectory: isDir)

            var bundleID: String?
            if kind == .appShortcut, let data = try? Data(contentsOf: url),
               let payload = try? JSONDecoder().decode(AppShortcutPayload.self, from: data) {
                bundleID = payload.bundleIdentifier
            }

            list.append(DeskFileItem(
                url: url,
                name: name,
                isDirectory: isDir,
                kind: kind,
                fileSize: size,
                modificationDate: modDate,
                appBundleID: bundleID
            ))
        }

        return list.sorted { a, b in
            if a.isDirectory != b.isDirectory {
                return a.isDirectory
            }
            return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
        }
    }

    func uniqueURL(for desiredURL: URL) -> URL {
        if !fm.fileExists(atPath: desiredURL.path) {
            return desiredURL
        }
        let dir = desiredURL.deletingLastPathComponent()
        let ext = desiredURL.pathExtension
        let base = ext.isEmpty ? desiredURL.lastPathComponent : desiredURL.deletingPathExtension().lastPathComponent

        var index = 2
        while true {
            let candidateName = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            let candidate = dir.appendingPathComponent(candidateName)
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
            index += 1
        }
    }

    @discardableResult
    func createFolder(named name: String, in directory: URL) -> URL? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let folderName = trimmed.isEmpty ? "新建文件夹" : trimmed
        let target = uniqueURL(for: directory.appendingPathComponent(folderName, isDirectory: true))
        do {
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            notifyChange()
            return target
        } catch {
            return nil
        }
    }

    @discardableResult
    func createNote(named name: String, content: String = "", in directory: URL) -> URL? {
        var finalName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if finalName.isEmpty { finalName = "未命名笔记.md" }
        if !finalName.lowercased().hasSuffix(".md") && !finalName.lowercased().hasSuffix(".txt") {
            finalName += ".md"
        }
        let target = uniqueURL(for: directory.appendingPathComponent(finalName))
        do {
            try content.write(to: target, atomically: true, encoding: .utf8)
            notifyChange()
            return target
        } catch {
            return nil
        }
    }

    @discardableResult
    func createBlankPDFNotebook(named name: String, pageCount: Int = 3, ruled: Bool = true, in directory: URL) -> URL? {
        var finalName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if finalName.isEmpty { finalName = "新建手写笔记本.pdf" }
        if !finalName.lowercased().hasSuffix(".pdf") {
            finalName += ".pdf"
        }
        let target = uniqueURL(for: directory.appendingPathComponent(finalName))

        let pageBounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)
        let data = renderer.pdfData { ctx in
            for page in 0..<max(1, pageCount) {
                ctx.beginPage()
                UIColor(red: 0.99, green: 0.99, blue: 0.98, alpha: 1.0).setFill()
                ctx.fill(pageBounds)

                if ruled {
                    let lineColor = UIColor(white: 0.86, alpha: 1.0)
                    lineColor.setStroke()
                    let path = UIBezierPath()
                    path.lineWidth = 0.6
                    var y: CGFloat = 72
                    while y < pageBounds.height - 48 {
                        path.move(to: CGPoint(x: 44, y: y))
                        path.addLine(to: CGPoint(x: pageBounds.width - 44, y: y))
                        y += 28
                    }
                    path.stroke()
                }

                let footer = "\(page + 1)" as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 10),
                    .foregroundColor: UIColor(white: 0.6, alpha: 1.0)
                ]
                let size = footer.size(withAttributes: attrs)
                footer.draw(at: CGPoint(x: (pageBounds.width - size.width) / 2, y: pageBounds.height - 30), withAttributes: attrs)
            }
        }

        do {
            try data.write(to: target, options: .atomic)
            notifyChange()
            return target
        } catch {
            return nil
        }
    }

    @discardableResult
    func createAppShortcut(bundleID: String, displayName: String, in directory: URL) -> URL? {
        if let existing = existingAppShortcutURL(bundleID: bundleID, in: directory) {
            return existing
        }
        let safeName = displayName.replacingOccurrences(of: "/", with: "-")
        let target = uniqueURL(for: directory.appendingPathComponent("\(safeName).deskapp"))
        let payload = AppShortcutPayload(bundleIdentifier: bundleID, displayName: displayName)
        guard let data = try? JSONEncoder().encode(payload) else { return nil }
        do {
            try data.write(to: target, options: .atomic)
            notifyChange()
            return target
        } catch {
            return nil
        }
    }

    func existingAppShortcutURL(bundleID: String, in directory: URL) -> URL? {
        for item in items(in: directory) where item.kind == .appShortcut && item.appBundleID == bundleID {
            return item.url
        }
        return nil
    }

    func desktopAppShortcutBundleIDs() -> Set<String> {
        var set = Set<String>()
        for item in items(in: desktopURL) where item.kind == .appShortcut {
            if let id = item.appBundleID {
                set.insert(id)
            }
        }
        return set
    }

    func removeAppShortcut(bundleID: String, in directory: URL) {
        if let url = existingAppShortcutURL(bundleID: bundleID, in: directory) {
            try? fm.removeItem(at: url)
            notifyChange()
        }
    }

    @discardableResult
    func mergeItemsIntoNewFolder(firstURL: URL, secondURL: URL, folderName: String = "新建文件夹", in directory: URL) -> URL? {
        guard firstURL != secondURL else { return nil }
        guard let newFolder = createFolder(named: folderName, in: directory) else { return nil }
        _ = moveItem(at: firstURL, toDirectory: newFolder)
        _ = moveItem(at: secondURL, toDirectory: newFolder)
        return newFolder
    }

    @discardableResult
    func importExternalFile(from sourceURL: URL, into directory: URL) -> URL? {
        let scoped = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if scoped { sourceURL.stopAccessingSecurityScopedResource() }
        }
        let target = uniqueURL(for: directory.appendingPathComponent(sourceURL.lastPathComponent))
        do {
            try fm.copyItem(at: sourceURL, to: target)
            notifyChange()
            return target
        } catch {
            return nil
        }
    }

    @discardableResult
    func moveItem(at sourceURL: URL, toDirectory destDir: URL) -> Bool {
        if sourceURL == destDir { return false }
        if destDir.path.hasPrefix(sourceURL.path + "/") { return false }
        let target = uniqueURL(for: destDir.appendingPathComponent(sourceURL.lastPathComponent))
        do {
            try fm.moveItem(at: sourceURL, to: target)
            notifyChange()
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    func renameItem(at sourceURL: URL, to newName: String) -> Bool {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let dest = sourceURL.deletingLastPathComponent().appendingPathComponent(trimmed)
        if dest == sourceURL { return true }
        let finalDest = uniqueURL(for: dest)
        do {
            try fm.moveItem(at: sourceURL, to: finalDest)
            notifyChange()
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    func duplicateItem(at sourceURL: URL) -> URL? {
        let target = uniqueURL(for: sourceURL)
        do {
            try fm.copyItem(at: sourceURL, to: target)
            notifyChange()
            return target
        } catch {
            return nil
        }
    }

    @discardableResult
    func moveToTrash(at sourceURL: URL) -> Bool {
        if sourceURL.deletingLastPathComponent() == trashURL {
            return deletePermanently(at: sourceURL)
        }
        let target = uniqueURL(for: trashURL.appendingPathComponent(sourceURL.lastPathComponent))
        do {
            try fm.moveItem(at: sourceURL, to: target)
            notifyChange()
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    func deletePermanently(at sourceURL: URL) -> Bool {
        do {
            try fm.removeItem(at: sourceURL)
            notifyChange()
            return true
        } catch {
            return false
        }
    }

    func emptyTrash() {
        let contents = (try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil)) ?? []
        for item in contents {
            try? fm.removeItem(at: item)
        }
        notifyChange()
    }

    func trashItemCount() -> Int {
        ((try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil)) ?? []).count
    }

    func searchAllItems(query: String) -> [DeskFileItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        var results: [DeskFileItem] = []
        guard let enumerator = fm.enumerator(
            at: desktopURL,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        for case let url as URL in enumerator {
            if url.lastPathComponent.hasPrefix(".") { continue }
            if url.lastPathComponent.lowercased().contains(q) {
                let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey])
                let isDir = vals?.isDirectory ?? false
                let kind = DeskFileKind.classify(url: url, isDirectory: isDir)
                results.append(DeskFileItem(
                    url: url,
                    name: url.lastPathComponent,
                    isDirectory: isDir,
                    kind: kind,
                    fileSize: Int64(vals?.fileSize ?? 0),
                    modificationDate: vals?.contentModificationDate ?? Date.distantPast,
                    appBundleID: nil
                ))
            }
            if results.count >= 40 { break }
        }
        return results
    }

    private func notifyChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .deskFileSystemDidChange, object: nil)
        }
    }
}
