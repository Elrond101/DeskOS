//
//  DesktopViewController.swift
//  DeskOS
//
//  Main macOS-inspired landscape desktop for iPad Air 2 (iOS 15.8).
//  Supports desktop folder creation, arbitrary file import, drag-and-drop into folders,
//  modular desktop widgets, macOS Menu Bar, Dock, Finder, Launchpad, and Spotlight.
//

import UIKit
import UniformTypeIdentifiers

final class DesktopViewController: UIViewController,
                                   UICollectionViewDataSource,
                                   UICollectionViewDelegateFlowLayout,
                                   UICollectionViewDragDelegate,
                                   UICollectionViewDropDelegate,
                                   UIDocumentPickerDelegate,
                                   DesktopMenuBarDelegate,
                                   DesktopDockDelegate {

    private let wallpaperGradient = CAGradientLayer()
    private let wallpaperImageView = UIImageView()
    private let menuBar = DesktopMenuBarView()
    private let widgetsColumn = DesktopWidgetsColumnView()
    private let dockView = DesktopDockView()
    private let desktopCollectionView: UICollectionView

    private var desktopItems: [DeskFileItem] = []

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumInteritemSpacing = 12
        layout.minimumLineSpacing = 14
        layout.sectionInset = UIEdgeInsets(top: 18, left: 22, bottom: 20, right: 16)
        self.desktopCollectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var prefersStatusBarHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { [.bottom, .top] }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupWallpaper()
        setupLayout()
        applySettings()
        reloadDesktop()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reloadDesktop),
            name: .deskFileSystemDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applySettings),
            name: .deskSettingsDidChange,
            object: nil
        )
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        wallpaperGradient.frame = view.bounds
    }

    private func setupWallpaper() {
        wallpaperGradient.startPoint = CGPoint(x: 0.0, y: 0.0)
        wallpaperGradient.endPoint = CGPoint(x: 1.0, y: 1.0)
        view.layer.insertSublayer(wallpaperGradient, at: 0)

        wallpaperImageView.contentMode = .scaleAspectFill
        wallpaperImageView.clipsToBounds = true
        wallpaperImageView.isHidden = true
        wallpaperImageView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(wallpaperImageView)

        NSLayoutConstraint.activate([
            wallpaperImageView.topAnchor.constraint(equalTo: view.topAnchor),
            wallpaperImageView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            wallpaperImageView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            wallpaperImageView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func setupLayout() {
        menuBar.delegate = self
        menuBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(menuBar)

        desktopCollectionView.backgroundColor = .clear
        desktopCollectionView.alwaysBounceVertical = true
        desktopCollectionView.dataSource = self
        desktopCollectionView.delegate = self
        desktopCollectionView.dragDelegate = self
        desktopCollectionView.dropDelegate = self
        desktopCollectionView.dragInteractionEnabled = true
        desktopCollectionView.register(DesktopIconCell.self, forCellWithReuseIdentifier: DesktopIconCell.reuseID)
        desktopCollectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(desktopCollectionView)

        // Long press empty desktop canvas to open macOS-style desktop menu
        let canvasLongPress = UILongPressGestureRecognizer(target: self, action: #selector(handleDesktopLongPress(_:)))
        desktopCollectionView.addGestureRecognizer(canvasLongPress)

        widgetsColumn.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(widgetsColumn)

        dockView.delegate = self
        dockView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(dockView)

        NSLayoutConstraint.activate([
            menuBar.topAnchor.constraint(equalTo: view.topAnchor),
            menuBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            menuBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            menuBar.heightAnchor.constraint(equalToConstant: DeskTheme.menuBarHeight),

            widgetsColumn.topAnchor.constraint(equalTo: menuBar.bottomAnchor, constant: 20),
            widgetsColumn.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -22),
            widgetsColumn.widthAnchor.constraint(equalToConstant: 248),

            desktopCollectionView.topAnchor.constraint(equalTo: menuBar.bottomAnchor),
            desktopCollectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            desktopCollectionView.trailingAnchor.constraint(equalTo: widgetsColumn.leadingAnchor, constant: -12),
            desktopCollectionView.bottomAnchor.constraint(equalTo: dockView.topAnchor, constant: -10),

            dockView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            dockView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -DeskTheme.dockBottomMargin),
            dockView.heightAnchor.constraint(equalToConstant: DeskTheme.dockHeight)
        ])
    }

    @objc func applySettings() {
        let preset = DeskSettings.shared.wallpaperPreset
        if preset == .custom,
           let img = UIImage(contentsOfFile: DeskFileManager.shared.customWallpaperURL.path) {
            wallpaperImageView.image = img
            wallpaperImageView.isHidden = false
        } else {
            wallpaperImageView.isHidden = true
            wallpaperImageView.image = nil
            wallpaperGradient.colors = preset.gradientColors
        }

        widgetsColumn.reloadVisibility()
        dockView.rebuildItems()
        desktopCollectionView.collectionViewLayout.invalidateLayout()
        desktopCollectionView.reloadData()
    }

    @objc func reloadDesktop() {
        desktopItems = DeskFileManager.shared.items(in: DeskFileManager.shared.desktopURL)
        desktopCollectionView.reloadData()
        dockView.rebuildItems()
        menuBar.updateStatus()
    }

    // MARK: - Empty Desktop Long-Press Menu
    @objc private func handleDesktopLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        let pt = gesture.location(in: desktopCollectionView)
        if desktopCollectionView.indexPathForItem(at: pt) != nil {
            return // Handled by UIContextMenuInteraction on the cell
        }
        let sheet = UIAlertController(title: "桌面快捷操作", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "新建文件夹", style: .default) { [weak self] _ in self?.menuBarDidRequestNewFolder() })
        sheet.addAction(UIAlertAction(title: "新建手写 PDF 笔记本", style: .default) { [weak self] _ in self?.menuBarDidRequestNewPDFNotebook() })
        sheet.addAction(UIAlertAction(title: "新建 Markdown 笔记", style: .default) { [weak self] _ in self?.menuBarDidRequestNewNote() })
        sheet.addAction(UIAlertAction(title: "从「文件」导入任意格式…", style: .default) { [weak self] _ in self?.menuBarDidRequestImportFile() })
        sheet.addAction(UIAlertAction(title: "个性化与系统设置…", style: .default) { [weak self] _ in self?.menuBarDidRequestSettings() })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))

        if let pop = sheet.popoverPresentationController {
            pop.sourceView = desktopCollectionView
            pop.sourceRect = CGRect(origin: pt, size: CGSize(width: 1, height: 1))
        }
        present(sheet, animated: true)
    }

    // MARK: - CollectionView DataSource & Delegate
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        desktopItems.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: DesktopIconCell.reuseID, for: indexPath) as! DesktopIconCell
        let density = DeskSettings.shared.iconDensity
        cell.configure(with: desktopItems[indexPath.item], iconSize: density.iconDimension)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        DeskSettings.shared.iconDensity.cellSize
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let item = desktopItems[indexPath.item]
        let cell = collectionView.cellForItem(at: indexPath)
        DocumentRouter.shared.open(item: item, from: self, sourceView: cell)
    }

    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        let item = desktopItems[indexPath.item]
        let cell = collectionView.cellForItem(at: indexPath)
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self = self else { return nil }
            var actions: [UIMenuElement] = []

            actions.append(UIAction(title: "打开", image: UIImage(systemName: "arrow.up.right.square")) { _ in
                DocumentRouter.shared.open(item: item, from: self, sourceView: cell)
            })

            if !item.isDirectory && item.kind != .appShortcut {
                actions.append(UIAction(title: "用第三方 App 打开…", image: UIImage(systemName: "arrow.up.forward.app")) { _ in
                    DocumentRouter.shared.open(item: item, from: self, overrideMode: .externalShare, sourceView: cell)
                })
                actions.append(UIAction(title: "用 QuickLook 预览", image: UIImage(systemName: "eye")) { _ in
                    DocumentRouter.shared.open(item: item, from: self, overrideMode: .quickLook, sourceView: cell)
                })
            }

            let folders = self.desktopItems.filter { $0.isDirectory && $0.url != item.url }
            if !folders.isEmpty {
                let moveActions = folders.map { folder in
                    UIAction(title: folder.displayName, image: UIImage(systemName: "folder")) { _ in
                        _ = DeskFileManager.shared.moveItem(at: item.url, toDirectory: folder.url)
                    }
                }
                actions.append(UIMenu(title: "移动到文件夹", image: UIImage(systemName: "folder.badge.plus"), children: moveActions))
            }

            actions.append(UIAction(title: "重命名", image: UIImage(systemName: "pencil")) { _ in
                self.promptRename(item: item)
            })
            actions.append(UIAction(title: "创建副本", image: UIImage(systemName: "doc.on.doc")) { _ in
                _ = DeskFileManager.shared.duplicateItem(at: item.url)
            })
            actions.append(UIAction(title: "移到废纸篓", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                _ = DeskFileManager.shared.moveToTrash(at: item.url)
            })

            return UIMenu(title: item.displayName, children: actions)
        }
    }

    private func promptRename(item: DeskFileItem) {
        let alert = UIAlertController(title: "重命名", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.text = item.name }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in
            if let text = alert.textFields?.first?.text {
                _ = DeskFileManager.shared.renameItem(at: item.url, to: text)
            }
        })
        present(alert, animated: true)
    }

    // MARK: - Drag & Drop Files directly into Desktop Folders
    func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
        let item = desktopItems[indexPath.item]
        let provider = NSItemProvider(object: item.url.path as NSString)
        let dragItem = UIDragItem(itemProvider: provider)
        dragItem.localObject = item
        return [dragItem]
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: UIDropSession, withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
        // Clear previous drop highlights
        for visibleCell in collectionView.visibleCells {
            (visibleCell as? DesktopIconCell)?.setDropTargetHighlighted(false)
        }
        if let dest = destinationIndexPath, dest.item < desktopItems.count, desktopItems[dest.item].isDirectory {
            (collectionView.cellForItem(at: dest) as? DesktopIconCell)?.setDropTargetHighlighted(true)
            return UICollectionViewDropProposal(operation: .move, intent: .insertIntoDestinationIndexPath)
        }
        return UICollectionViewDropProposal(operation: .cancel)
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidExit session: UIDropSession) {
        for visibleCell in collectionView.visibleCells {
            (visibleCell as? DesktopIconCell)?.setDropTargetHighlighted(false)
        }
    }

    func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: UICollectionViewDropCoordinator) {
        for visibleCell in collectionView.visibleCells {
            (visibleCell as? DesktopIconCell)?.setDropTargetHighlighted(false)
        }
        guard let dest = coordinator.destinationIndexPath, dest.item < desktopItems.count else { return }
        let targetFolder = desktopItems[dest.item]
        guard targetFolder.isDirectory else { return }

        for dropItem in coordinator.items {
            if let dragged = dropItem.dragItem.localObject as? DeskFileItem, dragged.url != targetFolder.url {
                _ = DeskFileManager.shared.moveItem(at: dragged.url, toDirectory: targetFolder.url)
            }
        }
    }

    // MARK: - Document Picker (Import Any File Format as Copy)
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        for url in urls {
            _ = DeskFileManager.shared.importExternalFile(from: url, into: DeskFileManager.shared.desktopURL)
        }
        reloadDesktop()
    }

    // MARK: - DesktopMenuBarDelegate
    func menuBarDidRequestNewFolder() {
        let alert = UIAlertController(title: "在桌面新建文件夹", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "文件夹名称" }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "创建", style: .default) { _ in
            let name = alert.textFields?.first?.text ?? "新建文件夹"
            _ = DeskFileManager.shared.createFolder(named: name, in: DeskFileManager.shared.desktopURL)
        })
        present(alert, animated: true)
    }

    func menuBarDidRequestNewNote() {
        let alert = UIAlertController(title: "新建 Markdown 笔记", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "笔记标题" }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "创建", style: .default) { [weak self] _ in
            let name = alert.textFields?.first?.text ?? "未命名笔记"
            if let url = DeskFileManager.shared.createNote(named: name, in: DeskFileManager.shared.desktopURL) {
                let editor = QuickNoteEditorViewController(fileURL: url)
                editor.modalPresentationStyle = .formSheet
                self?.present(editor, animated: true)
            }
        })
        present(alert, animated: true)
    }

    func menuBarDidRequestNewPDFNotebook() {
        let alert = UIAlertController(title: "新建手写 PDF 笔记本", message: "将创建 5 页带横线的 A4 笔记本，支持 Apple Pencil / 手指批注", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "笔记本名称" }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "创建并打开", style: .default) { [weak self] _ in
            let name = alert.textFields?.first?.text ?? "手写笔记本"
            if let url = DeskFileManager.shared.createBlankPDFNotebook(named: name, pageCount: 5, ruled: true, in: DeskFileManager.shared.desktopURL) {
                let reader = PDFNoteReaderViewController(fileURL: url)
                reader.modalPresentationStyle = .fullScreen
                self?.present(reader, animated: true)
            }
        })
        present(alert, animated: true)
    }

    func menuBarDidRequestImportFile() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = self
        present(picker, animated: true)
    }

    func menuBarDidRequestSpotlight() {
        let spot = SpotlightSearchViewController()
        spot.modalPresentationStyle = .overFullScreen
        spot.modalTransitionStyle = .crossDissolve
        spot.onSelectFile = { [weak self] item in
            guard let self = self else { return }
            DocumentRouter.shared.open(item: item, from: self)
        }
        present(spot, animated: true)
    }

    func menuBarDidRequestSettings() {
        let nav = UINavigationController(rootViewController: SettingsViewController())
        nav.modalPresentationStyle = .formSheet
        nav.preferredContentSize = CGSize(width: 680, height: 560)
        present(nav, animated: true)
    }

    func menuBarDidRequestPurgeMemory() {
        DeskMemoryOptimizer.shared.purgeCaches()
        menuBar.updateStatus()
        widgetsColumn.updateMetrics()
    }

    func menuBarDidRequestExitToSpringBoard() {
        PrivateAppBridge.exitToStockSpringBoard()
    }

    func menuBarDidRequestChangeWallpaper() {
        menuBarDidRequestSettings()
    }

    // MARK: - DesktopDockDelegate
    func dockDidTapFinder() {
        let finder = FinderWindowViewController(directoryURL: DeskFileManager.shared.desktopURL)
        finder.modalPresentationStyle = .overFullScreen
        finder.modalTransitionStyle = .crossDissolve
        present(finder, animated: true)
    }

    func dockDidTapLaunchpad() {
        let lp = LaunchpadViewController()
        lp.modalPresentationStyle = .overFullScreen
        lp.modalTransitionStyle = .crossDissolve
        present(lp, animated: true)
    }

    func dockDidTapQuickNote() {
        menuBarDidRequestNewPDFNotebook()
    }

    func dockDidTapSettings() {
        menuBarDidRequestSettings()
    }

    func dockDidTapTrash() {
        let finder = FinderWindowViewController(directoryURL: DeskFileManager.shared.trashURL)
        finder.modalPresentationStyle = .overFullScreen
        finder.modalTransitionStyle = .crossDissolve
        present(finder, animated: true)
    }

    func dockDidRequestEmptyTrash() {
        let alert = UIAlertController(title: "清空废纸篓", message: "将永久删除废纸篓中的所有文件，无法恢复。", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "清空", style: .destructive) { _ in
            DeskFileManager.shared.emptyTrash()
        })
        present(alert, animated: true)
    }

    func dockDidTapApp(bundleID: String) {
        _ = PrivateAppBridge.launchApplication(withBundleID: bundleID)
    }
}
