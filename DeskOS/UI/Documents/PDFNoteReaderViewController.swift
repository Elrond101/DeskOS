//
//  PDFNoteReaderViewController.swift
//  DeskOS
//
//  Ultra-lightweight native PDFKit + PencilKit reader & annotator tailored for iPad Air 2 (iOS 15.8).
//

import UIKit
import PDFKit
import PencilKit

final class PDFNoteReaderViewController: UIViewController {

    private let fileURL: URL
    private let topBar = UIView()
    private let titleLabel = UILabel()
    private let pageLabel = UILabel()
    private let annotateButton = UIButton(type: .system)
    private let pdfView = PDFView()
    private let canvasView = PKCanvasView()
    private let toolPicker = PKToolPicker()

    private var pdfDocument: PDFDocument?
    private var isAnnotating = false
    private var currentPageIndex: Int = 0
    private var pageDrawings: [Int: PKDrawing] = [:]

    init(fileURL: URL) {
        self.fileURL = fileURL
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 1)
        setupTopBar()
        setupPDFAndCanvas()
        loadDocument()
    }

    private func setupTopBar() {
        topBar.backgroundColor = DeskTheme.windowChromeBackground
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)

        let closeBtn = UIButton(type: .system)
        closeBtn.setTitle("完成", for: .normal)
        closeBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        closeBtn.setTitleColor(DeskTheme.accentColor, for: .normal)
        closeBtn.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)

        titleLabel.text = fileURL.lastPathComponent
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = DeskTheme.primaryText
        titleLabel.lineBreakMode = .byTruncatingMiddle

        pageLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        pageLabel.textColor = DeskTheme.secondaryText

        let prevBtn = makeIconButton("chevron.left", action: #selector(didTapPrevPage))
        let nextBtn = makeIconButton("chevron.right", action: #selector(didTapNextPage))

        annotateButton.setImage(UIImage(systemName: "pencil.tip.crop.circle"), for: .normal)
        annotateButton.setTitle(" 批注", for: .normal)
        annotateButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
        annotateButton.tintColor = DeskTheme.primaryText
        annotateButton.addTarget(self, action: #selector(didToggleAnnotate), for: .touchUpInside)

        let saveBtn = makeIconButton("square.and.arrow.down", action: #selector(didTapSave))
        let openInBtn = makeIconButton("arrow.up.forward.app", action: #selector(didTapOpenExternal))

        let rightStack = UIStackView(arrangedSubviews: [prevBtn, pageLabel, nextBtn, annotateButton, saveBtn, openInBtn])
        rightStack.axis = .horizontal
        rightStack.spacing = 14
        rightStack.alignment = .center
        rightStack.translatesAutoresizingMaskIntoConstraints = false

        closeBtn.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        topBar.addSubview(closeBtn)
        topBar.addSubview(titleLabel)
        topBar.addSubview(rightStack)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 48),

            closeBtn.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 18),
            closeBtn.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            titleLabel.leadingAnchor.constraint(equalTo: closeBtn.trailingAnchor, constant: 18),
            titleLabel.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: rightStack.leadingAnchor, constant: -16),

            rightStack.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -18),
            rightStack.centerYAnchor.constraint(equalTo: topBar.centerYAnchor)
        ])
    }

    private func makeIconButton(_ symbol: String, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        btn.tintColor = DeskTheme.primaryText
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }

    private func setupPDFAndCanvas() {
        pdfView.backgroundColor = UIColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 1)
        pdfView.autoScales = true
        pdfView.displayMode = .singlePage
        pdfView.displayDirection = .horizontal
        pdfView.usePageViewController(false)
        pdfView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pdfView)

        canvasView.backgroundColor = .clear
        canvasView.isOpaque = false
        canvasView.drawingPolicy = .anyInput
        canvasView.isUserInteractionEnabled = false
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(canvasView)

        NSLayoutConstraint.activate([
            pdfView.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            pdfView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pdfView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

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

    private func loadDocument() {
        guard let doc = PDFDocument(url: fileURL) else { return }
        self.pdfDocument = doc
        pdfView.document = doc
        currentPageIndex = 0
        updatePageIndicator()
    }

    @objc private func pdfPageDidChange() {
        saveCurrentCanvasToMemory()
        if let doc = pdfDocument, let page = pdfView.currentPage {
            currentPageIndex = doc.index(for: page)
        }
        canvasView.drawing = pageDrawings[currentPageIndex] ?? PKDrawing()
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

    @objc private func didTapPrevPage() {
        saveCurrentCanvasToMemory()
        pdfView.goToPreviousPage(nil)
    }

    @objc private func didTapNextPage() {
        saveCurrentCanvasToMemory()
        pdfView.goToNextPage(nil)
    }

    @objc private func didToggleAnnotate() {
        isAnnotating.toggle()
        canvasView.isUserInteractionEnabled = isAnnotating
        annotateButton.tintColor = isAnnotating ? DeskTheme.accentColor : DeskTheme.primaryText
        toolPicker.setVisible(isAnnotating, forFirstResponder: canvasView)
        toolPicker.addObserver(canvasView)
        if isAnnotating {
            canvasView.becomeFirstResponder()
        } else {
            canvasView.resignFirstResponder()
            saveCurrentCanvasToMemory()
        }
    }

    @objc private func didTapSave() {
        saveAnnotationsToDisk(showAlert: true)
    }

    private func saveAnnotationsToDisk(showAlert: Bool) {
        saveCurrentCanvasToMemory()
        guard let doc = pdfDocument else { return }

        // Render PencilKit ink overlays onto corresponding PDF pages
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
        DocumentRouter.shared.presentOpenInExternalApp(url: fileURL, from: self, sourceView: topBar)
    }

    @objc private func didTapClose() {
        if !pageDrawings.isEmpty || !canvasView.drawing.strokes.isEmpty {
            saveAnnotationsToDisk(showAlert: false)
        }
        dismiss(animated: true)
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
