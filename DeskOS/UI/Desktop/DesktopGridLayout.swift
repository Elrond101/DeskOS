//
//  DesktopGridLayout.swift
//  DeskOS
//
//  2D grid-aligned desktop layout with:
//  - Free placement of desktop icons into any grid slot (persisted by filename)
//  - Automatic collision avoidance against all visible desktop widgets!
//

import UIKit

final class DesktopGridLayout: UICollectionViewLayout {

    var itemNamesProvider: (() -> [String])?
    var blockedRectsProvider: (() -> [CGRect])?

    private let inset = UIEdgeInsets(top: 16, left: 20, bottom: 16, right: 20)
    private let spacing: CGFloat = 10

    private var cachedAttributes: [UICollectionViewLayoutAttributes] = []
    private var resolvedSlots: [String: (col: Int, row: Int)] = [:]
    private var contentSize: CGSize = .zero

    private var cellSize: CGSize {
        DeskSettings.shared.iconDensity.cellSize
    }

    private func gridDimensions(for bounds: CGRect) -> (cols: Int, rows: Int) {
        let usableW = max(cellSize.width, bounds.width - inset.left - inset.right)
        let usableH = max(cellSize.height, bounds.height - inset.top - inset.bottom)
        let cols = max(1, Int((usableW + spacing) / (cellSize.width + spacing)))
        let rows = max(1, Int((usableH + spacing) / (cellSize.height + spacing)))
        return (cols, rows)
    }

    func frameForSlot(col: Int, row: Int) -> CGRect {
        let x = inset.left + CGFloat(col) * (cellSize.width + spacing)
        let y = inset.top + CGFloat(row) * (cellSize.height + spacing)
        return CGRect(x: x, y: y, width: cellSize.width, height: cellSize.height)
    }

    private func isSlotBlocked(col: Int, row: Int, blockedRects: [CGRect]) -> Bool {
        let rect = frameForSlot(col: col, row: row)
        for b in blockedRects {
            if rect.intersects(b) { return true }
        }
        return false
    }

    override func prepare() {
        super.prepare()
        guard let cv = collectionView else { return }
        let count = cv.numberOfItems(inSection: 0)
        let names = itemNamesProvider?() ?? []
        let blocked = blockedRectsProvider?() ?? []
        let dims = gridDimensions(for: cv.bounds)

        cachedAttributes.removeAll(keepingCapacity: true)
        resolvedSlots.removeAll(keepingCapacity: true)

        var occupied = Set<String>()
        func key(_ c: Int, _ r: Int) -> String { "\(c),\(r)" }

        func findNearestFreeSlot(preferredCol: Int, preferredRow: Int) -> (Int, Int) {
            var best: (Int, Int)?
            var bestDist = Int.max
            let maxRow = max(dims.rows + 6, (count / max(1, dims.cols)) + 4)
            for r in 0..<maxRow {
                for c in 0..<dims.cols {
                    let k = key(c, r)
                    if occupied.contains(k) { continue }
                    if isSlotBlocked(col: c, row: r, blockedRects: blocked) { continue }
                    let dist = abs(c - preferredCol) + abs(r - preferredRow)
                    if dist < bestDist {
                        bestDist = dist
                        best = (c, r)
                        if dist == 0 { return (c, r) }
                    }
                }
            }
            return best ?? (0, maxRow)
        }

        var maxY: CGFloat = cv.bounds.height

        for idx in 0..<count {
            let name = idx < names.count ? names[idx] : "\(idx)"
            let saved = DeskSettings.shared.savedDesktopIconSlot(for: name)

            let slot: (Int, Int)
            if let s = saved,
               s.col >= 0 && s.col < dims.cols && s.row >= 0,
               !occupied.contains(key(s.col, s.row)),
               !isSlotBlocked(col: s.col, row: s.row, blockedRects: blocked) {
                slot = (s.col, s.row)
            } else {
                // Assign nearest free slot and persist immediately so moving one icon NEVER compacts other icons!
                let prefCol = saved?.col ?? 0
                let prefRow = saved?.row ?? 0
                slot = findNearestFreeSlot(preferredCol: prefCol, preferredRow: prefRow)
                DeskSettings.shared.saveDesktopIconSlot(col: slot.0, row: slot.1, for: name)
            }

            occupied.insert(key(slot.0, slot.1))
            resolvedSlots[name] = slot

            let attr = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: idx, section: 0))
            let f = frameForSlot(col: slot.0, row: slot.1)
            attr.frame = f
            cachedAttributes.append(attr)
            maxY = max(maxY, f.maxY + inset.bottom)
        }

        contentSize = CGSize(width: cv.bounds.width, height: maxY)
    }

    /// Computes the nearest valid, non-widget-colliding grid slot for a dropped desktop icon
    func nearestFreeSlot(at point: CGPoint, ignoring itemName: String) -> (col: Int, row: Int)? {
        guard let cv = collectionView else { return nil }
        let dims = gridDimensions(for: cv.bounds)
        let blocked = blockedRectsProvider?() ?? []

        let rawCol = Int(round((point.x - inset.left - cellSize.width / 2) / (cellSize.width + spacing)))
        let rawRow = Int(round((point.y - inset.top - cellSize.height / 2) / (cellSize.height + spacing)))
        let targetCol = min(max(0, rawCol), max(0, dims.cols - 1))
        let targetRow = max(0, rawRow)

        var taken = Set<String>()
        for (name, slot) in resolvedSlots where name != itemName {
            taken.insert("\(slot.col),\(slot.row)")
        }

        var best: (Int, Int)?
        var bestDist = Int.max
        let maxRow = max(dims.rows + 4, targetRow + 3)
        for r in 0..<maxRow {
            for c in 0..<dims.cols {
                if taken.contains("\(c),\(r)") { continue }
                if isSlotBlocked(col: c, row: r, blockedRects: blocked) { continue }
                let dist = abs(c - targetCol) + abs(r - targetRow)
                if dist < bestDist {
                    bestDist = dist
                    best = (c, r)
                    if dist == 0 { return (c, r) }
                }
            }
        }
        return best
    }

    override var collectionViewContentSize: CGSize {
        contentSize
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        cachedAttributes.filter { $0.frame.intersects(rect) }
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard indexPath.item < cachedAttributes.count else { return nil }
        return cachedAttributes[indexPath.item]
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        guard let cv = collectionView else { return false }
        return cv.bounds.size != newBounds.size
    }
}
