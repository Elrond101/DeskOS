//
//  DesktopWidgetsColumnView.swift
//  DeskOS
//
//  Customizable, grid-snapping modular desktop widgets:
//  - Clock & Date (supports optional seconds)
//  - Performance & RAM Monitor
//  - Quick Scratchpad
//  - Interactive Todo Checklist
//  Supports custom accent colors & glass card finishes!
//

import UIKit

final class DesktopWidgetsColumnView: UIView, UITextViewDelegate {

    var onWidgetLayoutChanged: (() -> Void)?

    private let clockCard = DraggableWidgetCard(widgetKey: "clock")
    private let timeLabel = UILabel()
    private let dateLabel = UILabel()

    private let sysCard = DraggableWidgetCard(widgetKey: "system")
    private let sysCleanBtn = UIButton(type: .system)
    private let sysStatsLabel = UILabel()
    private let sysProgress = UIProgressView(progressViewStyle: .default)

    private let scratchCard = DraggableWidgetCard(widgetKey: "scratchpad")
    private let scratchHeader = UILabel()
    private let scratchTextView = UITextView()

    private let todoCard = DraggableWidgetCard(widgetKey: "todo")
    private let todoHeader = UILabel()
    private let todoAddBtn = UIButton(type: .system)
    private let todoStack = UIStackView()

    private var timer: Timer?
    private var didInitialLayout = false

    private let widgetWidth: CGFloat = 248

    private let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private let timeSecFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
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
        setupTodoWidget()
        for card in [clockCard, sysCard, scratchCard, todoCard] {
            card.onDidSnapToGrid = { [weak self] in
                self?.onWidgetLayoutChanged?()
            }
        }
        reloadVisibility()
        startUpdates()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    func occupiedFrames() -> [CGRect] {
        [clockCard, sysCard, scratchCard, todoCard]
            .filter { !$0.isHidden && $0.frame.width > 10 }
            .map { $0.frame.insetBy(dx: -8, dy: -8) }
    }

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
        todoCard.isHidden = !s.showTodoWidget

        let cardBg = s.widgetCardStyle.backgroundColor
        let accent = s.widgetAccentTheme.color

        for card in [clockCard, sysCard, scratchCard, todoCard] {
            DeskTheme.styleGlassSurface(card, cornerRadius: 18, background: cardBg)
        }

        timeLabel.textColor = (s.widgetAccentTheme == .minimalWhite) ? DeskTheme.primaryText : accent
        sysCleanBtn.setTitleColor(accent, for: .normal)
        sysProgress.progressTintColor = accent
        scratchHeader.textColor = accent
        todoHeader.textColor = accent
        todoAddBtn.tintColor = accent

        rebuildTodoRows()
        restartTimer()
        updateMetrics()

        if didInitialLayout {
            layoutWidgetsFromSavedOrDefault()
            onWidgetLayoutChanged?()
        }
    }

    private func layoutWidgetsFromSavedOrDefault() {
        let rightX = max(16, bounds.width - widgetWidth - 22)
        let centerX = max(16, (bounds.width - widgetWidth) / 2)
        let topStart: CGFloat = 18

        let clockSize = CGSize(width: widgetWidth, height: 102)
        let sysSize = CGSize(width: widgetWidth, height: 112)
        let scratchSize = CGSize(width: widgetWidth, height: 176)
        let todoSize = CGSize(width: widgetWidth, height: 184)

        let clockOrigin = DeskSettings.shared.savedWidgetOrigin(for: "clock") ?? CGPoint(x: rightX, y: topStart)
        let sysOrigin = DeskSettings.shared.savedWidgetOrigin(for: "system") ?? CGPoint(x: rightX, y: topStart + clockSize.height + 14)
        let scratchOrigin = DeskSettings.shared.savedWidgetOrigin(for: "scratchpad") ?? CGPoint(x: rightX, y: topStart + clockSize.height + sysSize.height + 28)
        let todoOrigin = DeskSettings.shared.savedWidgetOrigin(for: "todo") ?? CGPoint(x: centerX, y: topStart)

        clockCard.frame = CGRect(origin: clockOrigin, size: clockSize)
        sysCard.frame = CGRect(origin: sysOrigin, size: sysSize)
        scratchCard.frame = CGRect(origin: scratchOrigin, size: scratchSize)
        todoCard.frame = CGRect(origin: todoOrigin, size: todoSize)
        clampAllWidgetsToBounds()
    }

    private func clampAllWidgetsToBounds() {
        for card in [clockCard, sysCard, scratchCard, todoCard] {
            var f = card.frame
            let maxX = max(12, bounds.width - f.width - 12)
            let maxY = max(12, bounds.height - f.height - 12)
            f.origin.x = min(max(12, f.origin.x), maxX)
            f.origin.y = min(max(12, f.origin.y), maxY)
            card.frame = f
        }
    }

    private func setupClockWidget() {
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 38, weight: .light)
        timeLabel.adjustsFontSizeToFitWidth = true
        timeLabel.minimumScaleFactor = 0.7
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

            dateLabel.topAnchor.constraint(equalTo: timeLabel.bottomAnchor, constant: 4),
            dateLabel.leadingAnchor.constraint(equalTo: clockCard.leadingAnchor, constant: 18)
        ])
        addSubview(clockCard)
    }

    private func setupSystemWidget() {
        let titleLabel = UILabel()
        titleLabel.text = "性能与内存"
        titleLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        titleLabel.textColor = DeskTheme.secondaryText
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        sysCleanBtn.setTitle("释放缓存", for: .normal)
        sysCleanBtn.titleLabel?.font = .systemFont(ofSize: 11.5, weight: .semibold)
        sysCleanBtn.translatesAutoresizingMaskIntoConstraints = false
        sysCleanBtn.addTarget(self, action: #selector(didTapPurge), for: .touchUpInside)

        sysStatsLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        sysStatsLabel.textColor = DeskTheme.primaryText
        sysStatsLabel.numberOfLines = 2
        sysStatsLabel.translatesAutoresizingMaskIntoConstraints = false

        sysProgress.trackTintColor = UIColor(white: 1.0, alpha: 0.14)
        sysProgress.layer.cornerRadius = 3
        sysProgress.clipsToBounds = true
        sysProgress.translatesAutoresizingMaskIntoConstraints = false

        sysCard.addSubview(titleLabel)
        sysCard.addSubview(sysCleanBtn)
        sysCard.addSubview(sysStatsLabel)
        sysCard.addSubview(sysProgress)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: sysCard.topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: sysCard.leadingAnchor, constant: 16),

            sysCleanBtn.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            sysCleanBtn.trailingAnchor.constraint(equalTo: sysCard.trailingAnchor, constant: -14),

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
        scratchHeader.text = "桌面便签（按住顶部拖动）"
        scratchHeader.font = .systemFont(ofSize: 12, weight: .semibold)
        scratchHeader.translatesAutoresizingMaskIntoConstraints = false

        scratchTextView.backgroundColor = .clear
        scratchTextView.font = .systemFont(ofSize: 13)
        scratchTextView.textColor = DeskTheme.primaryText
        scratchTextView.text = DeskSettings.shared.scratchpadText
        scratchTextView.delegate = self
        scratchTextView.textContainerInset = .zero
        scratchTextView.textContainer.lineFragmentPadding = 0
        scratchTextView.translatesAutoresizingMaskIntoConstraints = false

        scratchCard.addSubview(scratchHeader)
        scratchCard.addSubview(scratchTextView)

        NSLayoutConstraint.activate([
            scratchHeader.topAnchor.constraint(equalTo: scratchCard.topAnchor, constant: 12),
            scratchHeader.leadingAnchor.constraint(equalTo: scratchCard.leadingAnchor, constant: 16),
            scratchHeader.trailingAnchor.constraint(equalTo: scratchCard.trailingAnchor, constant: -16),

            scratchTextView.topAnchor.constraint(equalTo: scratchHeader.bottomAnchor, constant: 8),
            scratchTextView.leadingAnchor.constraint(equalTo: scratchCard.leadingAnchor, constant: 16),
            scratchTextView.trailingAnchor.constraint(equalTo: scratchCard.trailingAnchor, constant: -16),
            scratchTextView.bottomAnchor.constraint(equalTo: scratchCard.bottomAnchor, constant: -12)
        ])
        addSubview(scratchCard)
    }

    private func setupTodoWidget() {
        todoHeader.text = "待办清单"
        todoHeader.font = .systemFont(ofSize: 12.5, weight: .semibold)
        todoHeader.translatesAutoresizingMaskIntoConstraints = false

        todoAddBtn.setImage(UIImage(systemName: "plus.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16)), for: .normal)
        todoAddBtn.addTarget(self, action: #selector(didTapAddTodo), for: .touchUpInside)
        todoAddBtn.translatesAutoresizingMaskIntoConstraints = false

        let scroll = UIScrollView()
        scroll.showsVerticalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false

        todoStack.axis = .vertical
        todoStack.spacing = 6
        todoStack.alignment = .fill
        todoStack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(todoStack)

        todoCard.addSubview(todoHeader)
        todoCard.addSubview(todoAddBtn)
        todoCard.addSubview(scroll)

        NSLayoutConstraint.activate([
            todoHeader.topAnchor.constraint(equalTo: todoCard.topAnchor, constant: 12),
            todoHeader.leadingAnchor.constraint(equalTo: todoCard.leadingAnchor, constant: 16),

            todoAddBtn.centerYAnchor.constraint(equalTo: todoHeader.centerYAnchor),
            todoAddBtn.trailingAnchor.constraint(equalTo: todoCard.trailingAnchor, constant: -12),

            scroll.topAnchor.constraint(equalTo: todoHeader.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: todoCard.leadingAnchor, constant: 14),
            scroll.trailingAnchor.constraint(equalTo: todoCard.trailingAnchor, constant: -14),
            scroll.bottomAnchor.constraint(equalTo: todoCard.bottomAnchor, constant: -10),

            todoStack.topAnchor.constraint(equalTo: scroll.topAnchor),
            todoStack.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            todoStack.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            todoStack.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            todoStack.widthAnchor.constraint(equalTo: scroll.widthAnchor)
        ])
        addSubview(todoCard)
    }

    private func rebuildTodoRows() {
        todoStack.arrangedSubviews.forEach {
            todoStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        let items = DeskSettings.shared.todoItems
        let accent = DeskSettings.shared.widgetAccentTheme.color

        for (index, item) in items.enumerated() {
            let btn = UIButton(type: .system)
            btn.contentHorizontalAlignment = .leading
            let sym = item.isDone ? "checkmark.circle.fill" : "circle"
            btn.setImage(UIImage(systemName: sym, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14)), for: .normal)
            btn.tintColor = item.isDone ? accent : DeskTheme.secondaryText

            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 13),
                .foregroundColor: item.isDone ? DeskTheme.secondaryText : DeskTheme.primaryText,
                .strikethroughStyle: item.isDone ? NSUnderlineStyle.single.rawValue : 0
            ]
            btn.setAttributedTitle(NSAttributedString(string: "  \(item.title)", attributes: attrs), for: .normal)
            btn.tag = index
            btn.addTarget(self, action: #selector(didTapTodoRow(_:)), for: .touchUpInside)
            let lp = UILongPressGestureRecognizer(target: self, action: #selector(handleTodoLongPress(_:)))
            btn.addGestureRecognizer(lp)
            todoStack.addArrangedSubview(btn)
        }
    }

    @objc private func didTapTodoRow(_ sender: UIButton) {
        var items = DeskSettings.shared.todoItems
        guard sender.tag < items.count else { return }
        items[sender.tag].isDone.toggle()
        DeskSettings.shared.todoItems = items
        rebuildTodoRows()
    }

    @objc private func handleTodoLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let btn = gesture.view as? UIButton else { return }
        var items = DeskSettings.shared.todoItems
        guard btn.tag < items.count else { return }
        items.remove(at: btn.tag)
        DeskSettings.shared.todoItems = items
        rebuildTodoRows()
    }

    @objc private func didTapAddTodo() {
        guard let rootVC = window?.rootViewController else { return }
        let alert = UIAlertController(title: "添加待办事项", message: "长按已有条目可删除", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "例如：整理数学讲义" }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "添加", style: .default) { [weak self] _ in
            let text = (alert.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            var items = DeskSettings.shared.todoItems
            items.insert(DeskTodoItem(id: UUID().uuidString, title: text, isDone: false), at: 0)
            DeskSettings.shared.todoItems = items
            self?.rebuildTodoRows()
        })
        rootVC.present(alert, animated: true)
    }

    private func startUpdates() {
        updateMetrics()
        restartTimer()
    }

    private func restartTimer() {
        timer?.invalidate()
        let interval: TimeInterval = DeskSettings.shared.showClockSeconds ? 1.0 : 5.0
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.updateMetrics()
        }
    }

    func updateMetrics() {
        let now = Date()
        timeLabel.text = DeskSettings.shared.showClockSeconds ? timeSecFmt.string(from: now) : timeFmt.string(from: now)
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
