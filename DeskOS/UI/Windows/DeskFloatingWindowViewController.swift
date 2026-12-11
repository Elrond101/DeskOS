//
//  DeskFloatingWindowViewController.swift
//  DeskOS
//
//  Reusable macOS-style floating window container providing:
//  - Red (Close), Yellow (Shrink to fixed compact draggable size / Restore), Green (Maximize / Restore)
//  - Smooth title-bar dragging across the desktop
//

import UIKit

enum DeskWindowSizeState {
    case normal
    case shrunk
    case maximized
}

class DeskFloatingWindowViewController: UIViewController {

    let windowCard = UIView()
    let titleBar = UIView()
    let windowTitleLabel = UILabel()
    let contentContainer = UIView()

    private(set) var windowState: DeskWindowSizeState = .normal
    private var didLayoutInitialFrame = false
    private var dragStartOrigin: CGPoint = .zero
    private var savedFloatingOrigin: CGPoint?

    var normalWindowSize: CGSize { CGSize(width: 800, height: 560) }
    var shrunkWindowSize: CGSize { CGSize(width: 540, height: 390) }
    var startsMaximized: Bool { false }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0, alpha: 0.24)
        setupWindowChrome()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds.width > 100 && view.bounds.height > 100 else { return }
        if !didLayoutInitialFrame {
            didLayoutInitialFrame = true
            windowState = startsMaximized ? .maximized : .normal
            applyWindowFrame(animated: false)
        } else if windowState == .maximized {
            applyWindowFrame(animated: false)
        }
    }

    private func setupWindowChrome() {
        let bgTap = UITapGestureRecognizer(target: self, action: #selector(handleBackdropTap(_:)))
        bgTap.cancelsTouchesInView = false
        view.addGestureRecognizer(bgTap)

        windowCard.backgroundColor = DeskTheme.windowBodyBackground
        windowCard.layer.cornerRadius = 18
        windowCard.layer.cornerCurve = .continuous
        windowCard.layer.borderWidth = 1.0
        windowCard.layer.borderColor = DeskTheme.hairlineBorder.cgColor
        windowCard.clipsToBounds = true
        view.addSubview(windowCard)

        titleBar.backgroundColor = DeskTheme.windowChromeBackground
        titleBar.translatesAutoresizingMaskIntoConstraints = false
        windowCard.addSubview(titleBar)

        // macOS Traffic Lights: Red (Close), Yellow (Shrink), Green (Maximize)
        let redDot = makeTrafficDot(color: UIColor(red: 1.0, green: 0.37, blue: 0.34, alpha: 1), action: #selector(didTapCloseWindow))
        let yellowDot = makeTrafficDot(color: UIColor(red: 1.0, green: 0.74, blue: 0.18, alpha: 1), action: #selector(didTapShrinkWindow))
        let greenDot = makeTrafficDot(color: UIColor(red: 0.16, green: 0.80, blue: 0.26, alpha: 1), action: #selector(didTapMaximizeWindow))

        let dotsStack = UIStackView(arrangedSubviews: [redDot, yellowDot, greenDot])
        dotsStack.axis = .horizontal
        dotsStack.spacing = 8
        dotsStack.alignment = .center
        dotsStack.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(dotsStack)

        windowTitleLabel.font = .systemFont(ofSize: 14.5, weight: .semibold)
        windowTitleLabel.textColor = DeskTheme.primaryText
        windowTitleLabel.lineBreakMode = .byTruncatingMiddle
        windowTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(windowTitleLabel)

        contentContainer.backgroundColor = .clear
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        windowCard.addSubview(contentContainer)

        NSLayoutConstraint.activate([
            titleBar.topAnchor.constraint(equalTo: windowCard.topAnchor),
            titleBar.leadingAnchor.constraint(equalTo: windowCard.leadingAnchor),
            titleBar.trailingAnchor.constraint(equalTo: windowCard.trailingAnchor),
            titleBar.heightAnchor.constraint(equalToConstant: 46),

            dotsStack.leadingAnchor.constraint(equalTo: titleBar.leadingAnchor, constant: 16),
            dotsStack.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            windowTitleLabel.centerXAnchor.constraint(equalTo: titleBar.centerXAnchor),
            windowTitleLabel.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),
            windowTitleLabel.widthAnchor.constraint(lessThanOrEqualTo: titleBar.widthAnchor, multiplier: 0.45),

            contentContainer.topAnchor.constraint(equalTo: titleBar.bottomAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: windowCard.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: windowCard.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: windowCard.bottomAnchor)
        ])

        // Drag title bar to move window smoothly
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleTitleBarPan(_:)))
        titleBar.addGestureRecognizer(pan)

        // Double-tap title bar to toggle maximize
        let dblTap = UITapGestureRecognizer(target: self, action: #selector(didTapMaximizeWindow))
        dblTap.numberOfTapsRequired = 2
        titleBar.addGestureRecognizer(dblTap)
    }

    private func makeTrafficDot(color: UIColor, action: Selector) -> UIButton {
        let btn = UIButton(type: .custom)
        btn.backgroundColor = color
        btn.layer.cornerRadius = 7.5
        btn.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            btn.widthAnchor.constraint(equalToConstant: 15),
            btn.heightAnchor.constraint(equalToConstant: 15)
        ])
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }

    @objc private func handleBackdropTap(_ gesture: UITapGestureRecognizer) {
        let loc = gesture.location(in: view)
        if !windowCard.frame.contains(loc) && windowState != .shrunk {
            didTapCloseWindow()
        }
    }

    @objc func didTapCloseWindow() {
        dismiss(animated: true)
    }

    @objc func didTapShrinkWindow() {
        windowState = (windowState == .shrunk) ? .normal : .shrunk
        applyWindowFrame(animated: true)
    }

    @objc func didTapMaximizeWindow() {
        windowState = (windowState == .maximized) ? .normal : .maximized
        applyWindowFrame(animated: true)
    }

    private func applyWindowFrame(animated: Bool) {
        let bounds = view.bounds
        let targetFrame: CGRect
        let cornerRadius: CGFloat

        switch windowState {
        case .maximized:
            targetFrame = CGRect(
                x: 0,
                y: DeskTheme.menuBarHeight,
                width: bounds.width,
                height: bounds.height - DeskTheme.menuBarHeight
            )
            cornerRadius = 0
        case .shrunk:
            let sz = CGSize(
                width: min(shrunkWindowSize.width, bounds.width - 24),
                height: min(shrunkWindowSize.height, bounds.height - DeskTheme.menuBarHeight - 24)
            )
            let origin = savedFloatingOrigin ?? CGPoint(
                x: (bounds.width - sz.width) / 2,
                y: max(DeskTheme.menuBarHeight + 16, (bounds.height - sz.height) / 2)
            )
            targetFrame = clampFrame(CGRect(origin: origin, size: sz))
            cornerRadius = 18
        case .normal:
            let sz = CGSize(
                width: min(normalWindowSize.width, bounds.width - 40),
                height: min(normalWindowSize.height, bounds.height - DeskTheme.menuBarHeight - 40)
            )
            let origin = CGPoint(
                x: (bounds.width - sz.width) / 2,
                y: max(DeskTheme.menuBarHeight + 16, (bounds.height - sz.height) / 2)
            )
            targetFrame = clampFrame(CGRect(origin: origin, size: sz))
            cornerRadius = 18
        }

        let updates = {
            self.windowCard.frame = targetFrame
            self.windowCard.layer.cornerRadius = cornerRadius
            self.view.backgroundColor = self.windowState == .shrunk
                ? UIColor(white: 0, alpha: 0.08)
                : UIColor(white: 0, alpha: 0.24)
            self.windowCard.layoutIfNeeded()
        }

        if animated {
            UIView.animate(withDuration: 0.24, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0.4, options: .curveEaseOut, animations: updates)
        } else {
            updates()
        }
    }

    private func clampFrame(_ rect: CGRect) -> CGRect {
        var r = rect
        let minY = DeskTheme.menuBarHeight + 4
        let maxX = max(8, view.bounds.width - r.width - 8)
        let maxY = max(minY, view.bounds.height - r.height - 8)
        r.origin.x = min(max(8, r.origin.x), maxX)
        r.origin.y = min(max(minY, r.origin.y), maxY)
        return r
    }

    @objc private func handleTitleBarPan(_ gesture: UIPanGestureRecognizer) {
        if windowState == .maximized {
            // Dragging a maximized window restores it smoothly to normal size
            if gesture.state == .began {
                windowState = .normal
                applyWindowFrame(animated: true)
            }
            return
        }

        switch gesture.state {
        case .began:
            dragStartOrigin = windowCard.frame.origin
        case .changed:
            let t = gesture.translation(in: view)
            let proposed = CGRect(
                x: dragStartOrigin.x + t.x,
                y: dragStartOrigin.y + t.y,
                width: windowCard.frame.width,
                height: windowCard.frame.height
            )
            windowCard.frame = clampFrame(proposed)
        case .ended, .cancelled:
            savedFloatingOrigin = windowCard.frame.origin
        default:
            break
        }
    }
}
