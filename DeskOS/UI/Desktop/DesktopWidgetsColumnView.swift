//
//  DesktopWidgetsColumnView.swift
//  DeskOS
//
//  Freely draggable modular desktop widgets (Clock, Performance Monitor, Scratchpad).
//  Each widget can be dragged anywhere on the desktop and remembers its (x, y) position.
//  Empty areas pass touches directly through to the desktop icon grid underneath.
//

import UIKit

final class DesktopWidgetsColumnView: UIView, UITextViewDelegate {

    var onWidgetLayoutChanged: (() -> Void)?

    private let clockCard = DraggableWidgetCard(widgetKey: "clock")
    private let timeLabel = UILabel()
    private let dateLabel = UILabel()

    private let sysCard = DraggableWidgetCard(widgetKey: "system")
    private let sysStatsLabel = UILabel()
    private let sysProgress = UIProgressView(progressViewStyle: .default)

    private let scratchCard = DraggableWidgetCard(widgetKey: "scratchpad")
    private let scratchTextView = UITextView()

    private var timer: Timer?
    private var didInitialLayout = false

    private let widgetWidth: CGFloat = 248

    private let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private let dateFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"
        return f
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        setupClockWidget()
        setupSystemWidget()
        setupScratchpadWidget()
        for card in [clockCard, sysCard, scratchCard] {
            card.onDidSnapToGrid = { [weak self] in
                self?.onWidgetLayoutChanged?()
            }
        }
        reloadVisibility()
        startUpdates()
    }

    func occupiedFrames() -> [CGRect] {
        [clockCard, sysCard, scratchCard]
            .filter { !$0.isHidden && $0.frame.width > 10 }
            .map { $0.frame.insetBy(dx: -8, dy: -8) }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    /// Pass touches through empty areas so the desktop grid underneath remains 100% interactive
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        for subview in subviews.reversed() where !subview.isHidden && subview.alpha > 0.01 {
            let converted = subview.convert(point, from: self)
            if let hit = subview.hitTest(converted, with: event) {
                return hit
            }
        }
        return nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 100 && bounds.height > 100 else { return }
        if !didInitialLayout {
            didInitialLayout = true
            layoutWidgetsFromSavedOrDefault()
        } else {
            clampAllWidgetsToBounds()
        }
    }

    func reloadVisibility() {
        let s = DeskSettings.shared
        clockCard.isHidden = !s.showClockWidget
        sysCard.isHidden = !s.showSystemMonitorWidget
        scratchCard.isHidden = !s.showScratchpadWidget

        DeskTheme.styleGlassSurface(clockCard, cornerRadius: 18)
        DeskTheme.styleGlassSurface(sysCard, cornerRadius: 18)
        DeskTheme.styleGlassSurface(scratchCard, cornerRadius: 18)

        if didInitialLayout {
            layoutWidgetsFromSavedOrDefault()
            onWidgetLayoutChanged?()
        }
    }

    private func layoutWidgetsFromSavedOrDefault() {
        let rightX = max(16, bounds.width - widgetWidth - 22)
        let topStart: CGFloat = 18

        let clockSize = CGSize(width: widgetWidth, height: 102)
        let sysSize = CGSize(width: widgetWidth, height: 112)
        let scratchSize = CGSize(width: widgetWidth, height: 176)

        let clockOrigin = DeskSettings.shared.savedWidgetOrigin(for: "clock") ?? CGPoint(x: rightX, y: topStart)
        let sysOrigin = DeskSettings.shared.savedWidgetOrigin(for: "system") ?? CGPoint(x: rightX, y: topStart + clockSize.height + 14)
        let scratchOrigin = DeskSettings.shared.savedWidgetOrigin(for: "scratchpad") ?? CGPoint(x: rightX, y: topStart + clockSize.height + sysSize.height + 28)

        clockCard.frame = CGRect(origin: clockOrigin, size: clockSize)
        sysCard.frame = CGRect(origin: sysOrigin, size: sysSize)
        scratchCard.frame = CGRect(origin: scratchOrigin, size: scratchSize)
        clampAllWidgetsToBounds()
    }

    private func clampAllWidgetsToBounds() {
        for card in [clockCard, sysCard, scratchCard] {
            var f = card.frame
            let maxX = max(12, bounds.width - f.width - 12)
            let maxY = max(12, bounds.height - f.height - 12)
            f.origin.x = min(max(12, f.origin.x), maxX)
            f.origin.y = min(max(12, f.origin.y), maxY)
            card.frame = f
        }
    }

    private func setupClockWidget() {
        DeskTheme.styleGlassSurface(clockCard, cornerRadius: 18)
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 42, weight: .light)
        timeLabel.textColor = DeskTheme.primaryText
        timeLabel.translatesAutoresizingMaskIntoConstraints = false

        dateLabel.font = .systemFont(ofSize: 13.5, weight: .medium)
        dateLabel.textColor = DeskTheme.secondaryText
        dateLabel.translatesAutoresizingMaskIntoConstraints = false

        clockCard.addSubview(timeLabel)
        clockCard.addSubview(dateLabel)
        NSLayoutConstraint.activate([
            timeLabel.topAnchor.constraint(equalTo: clockCard.topAnchor, constant: 14),
            timeLabel.leadingAnchor.constraint(equalTo: clockCard.leadingAnchor, constant: 18),
            timeLabel.trailingAnchor.constraint(equalTo: clockCard.trailingAnchor, constant: -18),

            dateLabel.topAnchor.constraint(equalTo: timeLabel.bottomAnchor, constant: 2),
            dateLabel.leadingAnchor.constraint(equalTo: clockCard.leadingAnchor, constant: 18)
        ])
        addSubview(clockCard)
    }

    private func setupSystemWidget() {
        DeskTheme.styleGlassSurface(sysCard, cornerRadius: 18)
        let titleLabel = UILabel()
        titleLabel.text = "性能与内存"
        titleLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        titleLabel.textColor = DeskTheme.secondaryText
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let cleanBtn = UIButton(type: .system)
        cleanBtn.setTitle("释放缓存", for: .normal)
        cleanBtn.titleLabel?.font = .systemFont(ofSize: 11.5, weight: .semibold)
        cleanBtn.setTitleColor(DeskTheme.accentColor, for: .normal)
        cleanBtn.translatesAutoresizingMaskIntoConstraints = false
        cleanBtn.addTarget(self, action: #selector(didTapPurge), for: .touchUpInside)

        sysStatsLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        sysStatsLabel.textColor = DeskTheme.primaryText
        sysStatsLabel.numberOfLines = 2
        sysStatsLabel.translatesAutoresizingMaskIntoConstraints = false

        sysProgress.trackTintColor = UIColor(white: 1.0, alpha: 0.14)
        sysProgress.progressTintColor = UIColor(red: 0.28, green: 0.78, blue: 0.56, alpha: 1.0)
        sysProgress.layer.cornerRadius = 3
        sysProgress.clipsToBounds = true
        sysProgress.translatesAutoresizingMaskIntoConstraints = false

        sysCard.addSubview(titleLabel)
        sysCard.addSubview(cleanBtn)
        sysCard.addSubview(sysStatsLabel)
        sysCard.addSubview(sysProgress)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: sysCard.topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: sysCard.leadingAnchor, constant: 16),

            cleanBtn.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            cleanBtn.trailingAnchor.constraint(equalTo: sysCard.trailingAnchor, constant: -14),

            sysStatsLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            sysStatsLabel.leadingAnchor.constraint(equalTo: sysCard.leadingAnchor, constant: 16),
            sysStatsLabel.trailingAnchor.constraint(equalTo: sysCard.trailingAnchor, constant: -16),

            sysProgress.topAnchor.constraint(equalTo: sysStatsLabel.bottomAnchor, constant: 10),
            sysProgress.leadingAnchor.constraint(equalTo: sysCard.leadingAnchor, constant: 16),
            sysProgress.trailingAnchor.constraint(equalTo: sysCard.trailingAnchor, constant: -16),
            sysProgress.heightAnchor.constraint(equalToConstant: 5)
        ])
        addSubview(sysCard)
    }

    private func setupScratchpadWidget() {
        DeskTheme.styleGlassSurface(scratchCard, cornerRadius: 18)
        let header = UILabel()
        header.text = "桌面便签（按住顶部可拖动）"
        header.font = .systemFont(ofSize: 12, weight: .semibold)
        header.textColor = UIColor(red: 1.0, green: 0.82, blue: 0.30, alpha: 1.0)
        header.translatesAutoresizingMaskIntoConstraints = false

        scratchTextView.backgroundColor = .clear
        scratchTextView.font = .systemFont(ofSize: 13)
        scratchTextView.textColor = DeskTheme.primaryText
        scratchTextView.text = DeskSettings.shared.scratchpadText
        scratchTextView.delegate = self
        scratchTextView.textContainerInset = .zero
        scratchTextView.textContainer.lineFragmentPadding = 0
        scratchTextView.translatesAutoresizingMaskIntoConstraints = false

        scratchCard.addSubview(header)
        scratchCard.addSubview(scratchTextView)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: scratchCard.topAnchor, constant: 12),
            header.leadingAnchor.constraint(equalTo: scratchCard.leadingAnchor, constant: 16),
            header.trailingAnchor.constraint(equalTo: scratchCard.trailingAnchor, constant: -16),

            scratchTextView.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 8),
            scratchTextView.leadingAnchor.constraint(equalTo: scratchCard.leadingAnchor, constant: 16),
            scratchTextView.trailingAnchor.constraint(equalTo: scratchCard.trailingAnchor, constant: -16),
            scratchTextView.bottomAnchor.constraint(equalTo: scratchCard.bottomAnchor, constant: -12)
        ])
        addSubview(scratchCard)
    }

    private func startUpdates() {
        updateMetrics()
        timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.updateMetrics()
        }
    }

    func updateMetrics() {
        let now = Date()
        timeLabel.text = timeFmt.string(from: now)
        dateLabel.text = dateFmt.string(from: now)

        let appMB = DeskMemoryOptimizer.shared.processMemoryMB()
        let sys = DeskMemoryOptimizer.shared.systemMemoryStats()
        let usedMB = max(0, sys.totalMB - sys.availableMB)
        let ratio = sys.totalMB > 0 ? Float(usedMB / sys.totalMB) : 0.3
        sysStatsLabel.text = String(format: "DeskOS 占用: %.1f MB\n系统可用内存: %.0f / %.0f MB", appMB, sys.availableMB, sys.totalMB)
        sysProgress.setProgress(min(1.0, max(0.05, ratio)), animated: false)
    }

    @objc private func didTapPurge() {
        DeskMemoryOptimizer.shared.purgeCaches()
        updateMetrics()
    }

    func textViewDidChange(_ textView: UITextView) {
        DeskSettings.shared.scratchpadText = textView.text
    }
}

private final class DraggableWidgetCard: UIView {
    let widgetKey: String
    var onDidSnapToGrid: (() -> Void)?
    private var dragStartOrigin: CGPoint = .zero

    init(widgetKey: String) {
        self.widgetKey = widgetKey
        super.init(frame: .zero)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.cancelsTouchesInView = false
        addGestureRecognizer(pan)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard let container = superview else { return }
        switch gesture.state {
        case .began:
            dragStartOrigin = frame.origin
            container.bringSubviewToFront(self)
            UIView.animate(withDuration: 0.14) {
                self.transform = CGAffineTransform(scaleX: 1.03, y: 1.03)
                self.alpha = 0.92
            }
        case .changed:
            let t = gesture.translation(in: container)
            let maxX = max(12, container.bounds.width - bounds.width - 12)
            let maxY = max(12, container.bounds.height - bounds.height - 12)
            let newX = min(max(12, dragStartOrigin.x + t.x), maxX)
            let newY = min(max(12, dragStartOrigin.y + t.y), maxY)
            center = CGPoint(x: newX + bounds.width / 2, y: newY + bounds.height / 2)
        case .ended, .cancelled:
            let snapped = snapToGrid(origin: frame.origin, in: container.bounds, widgetSize: bounds.size)
            UIView.animate(withDuration: 0.24, delay: 0, usingSpringWithDamping: 0.80, initialSpringVelocity: 0.4, options: .curveEaseOut) {
                self.transform = .identity
                self.alpha = 1.0
                self.frame.origin = snapped
            } completion: { _ in
                DeskSettings.shared.saveWidgetOrigin(snapped, for: self.widgetKey)
                self.onDidSnapToGrid?()
            }
        default:
            break
        }
    }

    /// Snaps widget cleanly onto a 3-column x uniform-row desktop grid
    private func snapToGrid(origin: CGPoint, in bounds: CGRect, widgetSize: CGSize) -> CGPoint {
        let marginX: CGFloat = 22
        let marginTop: CGFloat = 18
        let rowStep: CGFloat = 118

        let colCandidates: [CGFloat] = [
            marginX,
            max(marginX, (bounds.width - widgetSize.width) / 2),
            max(marginX, bounds.width - widgetSize.width - marginX)
        ]

        var bestX = colCandidates[0]
        var minDistX = CGFloat.greatestFiniteMagnitude
        for cx in colCandidates {
            let d = abs(origin.x - cx)
            if d < minDistX {
                minDistX = d
                bestX = cx
            }
        }

        let maxY = max(marginTop, bounds.height - widgetSize.height - 14)
        let rowIndex = max(0, round((origin.y - marginTop) / rowStep))
        let bestY = min(marginTop + rowIndex * rowStep, maxY)
        return CGPoint(x: bestX, y: bestY)
    }
}
