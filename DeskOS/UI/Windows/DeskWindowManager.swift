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
