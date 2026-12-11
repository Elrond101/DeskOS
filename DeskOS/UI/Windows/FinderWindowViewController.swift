//
//  FinderWindowViewController.swift
//  DeskOS
//
//  macOS-style floating Finder window supporting folder navigation, file import (any format),
//  drag-and-drop into subfolders, rename, duplicate, move, and Trash management.
//

import UIKit
import UniformTypeIdentifiers

final class FinderWindowViewController: UIViewController,
                                        UICollectionViewDataSource,
                                        UICollectionViewDelegateFlowLayout,
                                        UICollectionViewDragDelegate,
                                        UICollectionViewDropDelegate,
                                        UIDocumentPickerDelegate {

    private var currentDirectoryURL: URL
    private var directoryStack: [URL] = []
    private var items: [DeskFileItem] = []

    private let windowCard = UIView()
    private let titleBar = UIView()
    private let backButton = UIButton(type: .system)
    private let titleLabel = UILabel()
    private let emptyTrashButton = UIButton(type: .system)
    private let collectionView: UICollectionView
    private let emptyHintLabel = UILabel()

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

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0, alpha: 0.36)
        setupWindowCard()
        reloadItems()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reloadItems),
            name: .deskFileSystemDidChange,
            object: nil
        )
    }

    private func setupWindowCard() {
        // Tap outside window to dismiss
        let bgTap = UITapGestureRecognizer(target: self, action: #selector(didTapBackdrop(_:)))
        bgTap.cancelsTouchesInView = false
        view.addGestureRecognizer(bgTap)

        windowCard.backgroundColor = DeskTheme.windowBodyBackground
        windowCard.layer.cornerRadius = 18
        windowCard.layer.cornerCurve = .continuous
        windowCard.layer.borderWidth = 1.0
        windowCard.layer.borderColor = DeskTheme.hairlineBorder.cgColor
        windowCard.clipsToBounds = true
        windowCard.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(windowCard)

        // macOS Title Bar
        titleBar.backgroundColor = DeskTheme.windowChromeBackground
        titleBar.translatesAutoresizingMaskIntoConstraints = false
        windowCard.addSubview(titleBar)

        // Red Traffic Light Close Button
        let closeDot = UIButton(type: .custom)
        closeDot.backgroundColor = UIColor(red: 1.0, green: 0.37, blue: 0.34, alpha: 1.0)
        closeDot.layer.cornerRadius = 7
        closeDot.translatesAutoresizingMaskIntoConstraints = false
        closeDot.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)

        backButton.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        backButton.tintColor = DeskTheme.primaryText
        backButton.translatesAutoresizingMaskIntoConstraints = false
        backButton.addTarget(self, action: #selector(didTapBack), for: .touchUpInside)

        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = DeskTheme.primaryText
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let addBtn = UIButton(type: .system)
        addBtn.setImage(UIImage(systemName: "plus.circle.fill"), for: .normal)
        addBtn.setTitle(" 新建/导入", for: .normal)
        addBtn.titleLabel?.font = .systemFont(ofSize: 13.5, weight: .medium)
        addBtn.tintColor = DeskTheme.accentColor
        addBtn.showsMenuAsPrimaryAction = true
        addBtn.menu = UIMenu(title: "在当前文件夹中", children: [
            UIAction(title: "新建子文件夹", image: UIImage(systemName: "folder.badge.plus")) { [weak self] _ in
                self?.promptNewFolder()
            },
            UIAction(title: "导入任意格式文件…", image: UIImage(systemName: "square.and.arrow.down")) { [weak self] _ in
                self?.presentDocumentPicker()
            },
            UIAction(title: "新建手写 PDF 笔记本", image: UIImage(systemName: "pencil.and.outline")) { [weak self] _ in
                self?.promptNewPDFNotebook()
            },
            UIAction(title: "新建 Markdown 笔记", image: UIImage(systemName: "doc.text")) { [weak self] _ in
                self?.promptNewNote()
            }
        ])
        addBtn.translatesAutoresizingMaskIntoConstraints = false

        emptyTrashButton.setTitle("清空废纸篓", for: .normal)
        emptyTrashButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        emptyTrashButton.setTitleColor(UIColor(red: 1.0, green: 0.42, blue: 0.40, alpha: 1), for: .normal)
        emptyTrashButton.addTarget(self, action: #selector(didTapEmptyTrash), for: .touchUpInside)
        emptyTrashButton.translatesAutoresizingMaskIntoConstraints = false

        titleBar.addSubview(closeDot)
        titleBar.addSubview(backButton)
        titleBar.addSubview(titleLabel)
        titleBar.addSubview(addBtn)
        titleBar.addSubview(emptyTrashButton)

        // CollectionView
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.dragDelegate = self
        collectionView.dropDelegate = self
        collectionView.dragInteractionEnabled = true
        collectionView.register(DesktopIconCell.self, forCellWithReuseIdentifier: DesktopIconCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        windowCard.addSubview(collectionView)

        emptyHintLabel.text = "此文件夹为空\n点击右上角「新建/导入」添加任意格式文件"
        emptyHintLabel.numberOfLines = 2
        emptyHintLabel.textAlignment = .center
        emptyHintLabel.font = .systemFont(ofSize: 14, weight: .medium)
        emptyHintLabel.textColor = DeskTheme.secondaryText
        emptyHintLabel.translatesAutoresizingMaskIntoConstraints = false
        windowCard.addSubview(emptyHintLabel)

        NSLayoutConstraint.activate([
            windowCard.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            windowCard.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            windowCard.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.78),
            windowCard.heightAnchor.constraint(equalTo: view.heightAnchor, multiplier: 0.76),

            titleBar.topAnchor.constraint(equalTo: windowCard.topAnchor),
            titleBar.leadingAnchor.constraint(equalTo: windowCard.leadingAnchor),
            titleBar.trailingAnchor.constraint(equalTo: windowCard.trailingAnchor),
            titleBar.heightAnchor.constraint(equalToConstant: 46),

            closeDot.leadingAnchor.constraint(equalTo: titleBar.leadingAnchor, constant: 16),
            closeDot.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),
            closeDot.widthAnchor.constraint(equalToConstant: 14),
            closeDot.heightAnchor.constraint(equalToConstant: 14),

            backButton.leadingAnchor.constraint(equalTo: closeDot.trailingAnchor, constant: 16),
            backButton.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            titleLabel.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            addBtn.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor, constant: -16),
            addBtn.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            emptyTrashButton.trailingAnchor.constraint(equalTo: addBtn.leadingAnchor, constant: -16),
            emptyTrashButton.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            collectionView.topAnchor.constraint(equalTo: titleBar.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: windowCard.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: windowCard.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: windowCard.bottomAnchor),

            emptyHintLabel.centerXAnchor.constraint(equalTo: collectionView.centerXAnchor),
            emptyHintLabel.centerYAnchor.constraint(equalTo: collectionView.centerYAnchor)
        ])
    }

    @objc private func reloadItems() {
        items = DeskFileManager.shared.items(in: currentDirectoryURL)
        let isTrash = (currentDirectoryURL == DeskFileManager.shared.trashURL)
        titleLabel.text = isTrash ? "废纸篓" : (currentDirectoryURL == DeskFileManager.shared.desktopURL ? "桌面 (Finder)" : currentDirectoryURL.lastPathComponent)
        backButton.isHidden = directoryStack.isEmpty
        emptyTrashButton.isHidden = !isTrash || items.isEmpty
        emptyHintLabel.isHidden = !items.isEmpty
        collectionView.reloadData()
    }

    @objc private func didTapBackdrop(_ gesture: UITapGestureRecognizer) {
        let loc = gesture.location(in: view)
        if !windowCard.frame.contains(loc) {
            dismiss(animated: true)
        }
    }

    @objc private func didTapClose() {
        dismiss(animated: true)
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
                editor.modalPresentationStyle = .formSheet
                self.present(editor, animated: true)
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
                reader.modalPresentationStyle = .fullScreen
                self.present(reader, animated: true)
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
            var actions: [UIAction] = []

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

    // MARK: - Drag & Drop into Subfolders
    func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
        let item = items[indexPath.item]
        let provider = NSItemProvider(object: item.url.path as NSString)
        let dragItem = UIDragItem(itemProvider: provider)
        dragItem.localObject = item
        return [dragItem]
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidUpdate session: UIDropSession, withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
        if let dest = destinationIndexPath, dest.item < items.count, items[dest.item].isDirectory {
            return UICollectionViewDropProposal(operation: .move, intent: .insertIntoDestinationIndexPath)
        }
        return UICollectionViewDropProposal(operation: .cancel)
    }

    func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: UICollectionViewDropCoordinator) {
        guard let dest = coordinator.destinationIndexPath, dest.item < items.count else { return }
        let targetFolder = items[dest.item]
        guard targetFolder.isDirectory else { return }

        for dropItem in coordinator.items {
            if let dragged = dropItem.dragItem.localObject as? DeskFileItem, dragged.url != targetFolder.url {
                _ = DeskFileManager.shared.moveItem(at: dragged.url, toDirectory: targetFolder.url)
            }
        }
    }
}
