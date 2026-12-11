//
//  AppCustomizationViewController.swift
//  DeskOS
//
//  Dedicated manager to toggle which installed iPad apps appear on the Desktop
//  and which apps are pinned to the bottom Dock.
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
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)

    private var allApps: [DeskInstalledApp] = []
    private var filteredApps: [DeskInstalledApp] = []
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
        title = "自定义桌面与任务栏应用"
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = DeskTheme.windowBodyBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "完成", style: .done, target: self, action: #selector(didTapDone))

        setupUI()
        loadApps()
    }

    private func setupUI() {
        segmented.selectedSegmentIndex = mode.rawValue
        segmented.addTarget(self, action: #selector(modeChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        searchBar.placeholder = "搜索已安装的应用…"
        searchBar.searchBarStyle = .minimal
        searchBar.barStyle = .black
        searchBar.delegate = self
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchBar)

        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),

            searchBar.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 8),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),

            tableView.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 4),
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
                self.filteredApps = apps
                self.tableView.reloadData()
            }
        }
    }

    @objc private func didTapDone() {
        dismiss(animated: true)
    }

    @objc private func modeChanged() {
        mode = Mode(rawValue: segmented.selectedSegmentIndex) ?? .desktop
        tableView.reloadData()
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty {
            filteredApps = allApps
        } else {
            filteredApps = allApps.filter {
                $0.displayName.lowercased().contains(q) || $0.bundleIdentifier.lowercased().contains(q)
            }
        }
        tableView.reloadData()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        filteredApps.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.backgroundColor = UIColor(red: 0.16, green: 0.18, blue: 0.23, alpha: 1.0)
        cell.selectionStyle = .none

        let app = filteredApps[indexPath.row]
        cell.textLabel?.text = app.displayName
        cell.textLabel?.textColor = DeskTheme.primaryText
        cell.detailTextLabel?.text = app.bundleIdentifier
        cell.detailTextLabel?.textColor = DeskTheme.secondaryText

        if let rawIcon = PrivateAppBridge.icon(forBundleID: app.bundleIdentifier) {
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 34, height: 34))
            cell.imageView?.image = renderer.image { _ in
                UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 34, height: 34), cornerRadius: 8).addClip()
                rawIcon.draw(in: CGRect(x: 0, y: 0, width: 34, height: 34))
            }
        }

        let sw = UISwitch()
        sw.tag = indexPath.row
        if mode == .desktop {
            sw.isOn = desktopBundleIDs.contains(app.bundleIdentifier)
        } else {
            sw.isOn = dockBundleIDs.contains(app.bundleIdentifier)
        }
        sw.addTarget(self, action: #selector(appSwitchChanged(_:)), for: .valueChanged)
        cell.accessoryView = sw
        return cell
    }

    @objc private func appSwitchChanged(_ sender: UISwitch) {
        let idx = sender.tag
        guard idx >= 0 && idx < filteredApps.count else { return }
        let app = filteredApps[idx]

        if mode == .desktop {
            if sender.isOn {
                _ = DeskFileManager.shared.createAppShortcut(
                    bundleID: app.bundleIdentifier,
                    displayName: app.displayName,
                    in: DeskFileManager.shared.desktopURL
                )
                desktopBundleIDs.insert(app.bundleIdentifier)
            } else {
                DeskFileManager.shared.removeAppShortcut(bundleID: app.bundleIdentifier, in: DeskFileManager.shared.desktopURL)
                desktopBundleIDs.remove(app.bundleIdentifier)
            }
        } else {
            var list = DeskSettings.shared.pinnedDockBundleIDs
            if sender.isOn {
                if !list.contains(app.bundleIdentifier) {
                    list.append(app.bundleIdentifier)
                }
            } else {
                list.removeAll { $0 == app.bundleIdentifier }
            }
            dockBundleIDs = list
            DeskSettings.shared.pinnedDockBundleIDs = list
        }
    }
}
