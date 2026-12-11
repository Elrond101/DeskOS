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

        // System Menu ( DeskOS)
        let deskMenuBtn = makeMenuButton(title: " DeskOS", isBold: true)
        deskMenuBtn.showsMenuAsPrimaryAction = true
        deskMenuBtn.menu = UIMenu(title: "DeskOS 1.0", children: [
            UIAction(title: "系统设置…", image: UIImage(systemName: "gearshape")) { [weak self] _ in
                self?.delegate?.menuBarDidRequestSettings()
            },
            UIAction(title: "立即释放内存缓存", image: UIImage(systemName: "bolt.circle")) { [weak self] _ in
                self?.delegate?.menuBarDidRequestPurgeMemory()
            },
            UIAction(title: "返回原版 iPad 桌面", image: UIImage(systemName: "arrow.uturn.backward.circle"), attributes: .destructive) { [weak self] _ in
                self?.delegate?.menuBarDidRequestExitToSpringBoard()
            }
        ])

        // File Menu
        let fileMenuBtn = makeMenuButton(title: "文件", isBold: false)
        fileMenuBtn.showsMenuAsPrimaryAction = true
        fileMenuBtn.menu = UIMenu(title: "桌面文件操作", children: [
            UIAction(title: "新建文件夹", image: UIImage(systemName: "folder.badge.plus")) { [weak self] _ in
                self?.delegate?.menuBarDidRequestNewFolder()
            },
            UIAction(title: "新建手写 PDF 笔记本", image: UIImage(systemName: "pencil.and.outline")) { [weak self] _ in
                self?.delegate?.menuBarDidRequestNewPDFNotebook()
            },
            UIAction(title: "新建 Markdown 笔记", image: UIImage(systemName: "doc.text")) { [weak self] _ in
                self?.delegate?.menuBarDidRequestNewNote()
            },
            UIAction(title: "从「文件」导入任意格式…", image: UIImage(systemName: "square.and.arrow.down")) { [weak self] _ in
                self?.delegate?.menuBarDidRequestImportFile()
            }
        ])

        // View Menu
        let viewMenuBtn = makeMenuButton(title: "视图", isBold: false)
        viewMenuBtn.showsMenuAsPrimaryAction = true
        viewMenuBtn.menu = UIMenu(title: "桌面个性化", children: [
            UIAction(title: "自定义桌面与任务栏应用…", image: UIImage(systemName: "square.grid.2x2")) { [weak self] _ in
                self?.delegate?.menuBarDidRequestCustomizeApps()
            },
            UIAction(title: "切换壁纸与外观…", image: UIImage(systemName: "photo.on.rectangle")) { [weak self] _ in
                self?.delegate?.menuBarDidRequestChangeWallpaper()
            },
            UIAction(title: "自定义小组件与默认打开方式…", image: UIImage(systemName: "slider.horizontal.3")) { [weak self] _ in
                self?.delegate?.menuBarDidRequestSettings()
            }
        ])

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

    @objc private func didTapSpotlight() {
        delegate?.menuBarDidRequestSpotlight()
    }

    @objc private func didTapMinimizedSwitcher() {
        delegate?.menuBarDidRequestMinimizedSwitcher()
    }
}
