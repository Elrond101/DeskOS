//
//  DeskFloatingWindowViewController.swift
//  DeskOS
//
//  Multi-window container with unmistakable Windows-style controls:
//  - Minimize (—), Maximize/Restore Toggle (□ / ❐), Close (✕) — large finger-friendly buttons
//  - Portrait-proportioned shrunk floating window (freely draggable)
//  - Windows-style Left / Right edge snap split-screen for documents & folders
//

import UIKit

enum DeskWindowSizeState {
    case portraitFloating
    case maximized
    case splitLeft
    case splitRight
}

class DeskFloatingWindowViewController: UIViewController, UIGestureRecognizerDelegate {

    let titleBar = UIView()
    let windowTitleLabel = UILabel()
    let contentContainer = UIView()

    private var titleLeadingConstraint: NSLayoutConstraint!
    private var titleTrailingConstraint: NSLayoutConstraint!
    private let minimizeButton = UIButton(type: .system)
    private let maxRestoreButton = UIButton(type: .system)
    private let closeButton = UIButton(type: .system)
    private var focusTapGesture: UITapGestureRecognizer?

    private(set) var windowState: DeskWindowSizeState = .portraitFloating
    private var dragStartOrigin: CGPoint = .zero
    private var currentSnapSide: DeskWindowManager.SnapSide = .none

    /// Proportional shrunk floating size (4:3 matching iPad Air 2's 1024x768 full screen)
    var portraitFloatingSize: CGSize { CGSize(width: 660, height: 495) }
    var startsMaximized: Bool { false }
    var supportsSplitScreen: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupWindowChrome()
    }

    func windowWillClose() {
        // Subclasses override to save state
    }

    func pinTitleLeading(to anchor: NSLayoutXAxisAnchor, constant: CGFloat = 8) {
        titleLeadingConstraint.isActive = false
        titleLeadingConstraint = windowTitleLabel.leadingAnchor.constraint(equalTo: anchor, constant: constant)
        titleLeadingConstraint.isActive = true
    }

    func pinTitleTrailing(to anchor: NSLayoutXAxisAnchor, constant: CGFloat = -10) {
        titleTrailingConstraint.isActive = false
        titleTrailingConstraint = windowTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: anchor, constant: constant)
        titleTrailingConstraint.isActive = true
    }

    func applyInitialFrame(in workspaceBounds: CGRect, cascadeOffset: CGFloat) {
        windowState = startsMaximized ? .maximized : .portraitFloating
        applyWindowState(in: workspaceBounds, cascadeOffset: cascadeOffset, animated: false)
    }

    private func setupWindowChrome() {
        view.backgroundColor = DeskTheme.windowBodyBackground
        view.layer.cornerRadius = 16
        view.layer.cornerCurve = .continuous
        view.layer.borderWidth = 1.0
        view.layer.borderColor = UIColor(white: 1.0, alpha: 0.22).cgColor
        view.clipsToBounds = true

        // Tap anywhere on window to focus / bring to front (never intercept PencilKit touches!)
        let focusTap = UITapGestureRecognizer(target: self, action: #selector(handleFocusTap))
        focusTap.cancelsTouchesInView = false
        focusTap.delaysTouchesBegan = false
        focusTap.delaysTouchesEnded = false
        focusTap.delegate = self
        focusTapGesture = focusTap
        view.addGestureRecognizer(focusTap)

        titleBar.backgroundColor = DeskTheme.windowChromeBackground
        titleBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleBar)

        let titleBottomLine = UIView()
        titleBottomLine.backgroundColor = DeskTheme.hairlineBorder
        titleBottomLine.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(titleBottomLine)

        windowTitleLabel.font = .systemFont(ofSize: 14.5, weight: .semibold)
        windowTitleLabel.textColor = DeskTheme.primaryText
        windowTitleLabel.lineBreakMode = .byTruncatingMiddle
        windowTitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        windowTitleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        windowTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(windowTitleLabel)

        // Finger-friendly, unmistakable Windows-style 3 buttons (38x32 pt each)
        configureControlButton(minimizeButton, symbol: "minus", tint: DeskTheme.primaryText, bg: UIColor(white: 1, alpha: 0.08), action: #selector(didTapMinimizeWindow))
        configureControlButton(maxRestoreButton, symbol: "square", tint: DeskTheme.primaryText, bg: UIColor(white: 1, alpha: 0.08), action: #selector(didTapToggleMaxRestore))
        configureControlButton(closeButton, symbol: "xmark", tint: .white, bg: UIColor(red: 0.88, green: 0.26, blue: 0.24, alpha: 0.90), action: #selector(didTapCloseWindow))

        let controlsStack = UIStackView(arrangedSubviews: [minimizeButton, maxRestoreButton, closeButton])
        controlsStack.axis = .horizontal
        controlsStack.spacing = 6
        controlsStack.alignment = .center
        controlsStack.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(controlsStack)

        contentContainer.backgroundColor = .clear
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(contentContainer)

        titleLeadingConstraint = windowTitleLabel.leadingAnchor.constraint(equalTo: titleBar.leadingAnchor, constant: 14)
        titleTrailingConstraint = windowTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: controlsStack.leadingAnchor, constant: -10)

        NSLayoutConstraint.activate([
            titleBar.topAnchor.constraint(equalTo: view.topAnchor),
            titleBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            titleBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            titleBar.heightAnchor.constraint(equalToConstant: 48),

            titleBottomLine.leadingAnchor.constraint(equalTo: titleBar.leadingAnchor),
            titleBottomLine.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor),
            titleBottomLine.bottomAnchor.constraint(equalTo: titleBar.bottomAnchor),
            titleBottomLine.heightAnchor.constraint(equalToConstant: 0.5),

            controlsStack.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor, constant: -10),
            controlsStack.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            titleLeadingConstraint,
            windowTitleLabel.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),
            titleTrailingConstraint,

            contentContainer.topAnchor.constraint(equalTo: titleBar.bottomAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleTitleBarPan(_:)))
        titleBar.addGestureRecognizer(pan)

        let dblTap = UITapGestureRecognizer(target: self, action: #selector(didTapToggleMaxRestore))
        dblTap.numberOfTapsRequired = 2
        titleBar.addGestureRecognizer(dblTap)
    }

    private func configureControlButton(_ btn: UIButton, symbol: String, tint: UIColor, bg: UIColor, action: Selector) {
        let cfg = UIImage.SymbolConfiguration(pointSize: 13.5, weight: .bold)
        btn.setImage(UIImage(systemName: symbol, withConfiguration: cfg), for: .normal)
        btn.tintColor = tint
        btn.backgroundColor = bg
        btn.layer.cornerRadius = 8
        btn.layer.cornerCurve = .continuous
        btn.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            btn.widthAnchor.constraint(equalToConstant: 38),
            btn.heightAnchor.constraint(equalToConstant: 32)
        ])
        btn.addTarget(self, action: action, for: .touchUpInside)
    }

    private func updateMaxRestoreIcon() {
        let symbol = (windowState == .maximized) ? "square.on.square" : "square"
        let cfg = UIImage.SymbolConfiguration(pointSize: 13.5, weight: .bold)
        maxRestoreButton.setImage(UIImage(systemName: symbol, withConfiguration: cfg), for: .normal)
    }

    @objc private func handleFocusTap() {
        DeskWindowManager.shared.bringToFront(self)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer === focusTapGesture {
            // Never receive or delay touches on PKCanvasView (prevents swallowing stroke start!)
            var v = touch.view
            while let cur = v {
                if NSStringFromClass(type(of: cur)).contains("PKCanvas") {
                    return false
                }
                v = cur.superview
            }
        }
        return true
    }

    @objc func didTapMinimizeWindow() {
        DeskWindowManager.shared.minimizeWindow(self)
    }

    @objc func didTapToggleMaxRestore() {
        DeskWindowManager.shared.bringToFront(self)
        windowState = (windowState == .maximized) ? .portraitFloating : .maximized
        applyWindowState(in: DeskWindowManager.shared.workspaceBounds, cascadeOffset: 0, animated: true)
    }

    @objc func didTapCloseWindow() {
        DeskWindowManager.shared.closeWindow(self)
    }

    func snapToSide(_ state: DeskWindowSizeState) {
        windowState = state
        applyWindowState(in: DeskWindowManager.shared.workspaceBounds, cascadeOffset: 0, animated: true)
    }

    private func applyWindowState(in bounds: CGRect, cascadeOffset: CGFloat, animated: Bool) {
        let targetFrame: CGRect
        let cornerRadius: CGFloat

        switch windowState {
        case .maximized:
            targetFrame = bounds
            cornerRadius = 0
        case .splitLeft:
            targetFrame = CGRect(x: 0, y: 0, width: bounds.width / 2 - 1, height: bounds.height)
            cornerRadius = 10
        case .splitRight:
            targetFrame = CGRect(x: bounds.width / 2 + 1, y: 0, width: bounds.width / 2 - 1, height: bounds.height)
            cornerRadius = 10
        case .portraitFloating:
            let w = min(portraitFloatingSize.width, bounds.width - 28)
            let h = min(portraitFloatingSize.height, bounds.height - 20)
            let x = min(max(12, (bounds.width - w) / 2 + cascadeOffset), max(12, bounds.width - w - 12))
            let y = min(max(10, (bounds.height - h) / 2 + cascadeOffset * 0.5), max(10, bounds.height - h - 10))
            targetFrame = CGRect(x: x, y: y, width: w, height: h)
            cornerRadius = 16
        }

        updateMaxRestoreIcon()

        let updates = {
            self.view.frame = targetFrame
            self.view.layer.cornerRadius = cornerRadius
            self.view.layoutIfNeeded()
        }

        if animated {
            UIView.animate(withDuration: 0.24, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0.4, options: .curveEaseOut, animations: updates)
        } else {
            updates()
        }
    }

    @objc private func handleTitleBarPan(_ gesture: UIPanGestureRecognizer) {
        guard let superview = view.superview else { return }
        let bounds = superview.bounds

        switch gesture.state {
        case .began:
            DeskWindowManager.shared.bringToFront(self)
            if windowState == .maximized || windowState == .splitLeft || windowState == .splitRight {
                // Smoothly restore to portrait floating centered under finger
                let touch = gesture.location(in: superview)
                windowState = .portraitFloating
                let w = min(portraitFloatingSize.width, bounds.width - 28)
                let h = min(portraitFloatingSize.height, bounds.height - 20)
                let newX = min(max(8, touch.x - w / 2), max(8, bounds.width - w - 8))
                let newY = min(max(4, touch.y - 24), max(4, bounds.height - h - 4))
                view.frame = CGRect(x: newX, y: newY, width: w, height: h)
                view.layer.cornerRadius = 16
                updateMaxRestoreIcon()
            }
            dragStartOrigin = view.frame.origin
            currentSnapSide = .none

        case .changed:
            let t = gesture.translation(in: superview)
            let newX = dragStartOrigin.x + t.x
            let newY = max(0, min(dragStartOrigin.y + t.y, bounds.height - 60))
            view.frame.origin = CGPoint(x: newX, y: newY)

            if supportsSplitScreen {
                let touchX = gesture.location(in: superview).x
                let edgeThreshold: CGFloat = 46
                let side: DeskWindowManager.SnapSide
                if touchX <= edgeThreshold || view.frame.minX < -30 {
                    side = .left
                } else if touchX >= bounds.width - edgeThreshold || view.frame.maxX > bounds.width + 30 {
                    side = .right
                } else {
                    side = .none
                }
                if side != currentSnapSide {
                    currentSnapSide = side
                    DeskWindowManager.shared.updateSnapPreview(for: side)
                }
            }

        case .ended, .cancelled:
            DeskWindowManager.shared.updateSnapPreview(for: .none)
            if supportsSplitScreen && currentSnapSide == .left {
                windowState = .splitLeft
                applyWindowState(in: bounds, cascadeOffset: 0, animated: true)
                DeskWindowManager.shared.presentSnapAssist(oppositeTo: .left, excluding: self)
            } else if supportsSplitScreen && currentSnapSide == .right {
                windowState = .splitRight
                applyWindowState(in: bounds, cascadeOffset: 0, animated: true)
                DeskWindowManager.shared.presentSnapAssist(oppositeTo: .right, excluding: self)
            } else {
                // Keep window title bar safely reachable on screen
                let clampedX = min(max(-view.frame.width + 120, view.frame.origin.x), bounds.width - 120)
                let clampedY = min(max(0, view.frame.origin.y), bounds.height - 56)
                UIView.animate(withDuration: 0.16) {
                    self.view.frame.origin = CGPoint(x: clampedX, y: clampedY)
                }
            }
            currentSnapSide = .none

        default:
            break
        }
    }
}
