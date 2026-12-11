//
//  DeskIconRenderer.swift
//  DeskOS
//
//  High-DPI procedural macOS-style vector icons rendered on-demand and cached in NSCache.
//  Zero large image bundles, razor-sharp on iPad Air 2's 2048x1536 @2x Retina display.
//

import UIKit
import ImageIO

enum DockSystemIcon {
    case finder
    case launchpad
    case notes
    case settings
    case trash(isEmpty: Bool)
}

final class DeskIconRenderer {
    static let shared = DeskIconRenderer()
    private init() {}

    // MARK: - File & Folder Icons

    func icon(for item: DeskFileItem, size: CGFloat = 64) -> UIImage {
        if item.kind == .appShortcut, let bundleID = item.appBundleID {
            let key = "app_\(bundleID)_\(Int(size))" as NSString
            if let cached = DeskMemoryOptimizer.shared.iconCache.object(forKey: key) {
                return cached
            }
            if let appIcon = PrivateAppBridge.icon(forBundleID: bundleID) {
                let masked = renderSquircle(image: appIcon, size: size)
                DeskMemoryOptimizer.shared.iconCache.setObject(masked, forKey: key, cost: Int(size * size * 4))
                return masked
            }
        }

        if item.kind == .image {
            let thumbKey = "img_\(item.url.path)_\(Int(size))" as NSString
            if let cached = DeskMemoryOptimizer.shared.thumbnailCache.object(forKey: thumbKey) {
                return cached
            }
            if let thumb = makeImageThumbnail(url: item.url, size: size) {
                DeskMemoryOptimizer.shared.thumbnailCache.setObject(thumb, forKey: thumbKey, cost: Int(size * size * 4))
                return thumb
            }
        }

        let cacheKey = "kind_\(item.kind.rawValue)_\(Int(size))" as NSString
        if let cached = DeskMemoryOptimizer.shared.iconCache.object(forKey: cacheKey) {
            return cached
        }

        let rendered: UIImage
        switch item.kind {
        case .folder:
            rendered = drawMacFolderIcon(size: size)
        case .pdf:
            rendered = drawDocumentIcon(
                size: size,
                badgeText: "PDF",
                topColor: UIColor(red: 0.93, green: 0.28, blue: 0.25, alpha: 1),
                bottomColor: UIColor(red: 0.77, green: 0.16, blue: 0.16, alpha: 1),
                glyphType: .lines
            )
        case .ppt:
            rendered = drawDocumentIcon(
                size: size,
                badgeText: "PPT",
                topColor: UIColor(red: 0.96, green: 0.44, blue: 0.22, alpha: 1),
                bottomColor: UIColor(red: 0.84, green: 0.28, blue: 0.12, alpha: 1),
                glyphType: .slides
            )
        case .word:
            rendered = drawDocumentIcon(
                size: size,
                badgeText: "DOC",
                topColor: UIColor(red: 0.21, green: 0.54, blue: 0.94, alpha: 1),
                bottomColor: UIColor(red: 0.11, green: 0.38, blue: 0.78, alpha: 1),
                glyphType: .lines
            )
        case .excel:
            rendered = drawDocumentIcon(
                size: size,
                badgeText: "XLS",
                topColor: UIColor(red: 0.20, green: 0.68, blue: 0.38, alpha: 1),
                bottomColor: UIColor(red: 0.11, green: 0.49, blue: 0.26, alpha: 1),
                glyphType: .grid
            )
        case .note:
            rendered = drawMacNoteIcon(size: size)
        case .image:
            rendered = drawDocumentIcon(
                size: size,
                badgeText: "IMG",
                topColor: UIColor(red: 0.56, green: 0.36, blue: 0.94, alpha: 1),
                bottomColor: UIColor(red: 0.39, green: 0.22, blue: 0.76, alpha: 1),
                glyphType: .photo
            )
        case .audio:
            rendered = drawDocumentIcon(
                size: size,
                badgeText: "MP3",
                topColor: UIColor(red: 0.94, green: 0.26, blue: 0.52, alpha: 1),
                bottomColor: UIColor(red: 0.74, green: 0.14, blue: 0.38, alpha: 1),
                glyphType: .lines
            )
        case .video:
            rendered = drawDocumentIcon(
                size: size,
                badgeText: "MOV",
                topColor: UIColor(red: 0.26, green: 0.34, blue: 0.88, alpha: 1),
                bottomColor: UIColor(red: 0.16, green: 0.22, blue: 0.68, alpha: 1),
                glyphType: .slides
            )
        case .archive:
            rendered = drawDocumentIcon(
                size: size,
                badgeText: "ZIP",
                topColor: UIColor(red: 0.45, green: 0.50, blue: 0.58, alpha: 1),
                bottomColor: UIColor(red: 0.30, green: 0.34, blue: 0.40, alpha: 1),
                glyphType: .grid
            )
        case .appShortcut, .other:
            rendered = drawDocumentIcon(
                size: size,
                badgeText: "FILE",
                topColor: UIColor(red: 0.42, green: 0.48, blue: 0.56, alpha: 1),
                bottomColor: UIColor(red: 0.28, green: 0.33, blue: 0.40, alpha: 1),
                glyphType: .lines
            )
        }

        DeskMemoryOptimizer.shared.iconCache.setObject(rendered, forKey: cacheKey, cost: Int(size * size * 4))
        return rendered
    }

    // MARK: - Dock System Icons

    func dockIcon(_ kind: DockSystemIcon, size: CGFloat = 48) -> UIImage {
        let key: String
        switch kind {
        case .finder: key = "dock_finder_\(Int(size))"
        case .launchpad: key = "dock_launchpad_\(Int(size))"
        case .notes: key = "dock_notes_\(Int(size))"
        case .settings: key = "dock_settings_\(Int(size))"
        case .trash(let isEmpty): key = "dock_trash_\(isEmpty)_\(Int(size))"
        }
        let nsKey = key as NSString
        if let cached = DeskMemoryOptimizer.shared.iconCache.object(forKey: nsKey) {
            return cached
        }

        let img: UIImage
        switch kind {
        case .finder:
            img = drawFinderDockIcon(size: size)
        case .launchpad:
            img = drawLaunchpadDockIcon(size: size)
        case .notes:
            img = drawMacNoteIcon(size: size)
        case .settings:
            img = drawSettingsDockIcon(size: size)
        case .trash(let isEmpty):
            img = drawTrashDockIcon(size: size, isEmpty: isEmpty)
        }
        DeskMemoryOptimizer.shared.iconCache.setObject(img, forKey: nsKey, cost: Int(size * size * 4))
        return img
    }

    /// Half-open macOS folder icon displayed when dragging a file over a folder
    func openFolderIcon(size: CGFloat = 64) -> UIImage {
        let key = "open_folder_\(Int(size))" as NSString
        if let cached = DeskMemoryOptimizer.shared.iconCache.object(forKey: key) {
            return cached
        }
        let img = drawOpenMacFolderIcon(size: size)
        DeskMemoryOptimizer.shared.iconCache.setObject(img, forKey: key, cost: Int(size * size * 4))
        return img
    }

    /// Independent macOS glass merge-folder icon displayed when dragging one file over another file
    func mergeFolderIcon(size: CGFloat = 64) -> UIImage {
        let key = "merge_folder_\(Int(size))" as NSString
        if let cached = DeskMemoryOptimizer.shared.iconCache.object(forKey: key) {
            return cached
        }
        let img = drawMergeFolderIcon(size: size)
        DeskMemoryOptimizer.shared.iconCache.setObject(img, forKey: key, cost: Int(size * size * 4))
        return img
    }

    // MARK: - CoreGraphics Vector Drawings

    private enum DocGlyphType {
        case lines, slides, grid, photo
    }

    private func drawMacFolderIcon(size: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let w = size
            let h = size

            // Back flap with tab
            let backPath = UIBezierPath()
            let left = w * 0.06
            let right = w * 0.94
            let top = h * 0.16
            let tabRight = w * 0.44
            let tabSlope = w * 0.51
            let bodyTop = h * 0.25
            let bottom = h * 0.87
            let r = w * 0.08

            backPath.move(to: CGPoint(x: left + r, y: top))
            backPath.addLine(to: CGPoint(x: tabRight, y: top))
            backPath.addLine(to: CGPoint(x: tabSlope, y: bodyTop))
            backPath.addLine(to: CGPoint(x: right - r, y: bodyTop))
            backPath.addQuadCurve(to: CGPoint(x: right, y: bodyTop + r), controlPoint: CGPoint(x: right, y: bodyTop))
            backPath.addLine(to: CGPoint(x: right, y: bottom - r))
            backPath.addQuadCurve(to: CGPoint(x: right - r, y: bottom), controlPoint: CGPoint(x: right, y: bottom))
            backPath.addLine(to: CGPoint(x: left + r, y: bottom))
            backPath.addQuadCurve(to: CGPoint(x: left, y: bottom - r), controlPoint: CGPoint(x: left, y: bottom))
            backPath.addLine(to: CGPoint(x: left, y: top + r))
            backPath.addQuadCurve(to: CGPoint(x: left + r, y: top), controlPoint: CGPoint(x: left, y: top))
            backPath.close()

            cg.saveGState()
            backPath.addClip()
            let backColors = [
                UIColor(red: 0.30, green: 0.68, blue: 0.96, alpha: 1).cgColor,
                UIColor(red: 0.18, green: 0.54, blue: 0.88, alpha: 1).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: backColors, locations: [0, 1]) {
                cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: bottom), options: [])
            }
            cg.restoreGState()

            // Front folder face (macOS Ventura signature bright sky-blue gradient)
            let frontRect = CGRect(x: left, y: h * 0.28, width: right - left, height: bottom - h * 0.28)
            let frontPath = UIBezierPath(roundedRect: frontRect, cornerRadius: w * 0.09)

            cg.saveGState()
            frontPath.addClip()
            let frontColors = [
                UIColor(red: 0.45, green: 0.82, blue: 1.0, alpha: 1).cgColor,
                UIColor(red: 0.20, green: 0.62, blue: 0.96, alpha: 1).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: frontColors, locations: [0, 1]) {
                cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: frontRect.minY), end: CGPoint(x: 0, y: frontRect.maxY), options: [])
            }

            // Specular highlight along top edge of front face
            UIColor(white: 1.0, alpha: 0.35).setFill()
            UIRectFillUsingBlendMode(CGRect(x: frontRect.minX, y: frontRect.minY, width: frontRect.width, height: 1.5), .normal)
            cg.restoreGState()
        }
    }

    /// Half-open macOS folder with visible inner paper sheets & tilted front flap
    private func drawOpenMacFolderIcon(size: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let w = size
            let h = size
            let left = w * 0.06
            let right = w * 0.94
            let top = h * 0.13
            let tabRight = w * 0.44
            let tabSlope = w * 0.51
            let bodyTop = h * 0.22
            let bottom = h * 0.88
            let r = w * 0.08

            // Back wall of folder
            let backPath = UIBezierPath()
            backPath.move(to: CGPoint(x: left + r, y: top))
            backPath.addLine(to: CGPoint(x: tabRight, y: top))
            backPath.addLine(to: CGPoint(x: tabSlope, y: bodyTop))
            backPath.addLine(to: CGPoint(x: right - r, y: bodyTop))
            backPath.addQuadCurve(to: CGPoint(x: right, y: bodyTop + r), controlPoint: CGPoint(x: right, y: bodyTop))
            backPath.addLine(to: CGPoint(x: right, y: bottom - r))
            backPath.addQuadCurve(to: CGPoint(x: right - r, y: bottom), controlPoint: CGPoint(x: right, y: bottom))
            backPath.addLine(to: CGPoint(x: left + r, y: bottom))
            backPath.addQuadCurve(to: CGPoint(x: left, y: bottom - r), controlPoint: CGPoint(x: left, y: bottom))
            backPath.addLine(to: CGPoint(x: left, y: top + r))
            backPath.addQuadCurve(to: CGPoint(x: left + r, y: top), controlPoint: CGPoint(x: left, y: top))
            backPath.close()

            cg.saveGState()
            backPath.addClip()
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
                UIColor(red: 0.24, green: 0.62, blue: 0.94, alpha: 1).cgColor,
                UIColor(red: 0.13, green: 0.46, blue: 0.82, alpha: 1).cgColor
            ] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: bottom), options: [])
            }
            cg.restoreGState()

            // Peeking white document sheets inside the open folder
            let sheet1 = CGRect(x: w * 0.16, y: h * 0.26, width: w * 0.68, height: h * 0.34)
            UIColor(white: 0.96, alpha: 0.95).setFill()
            UIBezierPath(roundedRect: sheet1, cornerRadius: w * 0.05).fill()

            let sheet2 = CGRect(x: w * 0.21, y: h * 0.31, width: w * 0.58, height: h * 0.30)
            UIColor(white: 1.0, alpha: 0.98).setFill()
            UIBezierPath(roundedRect: sheet2, cornerRadius: w * 0.05).fill()

            // Tilted/opened front trapezoid flap
            let flapPath = UIBezierPath()
            let flapTop = h * 0.40
            let skew = w * 0.06
            flapPath.move(to: CGPoint(x: left - skew + r, y: flapTop))
            flapPath.addLine(to: CGPoint(x: right + skew - r, y: flapTop))
            flapPath.addQuadCurve(to: CGPoint(x: right + skew, y: flapTop + r), controlPoint: CGPoint(x: right + skew, y: flapTop))
            flapPath.addLine(to: CGPoint(x: right, y: bottom - r))
            flapPath.addQuadCurve(to: CGPoint(x: right - r, y: bottom), controlPoint: CGPoint(x: right, y: bottom))
            flapPath.addLine(to: CGPoint(x: left + r, y: bottom))
            flapPath.addQuadCurve(to: CGPoint(x: left, y: bottom - r), controlPoint: CGPoint(x: left, y: bottom))
            flapPath.addLine(to: CGPoint(x: left - skew, y: flapTop + r))
            flapPath.addQuadCurve(to: CGPoint(x: left - skew + r, y: flapTop), controlPoint: CGPoint(x: left - skew, y: flapTop))
            flapPath.close()

            cg.saveGState()
            flapPath.addClip()
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
                UIColor(red: 0.52, green: 0.87, blue: 1.0, alpha: 1).cgColor,
                UIColor(red: 0.22, green: 0.65, blue: 0.98, alpha: 1).cgColor
            ] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: flapTop), end: CGPoint(x: 0, y: bottom), options: [])
            }
            UIColor(white: 1.0, alpha: 0.5).setFill()
            UIRectFillUsingBlendMode(CGRect(x: 0, y: flapTop, width: w, height: 2.0), .normal)
            cg.restoreGState()
        }
    }

    /// Independently designed glass "Merge into New Folder" icon when dragging one file over another
    private func drawMergeFolderIcon(size: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let w = size
            let h = size
            let container = CGRect(x: w * 0.06, y: h * 0.08, width: w * 0.88, height: h * 0.84)
            let path = UIBezierPath(roundedRect: container, cornerRadius: w * 0.22)

            // Frosted macOS glass capsule base
            cg.saveGState()
            path.addClip()
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
                UIColor(red: 0.34, green: 0.68, blue: 0.98, alpha: 0.52).cgColor,
                UIColor(red: 0.18, green: 0.42, blue: 0.78, alpha: 0.62).cgColor
            ] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: container.minY), end: CGPoint(x: 0, y: container.maxY), options: [])
            }
            cg.restoreGState()

            UIColor(white: 1.0, alpha: 0.55).setStroke()
            path.lineWidth = 1.6
            path.stroke()

            // Two mini stacked document tiles representing merging two files
            let leftTile = CGRect(x: w * 0.20, y: h * 0.24, width: w * 0.30, height: h * 0.38)
            UIColor(white: 0.95, alpha: 0.92).setFill()
            UIBezierPath(roundedRect: leftTile, cornerRadius: w * 0.06).fill()

            let rightTile = CGRect(x: w * 0.46, y: h * 0.30, width: w * 0.30, height: h * 0.38)
            UIColor(white: 1.0, alpha: 0.98).setFill()
            UIBezierPath(roundedRect: rightTile, cornerRadius: w * 0.06).fill()

            // Crisp green/blue '+' badge at bottom-right indicating new folder creation
            let badgeD = w * 0.32
            let badgeRect = CGRect(x: w * 0.62, y: h * 0.60, width: badgeD, height: badgeD)
            UIColor(red: 0.22, green: 0.78, blue: 0.48, alpha: 1.0).setFill()
            UIBezierPath(ovalIn: badgeRect).fill()

            let plus = UIBezierPath()
            plus.lineWidth = max(2.0, w * 0.045)
            plus.lineCapStyle = .round
            UIColor.white.setStroke()
            let cx = badgeRect.midX
            let cy = badgeRect.midY
            let arm = badgeD * 0.26
            plus.move(to: CGPoint(x: cx - arm, y: cy))
            plus.addLine(to: CGPoint(x: cx + arm, y: cy))
            plus.move(to: CGPoint(x: cx, y: cy - arm))
            plus.addLine(to: CGPoint(x: cx, y: cy + arm))
            plus.stroke()
        }
    }

    private func drawDocumentIcon(
        size: CGFloat,
        badgeText: String,
        topColor: UIColor,
        bottomColor: UIColor,
        glyphType: DocGlyphType
    ) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let w = size
            let h = size
            let padX = w * 0.14
            let padY = h * 0.07
            let docRect = CGRect(x: padX, y: padY, width: w - padX * 2, height: h - padY * 2)
            let fold = docRect.width * 0.26
            let corner = w * 0.08

            // Paper silhouette with top-right dog-ear fold
            let paperPath = UIBezierPath()
            paperPath.move(to: CGPoint(x: docRect.minX + corner, y: docRect.minY))
            paperPath.addLine(to: CGPoint(x: docRect.maxX - fold, y: docRect.minY))
            paperPath.addLine(to: CGPoint(x: docRect.maxX, y: docRect.minY + fold))
            paperPath.addLine(to: CGPoint(x: docRect.maxX, y: docRect.maxY - corner))
            paperPath.addQuadCurve(to: CGPoint(x: docRect.maxX - corner, y: docRect.maxY), controlPoint: CGPoint(x: docRect.maxX, y: docRect.maxY))
            paperPath.addLine(to: CGPoint(x: docRect.minX + corner, y: docRect.maxY))
            paperPath.addQuadCurve(to: CGPoint(x: docRect.minX, y: docRect.maxY - corner), controlPoint: CGPoint(x: docRect.minX, y: docRect.maxY))
            paperPath.addLine(to: CGPoint(x: docRect.minX, y: docRect.minY + corner))
            paperPath.addQuadCurve(to: CGPoint(x: docRect.minX + corner, y: docRect.minY), controlPoint: CGPoint(x: docRect.minX, y: docRect.minY))
            paperPath.close()

            cg.saveGState()
            paperPath.addClip()
            let paperColors = [
                UIColor(red: 0.98, green: 0.98, blue: 0.99, alpha: 1).cgColor,
                UIColor(red: 0.90, green: 0.92, blue: 0.95, alpha: 1).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: paperColors, locations: [0, 1]) {
                cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: docRect.minY), end: CGPoint(x: 0, y: docRect.maxY), options: [])
            }

            // Subtle content glyph in upper area
            let glyphColor = UIColor(white: 0.72, alpha: 0.75)
            glyphColor.setFill()
            switch glyphType {
            case .lines:
                let lx = docRect.minX + docRect.width * 0.14
                let lw = docRect.width * 0.56
                let lineH = max(2, h * 0.04)
                UIBezierPath(roundedRect: CGRect(x: lx, y: docRect.minY + docRect.height * 0.24, width: lw * 0.75, height: lineH), cornerRadius: lineH / 2).fill()
                UIBezierPath(roundedRect: CGRect(x: lx, y: docRect.minY + docRect.height * 0.35, width: lw, height: lineH), cornerRadius: lineH / 2).fill()
                UIBezierPath(roundedRect: CGRect(x: lx, y: docRect.minY + docRect.height * 0.46, width: lw * 0.85, height: lineH), cornerRadius: lineH / 2).fill()
            case .slides:
                let box = CGRect(x: docRect.minX + docRect.width * 0.16, y: docRect.minY + docRect.height * 0.23, width: docRect.width * 0.68, height: docRect.height * 0.30)
                UIBezierPath(roundedRect: box, cornerRadius: 3).fill()
            case .grid:
                let gx = docRect.minX + docRect.width * 0.16
                let gy = docRect.minY + docRect.height * 0.24
                let cellW = docRect.width * 0.20
                let cellH = docRect.height * 0.10
                for row in 0..<2 {
                    for col in 0..<3 {
                        let r = CGRect(x: gx + CGFloat(col) * (cellW + 2.5), y: gy + CGFloat(row) * (cellH + 2.5), width: cellW, height: cellH)
                        UIBezierPath(roundedRect: r, cornerRadius: 1.5).fill()
                    }
                }
            case .photo:
                let circle = CGRect(x: docRect.minX + docRect.width * 0.20, y: docRect.minY + docRect.height * 0.24, width: docRect.width * 0.22, height: docRect.width * 0.22)
                UIBezierPath(ovalIn: circle).fill()
            }

            // Bottom colored macOS format ribbon
            let ribbonRect = CGRect(x: docRect.minX, y: docRect.maxY - docRect.height * 0.34, width: docRect.width, height: docRect.height * 0.34)
            cg.saveGState()
            cg.clip(to: ribbonRect)
            if let ribbonGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [topColor.cgColor, bottomColor.cgColor] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(ribbonGrad, start: CGPoint(x: 0, y: ribbonRect.minY), end: CGPoint(x: 0, y: ribbonRect.maxY), options: [])
            }
            cg.restoreGState()

            // Crisp format label inside ribbon
            let fontSize = max(9, size * 0.19)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .bold),
                .foregroundColor: UIColor.white
            ]
            let textSize = (badgeText as NSString).size(withAttributes: attrs)
            let textPoint = CGPoint(
                x: ribbonRect.midX - textSize.width / 2,
                y: ribbonRect.midY - textSize.height / 2
            )
            (badgeText as NSString).draw(at: textPoint, withAttributes: attrs)

            // Dog-ear folded flap highlight
            let foldPath = UIBezierPath()
            foldPath.move(to: CGPoint(x: docRect.maxX - fold, y: docRect.minY))
            foldPath.addLine(to: CGPoint(x: docRect.maxX - fold, y: docRect.minY + fold))
            foldPath.addLine(to: CGPoint(x: docRect.maxX, y: docRect.minY + fold))
            foldPath.close()
            UIColor(white: 0.80, alpha: 0.9).setFill()
            foldPath.fill()

            cg.restoreGState()
        }
    }

    private func drawMacNoteIcon(size: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(x: size * 0.08, y: size * 0.08, width: size * 0.84, height: size * 0.84)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: size * 0.20)
            cg.saveGState()
            path.addClip()

            // Warm paper base
            UIColor(red: 0.99, green: 0.98, blue: 0.94, alpha: 1).setFill()
            UIRectFill(rect)

            // Golden macOS Notes header bar
            let headerRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.28)
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
                UIColor(red: 1.0, green: 0.82, blue: 0.20, alpha: 1).cgColor,
                UIColor(red: 0.96, green: 0.67, blue: 0.08, alpha: 1).cgColor
            ] as CFArray, locations: [0, 1]) {
                cg.saveGState()
                cg.clip(to: headerRect)
                cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: headerRect.minY), end: CGPoint(x: 0, y: headerRect.maxY), options: [])
                cg.restoreGState()
            }

            // Ruled lines
            UIColor(white: 0.82, alpha: 1).setStroke()
            let linePath = UIBezierPath()
            linePath.lineWidth = max(1, size * 0.02)
            for i in 1...3 {
                let y = headerRect.maxY + CGFloat(i) * (rect.height * 0.18)
                linePath.move(to: CGPoint(x: rect.minX + rect.width * 0.14, y: y))
                linePath.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.14, y: y))
            }
            linePath.stroke()
            cg.restoreGState()
        }
    }

    private func drawFinderDockIcon(size: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(x: size * 0.06, y: size * 0.06, width: size * 0.88, height: size * 0.88)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: size * 0.22)
            cg.saveGState()
            path.addClip()

            // Left blue half & right soft silver-blue half
            UIColor(red: 0.16, green: 0.56, blue: 0.96, alpha: 1).setFill()
            UIRectFill(rect)

            let rightFace = UIBezierPath()
            rightFace.move(to: CGPoint(x: rect.midX + rect.width * 0.02, y: rect.minY))
            rightFace.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            rightFace.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            rightFace.addLine(to: CGPoint(x: rect.midX - rect.width * 0.06, y: rect.maxY))
            rightFace.addLine(to: CGPoint(x: rect.midX - rect.width * 0.04, y: rect.midY + rect.height * 0.05))
            rightFace.addLine(to: CGPoint(x: rect.midX + rect.width * 0.08, y: rect.midY + rect.height * 0.05))
            rightFace.close()
            UIColor(red: 0.84, green: 0.93, blue: 1.0, alpha: 1).setFill()
            rightFace.fill()

            // Minimalist eyes & smile
            UIColor(red: 0.07, green: 0.18, blue: 0.34, alpha: 0.9).setStroke()
            let strokeW = max(2, size * 0.055)
            let leftEye = UIBezierPath()
            leftEye.lineWidth = strokeW
            leftEye.lineCapStyle = .round
            leftEye.move(to: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.minY + rect.height * 0.32))
            leftEye.addLine(to: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.minY + rect.height * 0.44))
            leftEye.stroke()

            let rightEye = UIBezierPath()
            rightEye.lineWidth = strokeW
            rightEye.lineCapStyle = .round
            rightEye.move(to: CGPoint(x: rect.maxX - rect.width * 0.28, y: rect.minY + rect.height * 0.32))
            rightEye.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.28, y: rect.minY + rect.height * 0.44))
            rightEye.stroke()

            let smile = UIBezierPath()
            smile.lineWidth = strokeW
            smile.lineCapStyle = .round
            smile.move(to: CGPoint(x: rect.minX + rect.width * 0.24, y: rect.maxY - rect.height * 0.30))
            smile.addQuadCurve(
                to: CGPoint(x: rect.maxX - rect.width * 0.24, y: rect.maxY - rect.height * 0.30),
                controlPoint: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.12)
            )
            smile.stroke()
            cg.restoreGState()
        }
    }

    private func drawLaunchpadDockIcon(size: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            let rect = CGRect(x: size * 0.06, y: size * 0.06, width: size * 0.88, height: size * 0.88)
            let bg = UIBezierPath(roundedRect: rect, cornerRadius: size * 0.22)
            UIColor(red: 0.18, green: 0.21, blue: 0.28, alpha: 1).setFill()
            bg.fill()

            let palette: [UIColor] = [
                UIColor(red: 0.96, green: 0.35, blue: 0.35, alpha: 1),
                UIColor(red: 0.98, green: 0.65, blue: 0.22, alpha: 1),
                UIColor(red: 0.96, green: 0.82, blue: 0.26, alpha: 1),
                UIColor(red: 0.30, green: 0.80, blue: 0.46, alpha: 1),
                UIColor(red: 0.24, green: 0.66, blue: 0.98, alpha: 1),
                UIColor(red: 0.42, green: 0.42, blue: 0.96, alpha: 1),
                UIColor(red: 0.72, green: 0.38, blue: 0.94, alpha: 1),
                UIColor(red: 0.94, green: 0.36, blue: 0.66, alpha: 1),
                UIColor(red: 0.36, green: 0.84, blue: 0.82, alpha: 1)
            ]

            let inset = rect.width * 0.16
            let gap = rect.width * 0.08
            let tile = (rect.width - inset * 2 - gap * 2) / 3
            for r in 0..<3 {
                for c in 0..<3 {
                    let tileRect = CGRect(
                        x: rect.minX + inset + CGFloat(c) * (tile + gap),
                        y: rect.minY + inset + CGFloat(r) * (tile + gap),
                        width: tile,
                        height: tile
                    )
                    palette[r * 3 + c].setFill()
                    UIBezierPath(roundedRect: tileRect, cornerRadius: tile * 0.28).fill()
                }
            }
        }
    }

    private func drawSettingsDockIcon(size: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { _ in
            let rect = CGRect(x: size * 0.06, y: size * 0.06, width: size * 0.88, height: size * 0.88)
            UIColor(red: 0.38, green: 0.42, blue: 0.48, alpha: 1).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: size * 0.22).fill()

            let cfg = UIImage.SymbolConfiguration(pointSize: size * 0.46, weight: .medium)
            if let gear = UIImage(systemName: "gearshape.fill", withConfiguration: cfg)?.withTintColor(.white, renderingMode: .alwaysOriginal) {
                let gx = (size - gear.size.width) / 2
                let gy = (size - gear.size.height) / 2
                gear.draw(at: CGPoint(x: gx, y: gy))
            }
        }
    }

    private func drawTrashDockIcon(size: CGFloat, isEmpty: Bool) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { _ in
            let rect = CGRect(x: size * 0.06, y: size * 0.06, width: size * 0.88, height: size * 0.88)
            UIColor(red: 0.24, green: 0.27, blue: 0.33, alpha: 0.92).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: size * 0.22).fill()

            let symName = isEmpty ? "trash" : "trash.fill"
            let cfg = UIImage.SymbolConfiguration(pointSize: size * 0.42, weight: .medium)
            let tint = isEmpty ? UIColor(white: 0.82, alpha: 1) : UIColor(red: 0.96, green: 0.45, blue: 0.42, alpha: 1)
            if let sym = UIImage(systemName: symName, withConfiguration: cfg)?.withTintColor(tint, renderingMode: .alwaysOriginal) {
                sym.draw(at: CGPoint(x: (size - sym.size.width) / 2, y: (size - sym.size.height) / 2))
            }
        }
    }

    private func renderSquircle(image: UIImage, size: CGFloat) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { _ in
            let rect = CGRect(x: 2, y: 2, width: size - 4, height: size - 4)
            UIBezierPath(roundedRect: rect, cornerRadius: size * 0.22).addClip()
            image.draw(in: rect)
        }
    }

    private func makeImageThumbnail(url: URL, size: CGFloat) -> UIImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let maxPixel = Int(size * UIScreen.main.scale)
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cgImg = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary) else { return nil }
        let raw = UIImage(cgImage: cgImg)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { _ in
            let rect = CGRect(x: 4, y: 4, width: size - 8, height: size - 8)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 10)
            UIColor.white.setFill()
            path.fill()
            path.addClip()
            raw.draw(in: rect)
        }
    }
}
