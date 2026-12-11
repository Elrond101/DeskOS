//
//  DocumentRouter.swift
//  DeskOS
//
//  Routes files & folders into DeskWindowManager multi-window containers (supporting split-screen,
//  minimize, maximize/portrait-shrink) or external apps via Open-In.
//

import UIKit
import QuickLook

final class DocumentRouter: NSObject, UIDocumentInteractionControllerDelegate {
    static let shared = DocumentRouter()

    private var interactionController: UIDocumentInteractionController?
    private weak var presenterVC: UIViewController?

    private override init() {
        super.init()
    }

    func open(item: DeskFileItem, from presenter: UIViewController, overrideMode: DocumentOpenMode? = nil, sourceView: UIView? = nil) {
        if item.isDirectory {
            let finder = FinderWindowViewController(directoryURL: item.url)
            DeskWindowManager.shared.openWindow(finder)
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
                DeskWindowManager.shared.openWindow(reader)
            case .note:
                let editor = QuickNoteEditorViewController(fileURL: item.url)
                DeskWindowManager.shared.openWindow(editor)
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
        let qlWindow = QuickLookWindowViewController(fileURL: url)
        DeskWindowManager.shared.openWindow(qlWindow)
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

    func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController {
        presenterVC ?? UIApplication.shared.windows.first?.rootViewController ?? UIViewController()
    }
}
