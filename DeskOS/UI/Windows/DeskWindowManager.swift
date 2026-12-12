//
//  DeskWindowManager.swift
//  DeskOS
//
//  Lightweight multi-window manager hosted directly inside DesktopViewController.
//  Supports simultaneous floating windows, Left/Right edge snap split-screen,
//  minimized window snapshots, and cross-window drag & drop.
//

import UIKit

extension Notification.Name {
    static let deskMinimizedWindowsDidChange = Notification.Name("com.deskos.minimizedWindowsDidChange")
    static let deskToggleMinimizedSwitcher = Notification.Name("com.deskos.toggleMinimizedSwitcher")
}

struct DeskMinimizedWindowEntry {
    let window: DeskFloatingWindowViewController
    let title: String
    let snapshot: UIImage?
}

final class DeskWindowManager {
    static let shared = DeskWindowManager()

    private weak var hostViewController: UIViewController?
    private weak var windowsHostLayer: UIView?
    private let snapPreviewView = UIView()
    private let snapPreviewLabel = UILabel()
    private var snapAssistView: DeskSnapAssistOverlay?

    private(set) var openWindows: [DeskFloatingWindowViewController] = []
    private(set) var minimizedEntries: [DeskMinimizedWindowEntry] = []

    private init() {
        snapPreviewView.backgroundColor = UIColor(red: 0.24, green: 0.62, blue: 1.0, alpha: 0.22)
        snapPreviewView.layer.cornerRadius = 16
        snapPreviewView.layer.cornerCurve = .continuous
        snapPreviewView.layer.borderWidth = 2.0
        snapPreviewView.layer.borderColor = UIColor(red: 0.35, green: 0.72, blue: 1.0, alpha: 0.85).cgColor
        snapPreviewView.isHidden = true
        snapPreviewView.isUserInteractionEnabled = false

        snapPreviewLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        snapPreviewLabel.textColor = .white
        snapPreviewLabel.textAlignment = .center
        snapPreviewLabel.translatesAutoresizingMaskIntoConstraints = false
        snapPreviewView.addSubview(snapPreviewLabel)
        NSLayoutConstraint.activate([
            snapPreviewLabel.centerXAnchor.constraint(equalTo: snapPreviewView.centerXAnchor),
            snapPreviewLabel.centerYAnchor.constraint(equalTo: snapPreviewView.centerYAnchor)
        ])
    }

    func attach(hostViewController: UIViewController, windowsLayer: UIView) {
        self.hostViewController = hostViewController
        self.windowsHostLayer = windowsLayer
        snapPreviewView.removeFromSuperview()
        windowsLayer.addSubview(snapPreviewView)
    }

    var workspaceBounds: CGRect {
        windowsHostLayer?.bounds ?? UIScreen.main.bounds
    }

    func openWindow(_ windowVC: DeskFloatingWindowViewController) {
        guard let host = hostViewController, let layer = windowsHostLayer else { return }

        host.addChild(windowVC)
        layer.addSubview(windowVC.view)
        windowVC.didMove(toParent: host)
        openWindows.append(windowVC)

        // Cascade slightly if another floating window is already open
        let offset = CGFloat((openWindows.count - 1) % 4) * 24
        windowVC.applyInitialFrame(in: layer.bounds, cascadeOffset: offset)
        bringToFront(windowVC)

        windowVC.view.alpha = 0
        windowVC.view.transform = CGAffineTransform(scaleX: 0.94, y: 0.94)
        UIView.animate(withDuration: 0.20, delay: 0, options: .curveEaseOut) {
            windowVC.view.alpha = 1
            windowVC.view.transform = .identity
        }
    }

    func bringToFront(_ windowVC: DeskFloatingWindowViewController) {
        guard let layer = windowsHostLayer else { return }
        layer.bringSubviewToFront(windowVC.view)
    }

    func minimizeWindow(_ windowVC: DeskFloatingWindowViewController) {
        let snapshot = captureSnapshot(of: windowVC.view)
        let title = windowVC.windowTitleLabel.text ?? "窗口"

        UIView.animate(withDuration: 0.22, animations: {
            windowVC.view.alpha = 0
            windowVC.view.transform = CGAffineTransform(scaleX: 0.72, y: 0.72)
        }) { _ in
            windowVC.view.isHidden = true
            windowVC.view.transform = .identity
            windowVC.view.alpha = 1
            self.minimizedEntries.removeAll { $0.window === windowVC }
            self.minimizedEntries.append(DeskMinimizedWindowEntry(window: windowVC, title: title, snapshot: snapshot))
            NotificationCenter.default.post(name: .deskMinimizedWindowsDidChange, object: nil)
        }
    }

    func minimizeAllOpenWindows() {
        let visibleWindows = openWindows.filter { !$0.view.isHidden }
        for win in visibleWindows {
            minimizeWindow(win)
        }
    }

    func restoreMinimizedWindow(_ windowVC: DeskFloatingWindowViewController) {
        minimizedEntries.removeAll { $0.window === windowVC }
        windowVC.view.isHidden = false
        bringToFront(windowVC)
        windowVC.view.alpha = 0
        windowVC.view.transform = CGAffineTransform(scaleX: 0.85, y: 0.85)
        UIView.animate(withDuration: 0.22) {
            windowVC.view.alpha = 1
            windowVC.view.transform = .identity
        }
        NotificationCenter.default.post(name: .deskMinimizedWindowsDidChange, object: nil)
    }

    func closeWindow(_ windowVC: DeskFloatingWindowViewController) {
        windowVC.windowWillClose()
        minimizedEntries.removeAll { $0.window === windowVC }
        openWindows.removeAll { $0 === windowVC }

        UIView.animate(withDuration: 0.16, animations: {
            windowVC.view.alpha = 0
            windowVC.view.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
        }) { _ in
            windowVC.willMove(toParent: nil)
            windowVC.view.removeFromSuperview()
            windowVC.removeFromParent()
            NotificationCenter.default.post(name: .deskMinimizedWindowsDidChange, object: nil)
        }
    }

    // MARK: - Windows-style Left / Right Edge Snap Preview
    enum SnapSide {
        case none, left, right
    }

    func updateSnapPreview(for side: SnapSide) {
        guard let layer = windowsHostLayer else { return }
        let b = layer.bounds
        switch side {
        case .none:
            snapPreviewView.isHidden = true
        case .left:
            snapPreviewView.frame = CGRect(x: 6, y: 6, width: b.width / 2 - 9, height: b.height - 12)
            snapPreviewLabel.text = "松手贴靠左半屏"
            snapPreviewView.isHidden = false
            layer.bringSubviewToFront(snapPreviewView)
        case .right:
            snapPreviewView.frame = CGRect(x: b.width / 2 + 3, y: 6, width: b.width / 2 - 9, height: b.height - 12)
            snapPreviewLabel.text = "松手贴靠右半屏"
            snapPreviewView.isHidden = false
            layer.bringSubviewToFront(snapPreviewView)
        }
    }

    /// Windows Snap Assist: after snapping a window to one half, show a picker on the opposite half
    func presentSnapAssist(oppositeTo snappedSide: SnapSide, excluding primaryWindow: DeskFloatingWindowViewController) {
        dismissSnapAssist()
        guard let layer = windowsHostLayer, snappedSide != .none else { return }

        // Gather all other open or minimized windows that support split-screen
        var candidates: [DeskMinimizedWindowEntry] = []
        for win in openWindows where win !== primaryWindow && win.supportsSplitScreen {
            if let existing = minimizedEntries.first(where: { $0.window === win }) {
                candidates.append(existing)
            } else {
                candidates.append(DeskMinimizedWindowEntry(
                    window: win,
                    title: win.windowTitleLabel.text ?? "窗口",
                    snapshot: captureSnapshot(of: win.view)
                ))
            }
        }
        guard !candidates.isEmpty else { return }

        let b = layer.bounds
        let targetSide: SnapSide = (snappedSide == .left) ? .right : .left
        let overlayFrame = (targetSide == .left)
            ? CGRect(x: 6, y: 6, width: b.width / 2 - 9, height: b.height - 12)
            : CGRect(x: b.width / 2 + 3, y: 6, width: b.width / 2 - 9, height: b.height - 12)

        let assist = DeskSnapAssistOverlay(frame: overlayFrame, entries: candidates)
        assist.onSelectWindow = { [weak self] chosen in
            self?.dismissSnapAssist()
            self?.minimizedEntries.removeAll { $0.window === chosen }
            chosen.view.isHidden = false
            self?.bringToFront(chosen)
            chosen.snapToSide(targetSide == .left ? .splitLeft : .splitRight)
            NotificationCenter.default.post(name: .deskMinimizedWindowsDidChange, object: nil)
        }
        assist.onDismiss = { [weak self] in
            self?.dismissSnapAssist()
        }
        layer.addSubview(assist)
        layer.bringSubviewToFront(assist)
        snapAssistView = assist
    }

    func dismissSnapAssist() {
        snapAssistView?.removeFromSuperview()
        snapAssistView = nil
    }

    private func captureSnapshot(of view: UIView) -> UIImage? {
        let size = view.bounds.size
        guard size.width > 10 && size.height > 10 else { return nil }
        let scale: CGFloat = 0.5
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { _ in
            view.drawHierarchy(in: CGRect(origin: .zero, size: targetSize), afterScreenUpdates: false)
        }
    }
}

/// Windows 11-style Snap Assist overlay shown on the opposite half of the screen after edge-snapping a window.
private final class DeskSnapAssistOverlay: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    var onSelectWindow: ((DeskFloatingWindowViewController) -> Void)?
    var onDismiss: (() -> Void)?

    private let entries: [DeskMinimizedWindowEntry]
    private let collectionView: UICollectionView

    init(frame: CGRect, entries: [DeskMinimizedWindowEntry]) {
        self.entries = entries
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 12
        layout.minimumLineSpacing = 14
        layout.sectionInset = UIEdgeInsets(top: 12, left: 16, bottom: 16, right: 16)
        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        backgroundColor = UIColor(red: 0.08, green: 0.10, blue: 0.15, alpha: 0.86)
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        layer.borderWidth = 1.2
        layer.borderColor = UIColor(white: 1.0, alpha: 0.24).cgColor
        clipsToBounds = true

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleBackdropTap(_:)))
        tap.cancelsTouchesInView = false
        addGestureRecognizer(tap)

        let titleLabel = UILabel()
        titleLabel.text = "选择要分屏到此处的应用（点击空白取消）"
        titleLabel.font = .systemFont(ofSize: 13.5, weight: .semibold)
        titleLabel.textColor = DeskTheme.primaryText
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(SnapAssistCardCell.self, forCellWithReuseIdentifier: SnapAssistCardCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(collectionView)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),

            collectionView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            collectionView.leadingAnchor.constraint(equalTo: leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @objc private func handleBackdropTap(_ gesture: UITapGestureRecognizer) {
        let pt = gesture.location(in: collectionView)
        if collectionView.indexPathForItem(at: pt) == nil {
            onDismiss?()
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        entries.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: SnapAssistCardCell.reuseID, for: indexPath) as! SnapAssistCardCell
        cell.configure(with: entries[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let w = max(160, (collectionView.bounds.width - 48) / 2)
        return CGSize(width: w, height: 185)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onSelectWindow?(entries[indexPath.item].window)
    }
}

private final class SnapAssistCardCell: UICollectionViewCell {
    static let reuseID = "SnapAssistCardCell"
    private let titleLabel = UILabel()
    private let imgView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = UIColor(red: 0.15, green: 0.18, blue: 0.24, alpha: 0.96)
        contentView.layer.cornerRadius = 12
        contentView.layer.borderWidth = 0.8
        contentView.layer.borderColor = UIColor(white: 1.0, alpha: 0.18).cgColor
        contentView.clipsToBounds = true

        titleLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        titleLabel.textColor = DeskTheme.primaryText
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        imgView.contentMode = .scaleAspectFit
        imgView.backgroundColor = UIColor(red: 0.09, green: 0.10, blue: 0.14, alpha: 1)
        imgView.layer.cornerRadius = 8
        imgView.clipsToBounds = true
        imgView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imgView)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),

            imgView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            imgView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            imgView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            imgView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with entry: DeskMinimizedWindowEntry) {
        titleLabel.text = entry.title
        imgView.image = entry.snapshot
    }
}
