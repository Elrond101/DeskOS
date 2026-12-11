//
//  QuickLookWindowViewController.swift
//  DeskOS
//
//  Embeds native QLPreviewController (PPT, PPTX, Word, Excel, Images, Audio, Video)
//  inside DeskFloatingWindowViewController so documents support:
//  - Minimize / Maximize / Portrait Shrink / Close
//  - Windows-style Left / Right Edge Snap Split-Screen
//

import UIKit
import QuickLook

final class QuickLookWindowViewController: DeskFloatingWindowViewController, QLPreviewControllerDataSource {

    private let fileURL: URL
    private let qlController = QLPreviewController()

    override var startsMaximized: Bool { false }
    override var supportsSplitScreen: Bool { true }

    init(fileURL: URL) {
        self.fileURL = fileURL
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        windowTitleLabel.text = fileURL.lastPathComponent

        let openExtBtn = UIButton(type: .system)
        openExtBtn.setImage(UIImage(systemName: "arrow.up.forward.app", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)), for: .normal)
        openExtBtn.tintColor = DeskTheme.primaryText
        openExtBtn.addTarget(self, action: #selector(didTapOpenExternal), for: .touchUpInside)
        openExtBtn.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(openExtBtn)

        NSLayoutConstraint.activate([
            openExtBtn.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor, constant: -148),
            openExtBtn.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor)
        ])
        pinTitleTrailing(to: openExtBtn.leadingAnchor, constant: -10)

        qlController.dataSource = self
        addChild(qlController)
        qlController.view.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(qlController.view)
        qlController.didMove(toParent: self)

        NSLayoutConstraint.activate([
            qlController.view.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            qlController.view.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            qlController.view.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            qlController.view.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor)
        ])
    }

    @objc private func didTapOpenExternal() {
        DocumentRouter.shared.presentOpenInExternalApp(url: fileURL, from: self, sourceView: titleBar)
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        fileURL as NSURL
    }
}
