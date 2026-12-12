//
//  DesktopMenuBarView.swift
//  DeskOS
//

import UIKit

protocol DesktopMenuBarDelegate: AnyObject {
    func menuBarDidRequestNewFolder()
    func menuBarDidRequestNewNote()
    func menuBarDidRequestNewPDFNotebook()
    func menuBarDidRequestImportFile()
    func menuBarDidRequestSpotlight()
    func menuBarDidRequestSettings()
    func menuBarDidRequestPurgeMemory()
    func menuBarDidRequestExitToSpringBoard()
    func menuBarDidRequestChangeWallpaper()
    func menuBarDidRequestCustomizeApps()
    func menuBarDidRequestMinimizedSwitcher()
}

final class DesktopMenuBarView: UIView {
    weak var delegate: DesktopMenuBarDelegate?

    private let leftStack = UIStackView()
    private let rightStack = UIStackView()
    private let minimizedButton = UIButton(type: .system)
    private let ramLabel = UILabel()
    private let batteryLabel = UILabel()
    private let clockLabel = UILabel()
    private var timer: Timer?

    private let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "M月d日 EEE HH:mm"
        return df
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
        startClock()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        timer?.invalidate()
    }

    private func setupUI() {
        backgroundColor = DeskTheme.menuBarBackground

        let bottomLine = UIView()
        bottomLine.backgroundColor = DeskTheme.hairlineBorder
        bottomLine.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bottomLine)

        leftStack.axis = .horizontal
        leftStack.spacing = 14
        leftStack.alignment = .center
        leftStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(leftStack)

        rightStack.axis = .horizontal
        rightStack.spacing = 14
        rightStack.alignment = .center
        rightStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rightStack)

        // System Menu ( DeskOS) — custom dark macOS dropdown
        let deskMenuBtn = makeMenuButton(title: " DeskOS", isBold: true)
        deskMenuBtn.addTarget(self, action: #selector(didTapDeskMenu(_:)), for: .touchUpInside)

        // File Menu — custom dark macOS dropdown
        let fileMenuBtn = makeMenuButton(title: "文件", isBold: false)
        fileMenuBtn.addTarget(self, action: #selector(didTapFileMenu(_:)), for: .touchUpInside)

        // View Menu — custom dark macOS dropdown
        let viewMenuBtn = makeMenuButton(title: "视图", isBold: false)
        viewMenuBtn.addTarget(self, action: #selector(didTapViewMenu(_:)), for: .touchUpInside)

        leftStack.addArrangedSubview(deskMenuBtn)
        leftStack.addArrangedSubview(fileMenuBtn)
        leftStack.addArrangedSubview(viewMenuBtn)

        // Right Status Items
        minimizedButton.setTitle("窗口", for: .normal)
        minimizedButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        minimizedButton.setTitleColor(DeskTheme.accentColor, for: .normal)
        minimizedButton.addTarget(self, action: #selector(didTapMinimizedSwitcher), for: .touchUpInside)

        let searchBtn = UIButton(type: .system)
        let searchImg = UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
        searchBtn.setImage(searchImg, for: .normal)
        searchBtn.tintColor = DeskTheme.primaryText
        searchBtn.addTarget(self, action: #selector(didTapSpotlight), for: .touchUpInside)

        ramLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        ramLabel.textColor = UIColor(white: 0.80, alpha: 1)

        batteryLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        batteryLabel.textColor = DeskTheme.primaryText

        clockLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        clockLabel.textColor = DeskTheme.primaryText

        rightStack.addArrangedSubview(minimizedButton)
        rightStack.addArrangedSubview(searchBtn)
        rightStack.addArrangedSubview(ramLabel)
        rightStack.addArrangedSubview(batteryLabel)
        rightStack.addArrangedSubview(clockLabel)

        NSLayoutConstraint.activate([
            leftStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            leftStack.centerYAnchor.constraint(equalTo: centerYAnchor),

            rightStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            rightStack.centerYAnchor.constraint(equalTo: centerYAnchor),

            bottomLine.leadingAnchor.constraint(equalTo: leadingAnchor),
            bottomLine.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottomLine.bottomAnchor.constraint(equalTo: bottomAnchor),
            bottomLine.heightAnchor.constraint(equalToConstant: 0.5)
        ])

        UIDevice.current.isBatteryMonitoringEnabled = true
        updateStatus()
    }

    private func makeMenuButton(title: String, isBold: Bool) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.setTitleColor(DeskTheme.primaryText, for: .normal)
        btn.titleLabel?.font = .systemFont(ofSize: 13, weight: isBold ? .bold : .medium)
        return btn
    }

    private func startClock() {
        timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.updateStatus()
        }
    }

    func updateStatus() {
        clockLabel.text = dateFormatter.string(from: Date())
        let level = UIDevice.current.batteryLevel
        if level >= 0 {
            let pct = Int(round(level * 100))
            let charging = UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full
            batteryLabel.text = charging ? "⚡\(pct)%" : "\(pct)%"
        } else {
            batteryLabel.text = "100%"
        }
        let mem = DeskMemoryOptimizer.shared.processMemoryMB()
        ramLabel.text = String(format: "RAM %.0fMB", mem)
        let minCount = DeskWindowManager.shared.minimizedEntries.count
        minimizedButton.setTitle(minCount > 0 ? "多任务(\(minCount))" : "多任务", for: .normal)
    }

    @objc private func didTapDeskMenu(_ sender: UIButton) {
        DeskDarkMenuView.show(title: "DeskOS", options: [
            DeskMenuOption(title: "系统设置…", symbol: "gearshape") { [weak self] in
                self?.delegate?.menuBarDidRequestSettings()
            },
            DeskMenuOption(title: "立即释放内存缓存", symbol: "bolt.circle", isSeparatorAfter: true) { [weak self] in
                self?.delegate?.menuBarDidRequestPurgeMemory()
            },
            DeskMenuOption(title: "返回原版 iPad 桌面", symbol: "arrow.uturn.backward.circle", isDestructive: true) { [weak self] in
                self?.delegate?.menuBarDidRequestExitToSpringBoard()
            }
        ], from: sender)
    }

    @objc private func didTapFileMenu(_ sender: UIButton) {
        DeskDarkMenuView.show(title: "桌面文件", options: [
            DeskMenuOption(title: "新建文件夹", symbol: "folder.badge.plus") { [weak self] in
                self?.delegate?.menuBarDidRequestNewFolder()
            },
            DeskMenuOption(title: "新建手写 PDF 笔记本", symbol: "pencil.and.outline") { [weak self] in
                self?.delegate?.menuBarDidRequestNewPDFNotebook()
            },
            DeskMenuOption(title: "新建 Markdown 笔记", symbol: "doc.text", isSeparatorAfter: true) { [weak self] in
                self?.delegate?.menuBarDidRequestNewNote()
            },
            DeskMenuOption(title: "导入任意格式文件…", symbol: "square.and.arrow.down") { [weak self] in
                self?.delegate?.menuBarDidRequestImportFile()
            }
        ], from: sender)
    }

    @objc private func didTapViewMenu(_ sender: UIButton) {
        DeskDarkMenuView.show(title: "桌面视图", options: [
            DeskMenuOption(title: "自定义桌面与任务栏应用…", symbol: "square.grid.2x2") { [weak self] in
                self?.delegate?.menuBarDidRequestCustomizeApps()
            },
            DeskMenuOption(title: "切换壁纸与外观…", symbol: "photo.on.rectangle") { [weak self] in
                self?.delegate?.menuBarDidRequestChangeWallpaper()
            },
            DeskMenuOption(title: "小组件与默认打开方式…", symbol: "slider.horizontal.3") { [weak self] in
                self?.delegate?.menuBarDidRequestSettings()
            }
        ], from: sender)
    }

    @objc private func didTapSpotlight() {
        delegate?.menuBarDidRequestSpotlight()
    }

    @objc private func didTapMinimizedSwitcher() {
        delegate?.menuBarDidRequestMinimizedSwitcher()
    }
}
