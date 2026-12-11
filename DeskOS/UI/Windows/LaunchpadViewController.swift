//
//  LaunchpadViewController.swift
//  DeskOS
//
//  macOS Launchpad listing all installed iPad apps via LSApplicationWorkspace.
//  Tap to launch; long-press to pin to Desktop or Dock.
//

import UIKit

final class LaunchpadViewController: UIViewController,
                                     UICollectionViewDataSource,
                                     UICollectionViewDelegateFlowLayout,
                                     UISearchBarDelegate {

    private var allApps: [DeskInstalledApp] = []
    private var filteredApps: [DeskInstalledApp] = []

    private let searchBar = UISearchBar()
    private let collectionView: UICollectionView

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 22
        layout.minimumLineSpacing = 22
        layout.sectionInset = UIEdgeInsets(top: 24, left: 48, bottom: 40, right: 48)
        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.07, green: 0.09, blue: 0.13, alpha: 0.94)
        setupUI()
        PrivateAppBridge.registerAppListReadyObserver { [weak self] in
            self?.loadApps()
        }
        PrivateAppBridge.requestSpringBoardAppListRefresh()
        loadApps()
    }

    private func setupUI() {
        let closeBtn = UIButton(type: .system)
        closeBtn.setTitle("返回桌面", for: .normal)
        closeBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        closeBtn.setTitleColor(DeskTheme.accentColor, for: .normal)
        closeBtn.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)
        closeBtn.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(closeBtn)

        searchBar.placeholder = "搜索已安装的 iPad 应用…"
        searchBar.searchBarStyle = .minimal
        searchBar.barStyle = .black
        searchBar.delegate = self
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchBar)

        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(LaunchpadAppCell.self, forCellWithReuseIdentifier: LaunchpadAppCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            closeBtn.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
            closeBtn.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),

            searchBar.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            searchBar.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            searchBar.widthAnchor.constraint(equalToConstant: 360),

            collectionView.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 8),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func loadApps() {
        DispatchQueue.global(qos: .userInitiated).async {
            let apps = PrivateAppBridge.installedApplications()
            DispatchQueue.main.async {
                self.allApps = apps
                self.filteredApps = apps
                self.collectionView.reloadData()
            }
        }
    }

    @objc private func didTapClose() {
        dismiss(animated: true)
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
        collectionView.reloadData()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        filteredApps.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: LaunchpadAppCell.reuseID, for: indexPath) as! LaunchpadAppCell
        cell.configure(with: filteredApps[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        CGSize(width: 108, height: 110)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let app = filteredApps[indexPath.item]
        dismiss(animated: false) {
            _ = PrivateAppBridge.launchApplication(withBundleID: app.bundleIdentifier)
        }
    }

    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        let app = filteredApps[indexPath.item]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            let pinDesktop = UIAction(title: "发送快捷方式到桌面", image: UIImage(systemName: "plus.rectangle.on.folder")) { _ in
                _ = DeskFileManager.shared.createAppShortcut(
                    bundleID: app.bundleIdentifier,
                    displayName: app.displayName,
                    in: DeskFileManager.shared.desktopURL
                )
            }
            let pinDock = UIAction(title: "固定到 Dock 栏", image: UIImage(systemName: "dock.rectangle")) { _ in
                var list = DeskSettings.shared.pinnedDockBundleIDs
                if !list.contains(app.bundleIdentifier) {
                    list.append(app.bundleIdentifier)
                    DeskSettings.shared.pinnedDockBundleIDs = list
                }
            }
            return UIMenu(title: app.displayName, children: [pinDesktop, pinDock])
        }
    }
}

private final class LaunchpadAppCell: UICollectionViewCell {
    static let reuseID = "LaunchpadAppCell"

    private let iconView = UIImageView()
    private let nameLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        iconView.contentMode = .scaleAspectFit
        iconView.layer.cornerRadius = 14
        iconView.layer.cornerCurve = .continuous
        iconView.clipsToBounds = true
        iconView.translatesAutoresizingMaskIntoConstraints = false

        nameLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        nameLabel.textColor = DeskTheme.primaryText
        nameLabel.textAlignment = .center
        nameLabel.numberOfLines = 2
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(iconView)
        contentView.addSubview(nameLabel)

        NSLayoutConstraint.activate([
            iconView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            iconView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 60),
            iconView.heightAnchor.constraint(equalToConstant: 60),

            nameLabel.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 6),
            nameLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            nameLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with app: DeskInstalledApp) {
        nameLabel.text = app.displayName
        iconView.image = PrivateAppBridge.icon(forBundleID: app.bundleIdentifier)
    }
}
