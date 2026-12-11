//
//  DeskFileItem.swift
//  DeskOS
//

import Foundation

enum DeskFileKind: String, Codable {
    case folder
    case pdf
    case ppt
    case word
    case excel
    case note
    case image
    case audio
    case video
    case archive
    case appShortcut
    case other

    var displayLabel: String {
        switch self {
        case .folder: return "文件夹"
        case .pdf: return "PDF 文档"
        case .ppt: return "演示文稿"
        case .word: return "Word 文档"
        case .excel: return "电子表格"
        case .note: return "笔记"
        case .image: return "图片"
        case .audio: return "音频"
        case .video: return "视频"
        case .archive: return "压缩包"
        case .appShortcut: return "应用快捷方式"
        case .other: return "文件"
        }
    }

    static func classify(url: URL, isDirectory: Bool) -> DeskFileKind {
        if isDirectory { return .folder }
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "pdf":
            return .pdf
        case "ppt", "pptx", "key":
            return .ppt
        case "doc", "docx", "rtf", "pages":
            return .word
        case "xls", "xlsx", "csv", "numbers":
            return .excel
        case "md", "txt", "note", "markdown":
            return .note
        case "png", "jpg", "jpeg", "heic", "webp", "gif", "bmp", "tiff":
            return .image
        case "mp3", "m4a", "wav", "flac", "aac", "ogg":
            return .audio
        case "mp4", "mov", "mkv", "avi", "m4v":
            return .video
        case "zip", "rar", "7z", "tar", "gz", "ipa", "deb":
            return .archive
        case "deskapp":
            return .appShortcut
        default:
            return .other
        }
    }
}

struct AppShortcutPayload: Codable {
    let bundleIdentifier: String
    let displayName: String
}

struct DeskFileItem: Equatable, Hashable {
    let url: URL
    let name: String
    let isDirectory: Bool
    let kind: DeskFileKind
    let fileSize: Int64
    let modificationDate: Date
    let appBundleID: String?

    var displayName: String {
        if kind == .appShortcut {
            return url.deletingPathExtension().lastPathComponent
        }
        return name
    }

    var formattedSize: String {
        if isDirectory {
            return "文件夹"
        }
        if kind == .appShortcut {
            return "应用"
        }
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(url)
    }

    static func == (lhs: DeskFileItem, rhs: DeskFileItem) -> Bool {
        lhs.url == rhs.url && lhs.modificationDate == rhs.modificationDate && lhs.fileSize == rhs.fileSize
    }
}
