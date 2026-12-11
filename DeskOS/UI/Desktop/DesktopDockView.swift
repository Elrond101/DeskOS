//
//  DesktopDockView.swift
//  DeskOS
//

import UIKit

protocol DesktopDockDelegate: AnyObject {
    func dockDidTapFinder()
    func dockDidTapLaunchpad()
    func dockDidTapQuickNote()
    func dockDidTapSettings()
    func dockDidTapTrash()
    func dockDidRequestEmptyTrash()
    func dockDidTapApp(bundleID: String)
    func dockDidRequestCustomizeApps()
}

final class DesktopDockView: UIView {
    weak var delegate: DesktopDockDelegate?

    private let stackView = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
        rebuildItems()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        applyDockGlassStyle()

        stackView.axis = .horizontal
        stackView.alignment = .center
        stackView.spacing = 12
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stackView.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -9)
        ])

        let dockLongPress = UILongPressGestureRecognizer(target: self, action: #selector(handleDockLongPress(_:)))
        addGestureRecognizer(dockLongPress)
    }

    private func applyDockGlassStyle() {
        backgroundColor = DeskTheme.dockBackground
        layer.cornerRadius = 26
        layer.cornerCurve = .continuous
        layer.borderWidth = 1.0
        layer.borderColor = DeskTheme.dockBorderColor.cgColor
    }

    @objc private func handleDockLongPress(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began {
            delegate?.dockDidRequestCustomizeApps()
        }
    }

    func rebuildItems() {
        applyDockGlassStyle()
        stackView.arrangedSubviews.forEach {
            stackView.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let iconSize: CGFloat = 56

        // Core DeskOS System Dock Items
        stackView.addArrangedSubview(makeDockButton(
            image: DeskIconRenderer.shared.dockIcon(.finder, size: iconSize),
            accessibilityTitle: "访达",
            iconSize: iconSize
        ) { [weak self] in self?.delegate?.dockDidTapFinder() })

        stackView.addArrangedSubview(makeDockButton(
            image: DeskIconRenderer.shared.dockIcon(.launchpad, size: iconSize),
            accessibilityTitle: "启动台",
            iconSize: iconSize
        ) { [weak self] in self?.delegate?.dockDidTapLaunchpad() })

        stackView.addArrangedSubview(makeDockButton(
            image: DeskIconRenderer.shared.dockIcon(.notes, size: iconSize),
            accessibilityTitle: "新建笔记",
            iconSize: iconSize
        ) { [weak self] in self?.delegate?.dockDidTapQuickNote() })

        stackView.addArrangedSubview(makeDockButton(
            image: DeskIconRenderer.shared.dockIcon(.settings, size: iconSize),
            accessibilityTitle: "设置",
            iconSize: iconSize
        ) { [weak self] in self?.delegate?.dockDidTapSettings() })

        // Pinned Installed iPad Apps (up to 10 customizable apps)
        let pinnedIDs = DeskSettings.shared.pinnedDockBundleIDs
        let validApps = pinnedIDs.compactMap { id -> (String, UIImage)? in
            guard let img = PrivateAppBridge.icon(forBundleID: id) else { return nil }
            return (id, img)
        }

        if !validApps.isEmpty {
            stackView.addArrangedSubview(makeDivider())
            for (bundleID, img) in validApps.prefix(10) {
                let btn = makeDockButton(image: img, accessibilityTitle: bundleID, iconSize: iconSize, roundCorners: true) { [weak self] in
                    self?.delegate?.dockDidTapApp(bundleID: bundleID)
                }
                btn.showsMenuAsPrimaryAction = false
                let removeMenu = UIContextMenuInteraction(delegate: DockAppContextDelegate.shared)
                btn.accessibilityIdentifier = bundleID
                btn.addInteraction(removeMenu)
                stackView.addArrangedSubview(btn)
            }
        }

        // Divider + Trash
        stackView.addArrangedSubview(makeDivider())
        let isTrashEmpty = DeskFileManager.shared.trashItemCount() == 0
        let trashBtn = makeDockButton(
            image: DeskIconRenderer.shared.dockIcon(.trash(isEmpty: isTrashEmpty), size: iconSize),
            accessibilityTitle: "废纸篓",
            iconSize: iconSize
        ) { [weak self] in
            self?.delegate?.dockDidTapTrash()
        }
        let lp = UILongPressGestureRecognizer(target: self, action: #selector(handleTrashLongPress(_:)))
        trashBtn.addGestureRecognizer(lp)
        stackView.addArrangedSubview(trashBtn)
    }

    @objc private func handleTrashLongPress(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began {
            delegate?.dockDidRequestEmptyTrash()
        }
    }

    private func makeDivider() -> UIView {
        let div = UIView()
        div.backgroundColor = UIColor(white: 1.0, alpha: 0.28)
        div.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            div.widthAnchor.constraint(equalToConstant: 1),
            div.heightAnchor.constraint(equalToConstant: 42)
        ])
        return div
    }

    private func makeDockButton(
        image: UIImage,
        accessibilityTitle: String,
        iconSize: CGFloat,
        roundCorners: Bool = false,
        action: @escaping () -> Void
    ) -> UIButton {
        let btn = DockActionButton(type: .custom)
        btn.setImage(image, for: .normal)
        btn.imageView?.contentMode = .scaleAspectFit
        btn.accessibilityLabel = accessibilityTitle
        btn.translatesAutoresizingMaskIntoConstraints = false
        if roundCorners {
            btn.layer.cornerRadius = 13
            btn.layer.cornerCurve = .continuous
            btn.clipsToBounds = true
        }
        NSLayoutConstraint.activate([
            btn.widthAnchor.constraint(equalToConstant: iconSize),
            btn.heightAnchor.constraint(equalToConstant: iconSize)
        ])
        btn.onTap = action
        return btn
    }
}

private final class DockAppContextDelegate: NSObject, UIContextMenuInteractionDelegate {
    static let shared = DockAppContextDelegate()

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        guard let bundleID = interaction.view?.accessibilityIdentifier else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            let remove = UIAction(title: "从任务栏移除", image: UIImage(systemName: "minus.circle"), attributes: .destructive) { _ in
                var list = DeskSettings.shared.pinnedDockBundleIDs
                list.removeAll { $0 == bundleID }
                DeskSettings.shared.pinnedDockBundleIDs = list
            }
            return UIMenu(title: "", children: [remove])
        }
    }
}

private final class DockActionButton: UIButton {
    var onTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
        addTarget(self, action: #selector(touchDown), for: .touchDown)
        addTarget(self, action: #selector(touchUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func touchDown() {
        UIView.animate(withDuration: 0.12) {
            self.transform = CGAffineTransform(scaleX: 0.90, y: 0.90)
        }
    }

    @objc private func touchUp() {
        UIView.animate(withDuration: 0.16) {
            self.transform = .identity
        }
    }

    @objc private func handleTap() {
        onTap?()
    }
}
