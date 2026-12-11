//
//  MinimizedSwitcherViewController.swift
//  DeskOS
//
//  iOS App Switcher-style horizontal card carousel showing all minimized DeskOS windows.
//  Triggered by double-clicking the Home button (via DeskOSLauncher tweak) or from the Menu Bar.
//

import UIKit

final class MinimizedSwitcherViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    private let headerLabel = UILabel()
    private let emptyLabel = UILabel()
    private let collectionView: UICollectionView
    private var entries: [DeskMinimizedWindowEntry] = []

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 28
        layout.sectionInset = UIEdgeInsets(top: 20, left: 48, bottom: 20, right: 48)
        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        entries = DeskWindowManager.shared.minimizedEntries
        setupUI()
    }

    private func setupUI() {
        blurView.frame = view.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(blurView)

        let bgTap = UITapGestureRecognizer(target: self, action: #selector(didTapBackdrop(_:)))
        bgTap.cancelsTouchesInView = false
        view.addGestureRecognizer(bgTap)

        headerLabel.text = "最小化的窗口（点击还原，点 ✕ 关闭）"
        headerLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        headerLabel.textColor = DeskTheme.primaryText
        headerLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerLabel)

        let doneBtn = UIButton(type: .system)
        doneBtn.setTitle("返回桌面", for: .normal)
        doneBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        doneBtn.setTitleColor(DeskTheme.accentColor, for: .normal)
        doneBtn.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)
        doneBtn.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(doneBtn)

        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(MinimizedCardCell.self, forCellWithReuseIdentifier: MinimizedCardCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        emptyLabel.text = "当前没有最小化的窗口"
        emptyLabel.font = .systemFont(ofSize: 18, weight: .medium)
        emptyLabel.textColor = DeskTheme.secondaryText
        emptyLabel.isHidden = !entries.isEmpty
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            headerLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 26),
            headerLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            doneBtn.centerYAnchor.constraint(equalTo: headerLabel.centerYAnchor),
            doneBtn.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),

            collectionView.topAnchor.constraint(equalTo: headerLabel.bottomAnchor, constant: 28),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -36),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    @objc private func didTapClose() {
        dismiss(animated: true)
    }

    @objc private func didTapBackdrop(_ gesture: UITapGestureRecognizer) {
        let pt = gesture.location(in: collectionView)
        if collectionView.indexPathForItem(at: pt) == nil {
            dismiss(animated: true)
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        entries.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: MinimizedCardCell.reuseID, for: indexPath) as! MinimizedCardCell
        let entry = entries[indexPath.item]
        cell.configure(with: entry) { [weak self] in
            guard let self = self else { return }
            DeskWindowManager.shared.closeWindow(entry.window)
            self.entries = DeskWindowManager.shared.minimizedEntries
            self.emptyLabel.isHidden = !self.entries.isEmpty
            self.collectionView.reloadData()
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let h = min(460, collectionView.bounds.height - 40)
        return CGSize(width: 340, height: max(280, h))
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let entry = entries[indexPath.item]
        dismiss(animated: true) {
            DeskWindowManager.shared.restoreMinimizedWindow(entry.window)
        }
    }
}

private final class MinimizedCardCell: UICollectionViewCell {
    static let reuseID = "MinimizedCardCell"

    private let titleLabel = UILabel()
    private let closeBtn = UIButton(type: .system)
    private let snapshotView = UIImageView()
    private var onClose: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = UIColor(red: 0.14, green: 0.16, blue: 0.21, alpha: 0.96)
        contentView.layer.cornerRadius = 18
        contentView.layer.cornerCurve = .continuous
        contentView.layer.borderWidth = 1.0
        contentView.layer.borderColor = UIColor(white: 1.0, alpha: 0.22).cgColor
        contentView.clipsToBounds = true

        titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        titleLabel.textColor = DeskTheme.primaryText
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        closeBtn.setImage(UIImage(systemName: "xmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20)), for: .normal)
        closeBtn.tintColor = UIColor(red: 0.95, green: 0.36, blue: 0.34, alpha: 1.0)
        closeBtn.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)
        closeBtn.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(closeBtn)

        snapshotView.contentMode = .scaleAspectFit
        snapshotView.backgroundColor = UIColor(red: 0.09, green: 0.10, blue: 0.13, alpha: 1)
        snapshotView.layer.cornerRadius = 12
        snapshotView.clipsToBounds = true
        snapshotView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(snapshotView)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(equalTo: closeBtn.leadingAnchor, constant: -8),

            closeBtn.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeBtn.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            closeBtn.widthAnchor.constraint(equalToConstant: 28),
            closeBtn.heightAnchor.constraint(equalToConstant: 28),

            snapshotView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            snapshotView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
            snapshotView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
            snapshotView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with entry: DeskMinimizedWindowEntry, onClose: @escaping () -> Void) {
        self.onClose = onClose
        titleLabel.text = entry.title
        snapshotView.image = entry.snapshot
    }

    @objc private func didTapClose() {
        onClose?()
    }
}
