//
//  DesktopWidgetsColumnView.swift
//  DeskOS
//
//  Modular macOS-style desktop widgets (Clock, RAM Optimizer, Scratchpad).
//  Each widget can be individually enabled or disabled in Settings.
//

import UIKit

final class DesktopWidgetsColumnView: UIStackView, UITextViewDelegate {

    private let clockCard = UIView()
    private let timeLabel = UILabel()
    private let dateLabel = UILabel()

    private let sysCard = UIView()
    private let sysStatsLabel = UILabel()
    private let sysProgress = UIProgressView(progressViewStyle: .default)

    private let scratchCard = UIView()
    private let scratchTextView = UITextView()

    private var timer: Timer?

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
        axis = .vertical
        spacing = 14
        alignment = .fill
        setupClockWidget()
        setupSystemWidget()
        setupScratchpadWidget()
        reloadVisibility()
        startUpdates()
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    func reloadVisibility() {
        let s = DeskSettings.shared
        clockCard.isHidden = !s.showClockWidget
        sysCard.isHidden = !s.showSystemMonitorWidget
        scratchCard.isHidden = !s.showScratchpadWidget

        DeskTheme.styleGlassSurface(clockCard, cornerRadius: 18)
        DeskTheme.styleGlassSurface(sysCard, cornerRadius: 18)
        DeskTheme.styleGlassSurface(scratchCard, cornerRadius: 18)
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
            dateLabel.leadingAnchor.constraint(equalTo: clockCard.leadingAnchor, constant: 18),
            dateLabel.bottomAnchor.constraint(equalTo: clockCard.bottomAnchor, constant: -14)
        ])
        addArrangedSubview(clockCard)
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
            sysProgress.heightAnchor.constraint(equalToConstant: 5),
            sysProgress.bottomAnchor.constraint(equalTo: sysCard.bottomAnchor, constant: -14)
        ])
        addArrangedSubview(sysCard)
    }

    private func setupScratchpadWidget() {
        DeskTheme.styleGlassSurface(scratchCard, cornerRadius: 18)
        let header = UILabel()
        header.text = "桌面便签"
        header.font = .systemFont(ofSize: 12.5, weight: .semibold)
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

            scratchTextView.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 8),
            scratchTextView.leadingAnchor.constraint(equalTo: scratchCard.leadingAnchor, constant: 16),
            scratchTextView.trailingAnchor.constraint(equalTo: scratchCard.trailingAnchor, constant: -16),
            scratchTextView.heightAnchor.constraint(equalToConstant: 120),
            scratchTextView.bottomAnchor.constraint(equalTo: scratchCard.bottomAnchor, constant: -12)
        ])
        addArrangedSubview(scratchCard)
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
