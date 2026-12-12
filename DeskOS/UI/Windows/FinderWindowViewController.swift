//
//  FinderWindowViewController.swift
//  DeskOS
//
//  macOS-style floating Finder window with Red/Yellow/Green controls (Close, Shrink & Drag, Maximize),
//  clear drag preview, half-open folder morph, and drag-file-onto-file merge into new folder.
//

import UIKit
import UniformTypeIdentifiers

final class FinderWindowViewController: DeskFloatingWindowViewController,
                                        UICollectionViewDataSource,
                                        UICollectionViewDelegateFlowLayout,
                                        UICollectionViewDragDelegate,
                                        UICollectionViewDropDelegate,
                                        UIDocumentPickerDelegate {

    private var currentDirectoryURL: URL
    private var directoryStack: [URL] = []
    private var items: [DeskFileItem] = []

    private let backButton = UIButton(type: .system)
    private let emptyTrashButton = UIButton(type: .system)
    private let collectionView: UICollectionView
    private let emptyHintLabel = UILabel()
    private let dragBlurOverlay = UIVisualEffectView(effect: UIBlurEffect(style: .dark))

    init(directoryURL: URL) {
        self.currentDirectoryURL = directoryURL
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 14
        layout.minimumLineSpacing = 16
        layout.sectionInset = UIEdgeInsets(top: 18, left: 20, bottom: 20, right: 20)
        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupFinderUI()
        reloadItems()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reloadItems),
            name: .deskFileSystemDidChange,
            object: nil
        )
    }

    private func setupFinderUI() {
        backButton.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        backButton.tintColor = DeskTheme.primaryText
        backButton.translatesAutoresizingMaskIntoConstraints = false
        backButton.addTarget(self, action: #selector(didTapBack), for: .touchUpInside)
        titleBar.addSubview(backButton)

        let addBtn = UIButton(type: .system)
        addBtn.setImage(UIImage(systemName: "plus.circle.fill"), for: .normal)
        addBtn.setTitle(" 新建/导入", for: .normal)
        addBtn.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        addBtn.tintColor = DeskTheme.accentColor
        addBtn.addTarget(self, action: #selector(didTapAddMenu(_:)), for: .touchUpInside)
        addBtn.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(addBtn)

        emptyTrashButton.setTitle("清空废纸篓", for: .normal)
        emptyTrashButton.titleLabel?.font = .systemFont(ofSize: 12.5, weight: .semibold)
        emptyTrashButton.setTitleColor(UIColor(red: 1.0, green: 0.42, blue: 0.40, alpha: 1), for: .normal)
        emptyTrashButton.addTarget(self, action: #selector(didTapEmptyTrash), for: .touchUpInside)
        emptyTrashButton.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(emptyTrashButton)

        dragBlurOverlay.alpha = 0
        dragBlurOverlay.isUserInteractionEnabled = false
        dragBlurOverlay.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(dragBlurOverlay)

        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.dragDelegate = self
        collectionView.dropDelegate = self
        collectionView.dragInteractionEnabled = true
        collectionView.register(DesktopIconCell.self, forCellWithReuseIdentifier: DesktopIconCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(collectionView)

        emptyHintLabel.text = "此文件夹为空\n点击右上角「新建/导入」添加任意格式文件"
        emptyHintLabel.numberOfLines = 2
        emptyHintLabel.textAlignment = .center
        emptyHintLabel.font = .systemFont(ofSize: 14, weight: .medium)
        emptyHintLabel.textColor = DeskTheme.secondaryText
        emptyHintLabel.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(emptyHintLabel)

        NSLayoutConstraint.activate([
            backButton.leadingAnchor.constraint(equalTo: titleBar.leadingAnchor, constant: 10),
            backButton.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            addBtn.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor, constant: -148),
            addBtn.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            emptyTrashButton.trailingAnchor.constraint(equalTo: addBtn.leadingAnchor, constant: -10),
            emptyTrashButton.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            dragBlurOverlay.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            dragBlurOverlay.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            dragBlurOverlay.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            dragBlurOverlay.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),

            collectionView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),

            emptyHintLabel.centerXAnchor.constraint(equalTo: collectionView.centerXAnchor),
            emptyHintLabel.centerYAnchor.constraint(equalTo: collectionView.centerYAnchor)
        ])

        addBtn.setContentCompressionResistancePriority(.required, for: .horizontal)
        pinTitleLeading(to: backButton.trailingAnchor, constant: 6)
        pinTitleTrailing(to: addBtn.leadingAnchor, constant: -10)
    }

    @objc private func reloadItems() {
        items = DeskFileManager.shared.items(in: currentDirectoryURL)
        let isTrash = (currentDirectoryURL == DeskFileManager.shared.trashURL)
        windowTitleLabel.text = isTrash ? "废纸篓" : (currentDirectoryURL == DeskFileManager.shared.desktopURL ? "桌面 (Finder)" : currentDirectoryURL.lastPathComponent)
        backButton.isHidden = directoryStack.isEmpty
        emptyTrashButton.isHidden = !isTrash || items.isEmpty
        emptyHintLabel.isHidden = !items.isEmpty
        collectionView.reloadData()
    }

    @objc private func didTapAddMenu(_ sender: UIButton) {
        DeskDarkMenuView.show(title: "在当前文件夹中", options: [
            DeskMenuOption(title: "新建子文件夹", symbol: "folder.badge.plus") { [weak self] in
                self?.promptNewFolder()
            },
            DeskMenuOption(title: "导入任意格式文件…", symbol: "square.and.arrow.down", isSeparatorAfter: true) { [weak self] in
                self?.presentDocumentPicker()
            },
            DeskMenuOption(title: "新建手写 PDF 笔记本", symbol: "pencil.and.outline") { [weak self] in
                self?.promptNewPDFNotebook()
            },
            DeskMenuOption(title: "新建 Markdown 笔记", symbol: "doc.text") { [weak self] in
                self?.promptNewNote()
            }
        ], from: sender)
    }

    @objc private func didTapBack() {
        guard let prev = directoryStack.popLast() else { return }
        currentDirectoryURL = prev
        reloadItems()
    }

    @objc private func didTapEmptyTrash() {
        DeskFileManager.shared.emptyTrash()
        reloadItems()
    }

    private func promptNewFolder() {
        let alert = UIAlertController(title: "新建文件夹", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "文件夹名称" }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "创建", style: .default) { [weak self] _ in
            guard let self = self else { return }
            let name = alert.textFields?.first?.text ?? "新建文件夹"
            _ = DeskFileManager.shared.createFolder(named: name, in: self.currentDirectoryURL)
        })
        present(alert, animated: true)
    }

    private func promptNewNote() {
        let alert = UIAlertController(title: "新建笔记", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "笔记标题 (例如: 会议记录)" }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "创建", style: .default) { [weak self] _ in
            guard let self = self else { return }
            let name = alert.textFields?.first?.text ?? "未命名笔记"
            if let url = DeskFileManager.shared.createNote(named: name, in: self.currentDirectoryURL) {
                let editor = QuickNoteEditorViewController(fileURL: url)
                DeskWindowManager.shared.openWindow(editor)
            }
        })
        present(alert, animated: true)
    }

    private func promptNewPDFNotebook() {
        let alert = UIAlertController(title: "新建手写 PDF 笔记本", message: "将创建 5 页带横线的 A4 手写笔记本", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "笔记本名称" }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "创建并打开", style: .default) { [weak self] _ in
            guard let self = self else { return }
            let name = alert.textFields?.first?.text ?? "手写笔记本"
            if let url = DeskFileManager.shared.createBlankPDFNotebook(named: name, pageCount: 5, ruled: true, in: self.currentDirectoryURL) {
                let reader = PDFNoteReaderViewController(fileURL: url)
                DeskWindowManager.shared.openWindow(reader)
            }
        })
        present(alert, animated: true)
    }

    private func presentDocumentPicker() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = self
        present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        for url in urls {
            _ = DeskFileManager.shared.importExternalFile(from: url, into: currentDirectoryURL)
        }
        reloadItems()
    }

    // MARK: - CollectionView DataSource & Delegate
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: DesktopIconCell.reuseID, for: indexPath) as! DesktopIconCell
        cell.configure(with: items[indexPath.item], iconSize: 58)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        CGSize(width: 102, height: 108)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let item = items[indexPath.item]
        if item.isDirectory {
            directoryStack.append(currentDirectoryURL)
            currentDirectoryURL = item.url
            reloadItems()
        } else {
            let cell = collectionView.cellForItem(at: indexPath)
            DocumentRouter.shared.open(item: item, from: self, sourceView: cell)
        }
    }

    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        let item = items[indexPath.item]
        let cell = collectionView.cellForItem(at: indexPath)
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self = self else { return nil }
            var actions: [UIMenuElement] = []

            if !item.isDirectory {
                actions.append(UIAction(title: "用第三方 App 打开…", image: UIImage(systemName: "arrow.up.forward.app")) { _ in
                    DocumentRouter.shared.open(item: item, from: self, overrideMode: .externalShare, sourceView: cell)
                })
                actions.append(UIAction(title: "用 QuickLook 预览", image: UIImage(systemName: "eye")) { _ in
                    DocumentRouter.shared.open(item: item, from: self, overrideMode: .quickLook, sourceView: cell)
                })
            }

            if self.currentDirectoryURL != DeskFileManager.shared.desktopURL {
                actions.append(UIAction(title: "移回桌面", image: UIImage(systemName: "macwindow")) { _ in
                    _ = DeskFileManager.shared.moveItem(at: item.url, toDirectory: DeskFileManager.shared.desktopURL)
                })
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

    // MARK: - Enhanced Drag & Drop (Clear Preview, Open Folder Morph, File+File Merge)
    func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
        let item = items[indexPath.item]
        let provider = NSItemProvider(object: item.url.path as NSString)
        let dragItem = UIDragItem(itemProvider: provider)
        dragItem.localObject = item
        return [dragItem]
    }

    func collectionView(_ collectionView: UICollectionView, dragPreviewParametersForItemAt indexPath: IndexPath) -> UIDragPreviewParameters? {
        let params = UIDragPreviewParameters()
        params.backgroundColor = .clear
        if let cell = collectionView.cellForItem(at: indexPath) as? DesktopIconCell {
            params.visiblePath = UIBezierPath(roundedRect: cell.iconBoundsInCell.insetBy(dx: -4, dy: -4), cornerRadius: 14)
        }
        return params
    }

    func collectionView(_ collectionView: UICollectionView, dragSessionWillBegin session: UIDragSession) {
        UIView.animate(withDuration: 0.2) {
            self.dragBlurOverlay.alpha = 0.28
        }
    }

    func collectionView(_ collectionView: UICollectionView, dragSessionDidEnd session: UIDragSession) {
        clearHoverStates()
        UIView.animate(withDuration: 0.2) {
            self.dragBlurOverlay.alpha = 0
        }
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: UIDropSession, withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
        clearHoverStates()
        let dragged = session.items.first?.localObject as? DeskFileItem

        // Dropping onto empty area inside another Finder window moves the file into this folder
        guard let dest = destinationIndexPath, dest.item < items.count else {
            if let dragged = dragged, dragged.url.deletingLastPathComponent() != currentDirectoryURL {
                return UICollectionViewDropProposal(operation: .move, intent: .unspecified)
            }
            return UICollectionViewDropProposal(operation: .cancel)
        }

        let target = items[dest.item]
        if let dragged = dragged, dragged.url == target.url {
            return UICollectionViewDropProposal(operation: .cancel)
        }
        if let cell = collectionView.cellForItem(at: dest) as? DesktopIconCell {
            cell.setDropHoverStyle(target.isDirectory ? .openFolder : .mergeIntoNewFolder)
        }
        return UICollectionViewDropProposal(operation: .move, intent: .insertIntoDestinationIndexPath)
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidExit session: UIDropSession) {
        clearHoverStates()
    }

    func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: UICollectionViewDropCoordinator) {
        clearHoverStates()
        if let dest = coordinator.destinationIndexPath, dest.item < items.count {
            let target = items[dest.item]
            for dropItem in coordinator.items {
                guard let dragged = dropItem.dragItem.localObject as? DeskFileItem, dragged.url != target.url else { continue }
                if target.isDirectory {
                    _ = DeskFileManager.shared.moveItem(at: dragged.url, toDirectory: target.url)
                } else {
                    _ = DeskFileManager.shared.mergeItemsIntoNewFolder(
                        firstURL: target.url,
                        secondURL: dragged.url,
                        folderName: "新建文件夹",
                        in: currentDirectoryURL
                    )
                }
            }
        } else {
            // Dropped onto empty space of this Finder window -> move into currentDirectoryURL
            for dropItem in coordinator.items {
                guard let dragged = dropItem.dragItem.localObject as? DeskFileItem else { continue }
                if dragged.url.deletingLastPathComponent() != currentDirectoryURL {
                    _ = DeskFileManager.shared.moveItem(at: dragged.url, toDirectory: currentDirectoryURL)
                }
            }
        }
    }

    private func clearHoverStates() {
        for cell in collectionView.visibleCells {
            (cell as? DesktopIconCell)?.setDropHoverStyle(.none)
        }
    }
}
