//
//  DocumentRouter.swift
//  DeskOS
//
//  Routes files to Built-in PDF/PencilKit Reader, QuickNote Editor, Native QuickLook,
//  or External Apps (GoodNotes / Notability / MarginNote / WPS / Office) via Open-In.
//

import UIKit
import QuickLook

final class DocumentRouter: NSObject, QLPreviewControllerDataSource, UIDocumentInteractionControllerDelegate {
    static let shared = DocumentRouter()

    private var previewURL: URL?
    private var interactionController: UIDocumentInteractionController?
    private weak var presenterVC: UIViewController?

    private override init() {
        super.init()
    }

    func open(item: DeskFileItem, from presenter: UIViewController, overrideMode: DocumentOpenMode? = nil, sourceView: UIView? = nil) {
        if item.isDirectory {
            let finder = FinderWindowViewController(directoryURL: item.url)
            finder.modalPresentationStyle = .overFullScreen
            finder.modalTransitionStyle = .crossDissolve
            presenter.present(finder, animated: true)
            return
        }

        if item.kind == .appShortcut, let bundleID = item.appBundleID {
            _ = PrivateAppBridge.launchApplication(withBundleID: bundleID)
            return
        }

        let mode = overrideMode ?? DeskSettings.shared.defaultOpenMode(for: item.kind)

        switch mode {
        case .builtIn:
            switch item.kind {
            case .pdf:
                let reader = PDFNoteReaderViewController(fileURL: item.url)
                reader.modalPresentationStyle = .overFullScreen
                reader.modalTransitionStyle = .crossDissolve
                presenter.present(reader, animated: true)
            case .note:
                let editor = QuickNoteEditorViewController(fileURL: item.url)
                editor.modalPresentationStyle = .overFullScreen
                editor.modalTransitionStyle = .crossDissolve
                presenter.present(editor, animated: true)
            default:
                presentQuickLook(url: item.url, from: presenter)
            }
        case .quickLook:
            presentQuickLook(url: item.url, from: presenter)
        case .externalShare:
            presentOpenInExternalApp(url: item.url, from: presenter, sourceView: sourceView)
        }
    }

    func presentQuickLook(url: URL, from presenter: UIViewController) {
        self.previewURL = url
        let ql = QLPreviewController()
        ql.dataSource = self
        ql.modalPresentationStyle = .fullScreen
        presenter.present(ql, animated: true)
    }

    func presentOpenInExternalApp(url: URL, from presenter: UIViewController, sourceView: UIView? = nil) {
        self.presenterVC = presenter
        let dic = UIDocumentInteractionController(url: url)
        dic.delegate = self
        self.interactionController = dic

        let anchorView = sourceView ?? presenter.view!
        let rect = CGRect(x: anchorView.bounds.midX, y: anchorView.bounds.midY, width: 1, height: 1)
        if !dic.presentOpenInMenu(from: rect, in: anchorView, animated: true) {
            let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            activity.popoverPresentationController?.sourceView = anchorView
            activity.popoverPresentationController?.sourceRect = rect
            presenter.present(activity, animated: true)
        }
    }

    // MARK: - QLPreviewControllerDataSource
    func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
        previewURL == nil ? 0 : 1
    }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        (previewURL! as NSURL)
    }

    // MARK: - UIDocumentInteractionControllerDelegate
    func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController {
        presenterVC ?? UIApplication.shared.windows.first?.rootViewController ?? UIViewController()
    }
}
