//
//  AppCustomizationViewController.swift
//  DeskOS
//
//  Directly browse ALL installed iPad apps (grouped into User Apps & System Apps)
//  and toggle which apps appear on the Desktop or in the bottom Dock.
//

import UIKit

final class AppCustomizationViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {

    enum Mode: Int {
        case desktop = 0
        case dock = 1
    }

    private var mode: Mode
    private let segmented = UISegmentedControl(items: ["桌面显示的应用", "底部任务栏 (Dock)"])
    private let searchBar = UISearchBar()
    private let statusLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)

    private var allApps: [DeskInstalledApp] = []
    private var userApps: [DeskInstalledApp] = []
    private var systemApps: [DeskInstalledApp] = []
    private var desktopBundleIDs = Set<String>()
    private var dockBundleIDs: [String] = []

    init(initialMode: Mode = .desktop) {
        self.mode = initialMode
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "浏览并自定义桌面 / 任务栏应用"
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = DeskTheme.windowBodyBackground
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "诊断", style: .plain, target: self, action: #selector(didTapDiagnostics))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "完成", style: .done, target: self, action: #selector(didTapDone))

        setupUI()
        PrivateAppBridge.registerAppListReadyObserver { [weak self] in
            self?.loadApps()
        }
        PrivateAppBridge.requestSpringBoardAppListRefresh()
        loadApps()
    }

    private func setupUI() {
        segmented.selectedSegmentIndex = mode.rawValue
        segmented.addTarget(self, action: #selector(modeChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        searchBar.placeholder = "按名称筛选（留空直接浏览全部应用）"
        searchBar.searchBarStyle = .minimal
        searchBar.barStyle = .black
        searchBar.delegate = self
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchBar)

        statusLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        statusLabel.textColor = DeskTheme.secondaryText
        statusLabel.textAlignment = .center
        statusLabel.text = "正在读取已安装应用…"
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)

        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 56
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),

            searchBar.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 6),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),

            statusLabel.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 2),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 6),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func loadApps() {
        desktopBundleIDs = DeskFileManager.shared.desktopAppShortcutBundleIDs()
        dockBundleIDs = DeskSettings.shared.pinnedDockBundleIDs

        DispatchQueue.global(qos: .userInitiated).async {
            let apps = PrivateAppBridge.installedApplications()
            DispatchQueue.main.async {
                self.allApps = apps
                self.applyFilter(query: self.searchBar.text ?? "")
            }
        }
    }

    private func applyFilter(query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matched: [DeskInstalledApp]
        if q.isEmpty {
            matched = allApps
        } else {
            matched = allApps.filter {
                $0.displayName.lowercased().contains(q) || $0.bundleIdentifier.lowercased().contains(q)
            }
        }
        userApps = matched.filter { !$0.isSystemApp }
        systemApps = matched.filter { $0.isSystemApp }

        if allApps.isEmpty {
            statusLabel.text = "未读取到应用列表（请确认通过 TrollStore 安装以获得无沙盒权限）"
        } else {
            statusLabel.text = "共 \(matched.count) 个应用 · 第三方 \(userApps.count) 个 · 系统 \(systemApps.count) 个"
        }
        tableView.reloadData()
    }

    @objc private func didTapDone() {
        dismiss(animated: true)
    }

    @objc private func didTapDiagnostics() {
        let report = PrivateAppBridge.diagnosticAppDiscoveryReport()
        let alert = UIAlertController(title: "应用扫描诊断日志", message: report, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "复制日志", style: .default) { _ in
            UIPasteboard.general.string = report
        })
        alert.addAction(UIAlertAction(title: "关闭", style: .cancel))
        present(alert, animated: true)
    }

    @objc private func modeChanged() {
        mode = Mode(rawValue: segmented.selectedSegmentIndex) ?? .desktop
        tableView.reloadData()
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        applyFilter(query: searchText)
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }

    // MARK: - TableView
    func numberOfSections(in tableView: UITableView) -> Int {
        2
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section == 0 ? "第三方已安装应用 (\(userApps.count))" : "iPad 系统自带应用 (\(systemApps.count))"
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == 0 ? userApps.count : systemApps.count
    }

    private func appAt(_ indexPath: IndexPath) -> DeskInstalledApp {
        indexPath.section == 0 ? userApps[indexPath.row] : systemApps[indexPath.row]
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.backgroundColor = UIColor(red: 0.16, green: 0.18, blue: 0.23, alpha: 1.0)
        cell.selectionStyle = .default

        let app = appAt(indexPath)
        cell.textLabel?.text = app.displayName
        cell.textLabel?.textColor = DeskTheme.primaryText
        cell.textLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        cell.detailTextLabel?.text = app.bundleIdentifier
        cell.detailTextLabel?.textColor = DeskTheme.secondaryText

        if let rawIcon = PrivateAppBridge.icon(forBundleID: app.bundleIdentifier) {
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 38, height: 38))
            cell.imageView?.image = renderer.image { _ in
                UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 38, height: 38), cornerRadius: 9).addClip()
                rawIcon.draw(in: CGRect(x: 0, y: 0, width: 38, height: 38))
            }
        }

        let isEnabled = (mode == .desktop)
            ? desktopBundleIDs.contains(app.bundleIdentifier)
            : dockBundleIDs.contains(app.bundleIdentifier)

        cell.accessoryType = isEnabled ? .checkmark : .none
        cell.tintColor = DeskTheme.accentColor
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let app = appAt(indexPath)

        if mode == .desktop {
            if desktopBundleIDs.contains(app.bundleIdentifier) {
                DeskFileManager.shared.removeAppShortcut(bundleID: app.bundleIdentifier, in: DeskFileManager.shared.desktopURL)
                desktopBundleIDs.remove(app.bundleIdentifier)
            } else {
                _ = DeskFileManager.shared.createAppShortcut(
                    bundleID: app.bundleIdentifier,
                    displayName: app.displayName,
                    in: DeskFileManager.shared.desktopURL
                )
                desktopBundleIDs.insert(app.bundleIdentifier)
            }
        } else {
            var list = DeskSettings.shared.pinnedDockBundleIDs
            if list.contains(app.bundleIdentifier) {
                list.removeAll { $0 == app.bundleIdentifier }
            } else {
                list.append(app.bundleIdentifier)
            }
            dockBundleIDs = list
            DeskSettings.shared.pinnedDockBundleIDs = list
        }
        tableView.reloadRows(at: [indexPath], with: .none)
    }
}
