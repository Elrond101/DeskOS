//
//  PDFNoteReaderViewController.swift
//  DeskOS
//
//  Smooth continuous-scroll PDFKit + PencilKit reader & annotator inside a macOS floating window:
//  - Smooth vertical continuous scrolling (no rigid button-only paging)
//  - Single-page continuous vs Dual-page side-by-side toggle
//  - Automatic reading position memory per file
//  - Red/Yellow/Green window controls (Close, Shrink & Drag, Maximize)
//

import UIKit
import PDFKit
import PencilKit

final class PDFNoteReaderViewController: DeskFloatingWindowViewController {

    private let fileURL: URL
    private let pageLabel = UILabel()
    private let layoutModeButton = UIButton(type: .system)
    private let annotateButton = UIButton(type: .system)
    private let pdfView = PDFView()
    private let canvasView = PKCanvasView()
    private let toolPicker = PKToolPicker()

    private var pdfDocument: PDFDocument?
    private var isAnnotating = false
    private var isDualPage = false
    private var currentPageIndex: Int = 0
    private var pageDrawings: [Int: PKDrawing] = [:]

    override var startsMaximized: Bool { true }
    override var normalWindowSize: CGSize { CGSize(width: 860, height: 600) }
    override var shrunkWindowSize: CGSize { CGSize(width: 560, height: 420) }

    private var progressKey: String {
        "deskos.pdf.lastPage.\(fileURL.lastPathComponent).\(fileURL.path.hashValue)"
    }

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
        setupToolbarControls()
        setupPDFAndCanvas()
        loadDocumentAndRestorePosition()
    }

    private func setupToolbarControls() {
        pageLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        pageLabel.textColor = DeskTheme.secondaryText

        layoutModeButton.setImage(UIImage(systemName: "book"), for: .normal)
        layoutModeButton.setTitle(" 双页", for: .normal)
        layoutModeButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        layoutModeButton.tintColor = DeskTheme.primaryText
        layoutModeButton.addTarget(self, action: #selector(didToggleDualPage), for: .touchUpInside)

        annotateButton.setImage(UIImage(systemName: "pencil.tip.crop.circle"), for: .normal)
        annotateButton.setTitle(" 批注", for: .normal)
        annotateButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        annotateButton.tintColor = DeskTheme.primaryText
        annotateButton.addTarget(self, action: #selector(didToggleAnnotate), for: .touchUpInside)

        let saveBtn = makeIconButton("square.and.arrow.down", action: #selector(didTapSave))
        let openInBtn = makeIconButton("arrow.up.forward.app", action: #selector(didTapOpenExternal))

        let rightStack = UIStackView(arrangedSubviews: [pageLabel, layoutModeButton, annotateButton, saveBtn, openInBtn])
        rightStack.axis = .horizontal
        rightStack.spacing = 12
        rightStack.alignment = .center
        rightStack.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(rightStack)

        NSLayoutConstraint.activate([
            rightStack.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor, constant: -14),
            rightStack.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor)
        ])
    }

    private func makeIconButton(_ symbol: String, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)), for: .normal)
        btn.tintColor = DeskTheme.primaryText
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }

    private func setupPDFAndCanvas() {
        pdfView.backgroundColor = UIColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 1)
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.pageBreakMargins = UIEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        pdfView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(pdfView)

        canvasView.backgroundColor = .clear
        canvasView.isOpaque = false
        canvasView.drawingPolicy = .anyInput
        canvasView.isUserInteractionEnabled = false
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(canvasView)

        NSLayoutConstraint.activate([
            pdfView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            pdfView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            pdfView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),

            canvasView.topAnchor.constraint(equalTo: pdfView.topAnchor),
            canvasView.leadingAnchor.constraint(equalTo: pdfView.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: pdfView.trailingAnchor),
            canvasView.bottomAnchor.constraint(equalTo: pdfView.bottomAnchor)
        ])

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(pdfPageDidChange),
            name: .PDFViewPageChanged,
            object: pdfView
        )
    }

    private func loadDocumentAndRestorePosition() {
        guard let doc = PDFDocument(url: fileURL) else { return }
        self.pdfDocument = doc
        pdfView.document = doc

        let savedPage = UserDefaults.standard.integer(forKey: progressKey)
        if savedPage > 0, savedPage < doc.pageCount, let page = doc.page(at: savedPage) {
            currentPageIndex = savedPage
            DispatchQueue.main.async {
                self.pdfView.go(to: page)
                self.updatePageIndicator()
            }
        } else {
            currentPageIndex = 0
            updatePageIndicator()
        }
    }

    @objc private func pdfPageDidChange() {
        if isAnnotating {
            saveCurrentCanvasToMemory()
        }
        if let doc = pdfDocument, let page = pdfView.currentPage {
            currentPageIndex = doc.index(for: page)
            UserDefaults.standard.set(currentPageIndex, forKey: progressKey)
        }
        if isAnnotating {
            canvasView.drawing = pageDrawings[currentPageIndex] ?? PKDrawing()
        }
        updatePageIndicator()
    }

    private func saveCurrentCanvasToMemory() {
        if !canvasView.drawing.strokes.isEmpty {
            pageDrawings[currentPageIndex] = canvasView.drawing
        }
    }

    private func updatePageIndicator() {
        let total = pdfDocument?.pageCount ?? 0
        pageLabel.text = total > 0 ? "\(currentPageIndex + 1) / \(total)" : "0 / 0"
    }

    @objc private func didToggleDualPage() {
        isDualPage.toggle()
        let savedPage = pdfView.currentPage
        pdfView.displayMode = isDualPage ? .twoUpContinuous : .singlePageContinuous
        pdfView.autoScales = true
        layoutModeButton.setTitle(isDualPage ? " 单页" : " 双页", for: .normal)
        layoutModeButton.tintColor = isDualPage ? DeskTheme.accentColor : DeskTheme.primaryText
        if let page = savedPage {
            pdfView.go(to: page)
        }
    }

    @objc private func didToggleAnnotate() {
        isAnnotating.toggle()
        canvasView.isUserInteractionEnabled = isAnnotating
        annotateButton.tintColor = isAnnotating ? DeskTheme.accentColor : DeskTheme.primaryText
        toolPicker.setVisible(isAnnotating, forFirstResponder: canvasView)
        toolPicker.addObserver(canvasView)

        if isAnnotating {
            // Lock onto active page during ink drawing for pixel-accurate alignment
            if let page = pdfView.currentPage {
                pdfView.displayMode = .singlePage
                pdfView.go(to: page)
            }
            canvasView.drawing = pageDrawings[currentPageIndex] ?? PKDrawing()
            canvasView.becomeFirstResponder()
        } else {
            canvasView.resignFirstResponder()
            saveCurrentCanvasToMemory()
            let page = pdfView.currentPage
            pdfView.displayMode = isDualPage ? .twoUpContinuous : .singlePageContinuous
            if let page = page {
                pdfView.go(to: page)
            }
        }
    }

    @objc private func didTapSave() {
        saveAnnotationsToDisk(showAlert: true)
    }

    private func saveAnnotationsToDisk(showAlert: Bool) {
        saveCurrentCanvasToMemory()
        guard let doc = pdfDocument else { return }

        for (pageIndex, drawing) in pageDrawings where !drawing.strokes.isEmpty {
            guard let page = doc.page(at: pageIndex) else { continue }
            let pageBounds = page.bounds(for: .mediaBox)
            let canvasBounds = canvasView.bounds
            guard canvasBounds.width > 0 && canvasBounds.height > 0 else { continue }

            let renderedInk = drawing.image(from: canvasBounds, scale: 2.0)
            let annotation = InkOverlayAnnotation(bounds: pageBounds, image: renderedInk)
            page.addAnnotation(annotation)
        }

        doc.write(to: fileURL)
        pageDrawings.removeAll()
        canvasView.drawing = PKDrawing()

        if showAlert {
            let alert = UIAlertController(title: "已保存批注", message: "所有手写与高亮批注已写入当前 PDF 文件。", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好", style: .default))
            present(alert, animated: true)
        }
    }

    @objc private func didTapOpenExternal() {
        DocumentRouter.shared.presentOpenInExternalApp(url: fileURL, from: self, sourceView: titleBar)
    }

    override func didTapCloseWindow() {
        UserDefaults.standard.set(currentPageIndex, forKey: progressKey)
        if !pageDrawings.isEmpty || !canvasView.drawing.strokes.isEmpty {
            saveAnnotationsToDisk(showAlert: false)
        }
        super.didTapCloseWindow()
    }
}

private final class InkOverlayAnnotation: PDFAnnotation {
    private let overlayImage: UIImage

    init(bounds: CGRect, image: UIImage) {
        self.overlayImage = image
        super.init(bounds: bounds, forType: .stamp, withProperties: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        UIGraphicsPushContext(context)
        context.saveGState()
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1.0, y: -1.0)
        overlayImage.draw(in: bounds)
        context.restoreGState()
        UIGraphicsPopContext()
    }
}
