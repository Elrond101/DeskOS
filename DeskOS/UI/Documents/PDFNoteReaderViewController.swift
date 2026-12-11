//
//  PDFNoteReaderViewController.swift
//  DeskOS
//
//  Smooth continuous-scroll PDFKit + PencilKit reader & annotator:
//  - File-backed JSON reading progress store (never overwritten by initial page-0 layout!)
//  - Single-page continuous & Dual-page side-by-side toggle
//  - Preserves continuous scroll layout when entering/exiting annotation mode
//  - 2-finger pinch zoom & 2-finger pan while annotating
//  - Save annotations in-place AND Export/Download annotated PDF copy
//

import UIKit
import PDFKit
import PencilKit

/// Persistent JSON file store for PDF reading positions (survives restarts & incremental app updates).
private final class DeskPDFProgressStore {
    static let shared = DeskPDFProgressStore()
    private var cache: [String: Int] = [:]

    private var storeURL: URL {
        DeskFileManager.shared.rootURL.appendingPathComponent("pdf_reading_progress.json")
    }

    private init() {
        load()
    }

    private func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let dict = try? JSONDecoder().decode([String: Int].self, from: data) else {
            return
        }
        cache = dict
    }

    func savedPage(for fileURL: URL) -> Int {
        cache[fileURL.lastPathComponent] ?? 0
    }

    func savePage(_ pageIndex: Int, for fileURL: URL) {
        cache[fileURL.lastPathComponent] = pageIndex
        if let data = try? JSONEncoder().encode(cache) {
            try? data.write(to: storeURL, options: .atomic)
        }
    }
}

final class PDFNoteReaderViewController: DeskFloatingWindowViewController, UIGestureRecognizerDelegate {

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
    private var isRestoringPosition = true
    private var didScheduleRestore = false
    private var pendingRestorePageIndex: Int = 0
    private var currentPageIndex: Int = 0
    private var pageDrawings: [Int: PKDrawing] = [:]

    private var pinchStartScale: CGFloat = 1.0
    private var panStartOffset: CGPoint = .zero

    override var startsMaximized: Bool { true }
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
        setupToolbarControls()
        setupPDFAndCanvas()
        loadDocument()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Wait until PDFView actually has a real non-zero layout frame before restoring saved page!
        if isRestoringPosition && !didScheduleRestore && pdfView.bounds.height > 100, let doc = pdfDocument {
            didScheduleRestore = true
            let targetIndex = pendingRestorePageIndex
            if targetIndex > 0, targetIndex < doc.pageCount, let targetPage = doc.page(at: targetIndex) {
                currentPageIndex = targetIndex
                pdfView.go(to: targetPage)
                updatePageIndicator()
                // Re-apply once after PDFView finishes internal autoScales scroll layout
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                    guard let self = self else { return }
                    self.pdfView.go(to: targetPage)
                    self.currentPageIndex = targetIndex
                    self.updatePageIndicator()
                    self.isRestoringPosition = false
                }
            } else {
                isRestoringPosition = false
                updatePageIndicator()
            }
        }
    }

    private func setupToolbarControls() {
        pageLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        pageLabel.textColor = DeskTheme.secondaryText

        layoutModeButton.setImage(UIImage(systemName: "book"), for: .normal)
        layoutModeButton.setTitle(" 双页", for: .normal)
        layoutModeButton.titleLabel?.font = .systemFont(ofSize: 12.5, weight: .medium)
        layoutModeButton.tintColor = DeskTheme.primaryText
        layoutModeButton.addTarget(self, action: #selector(didToggleDualPage), for: .touchUpInside)

        annotateButton.setImage(UIImage(systemName: "pencil.tip.crop.circle"), for: .normal)
        annotateButton.setTitle(" 批注", for: .normal)
        annotateButton.titleLabel?.font = .systemFont(ofSize: 12.5, weight: .medium)
        annotateButton.tintColor = DeskTheme.primaryText
        annotateButton.addTarget(self, action: #selector(didToggleAnnotate), for: .touchUpInside)

        let saveBtn = UIButton(type: .system)
        saveBtn.setTitle("保存", for: .normal)
        saveBtn.titleLabel?.font = .systemFont(ofSize: 12.5, weight: .semibold)
        saveBtn.tintColor = DeskTheme.accentColor
        saveBtn.addTarget(self, action: #selector(didTapSave), for: .touchUpInside)

        let exportBtn = UIButton(type: .system)
        exportBtn.setImage(UIImage(systemName: "square.and.arrow.up", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)), for: .normal)
        exportBtn.setTitle(" 导出批注版", for: .normal)
        exportBtn.titleLabel?.font = .systemFont(ofSize: 12.5, weight: .medium)
        exportBtn.tintColor = DeskTheme.primaryText
        exportBtn.addTarget(self, action: #selector(didTapExportAnnotated), for: .touchUpInside)

        let rightStack = UIStackView(arrangedSubviews: [pageLabel, layoutModeButton, annotateButton, saveBtn, exportBtn])
        rightStack.axis = .horizontal
        rightStack.spacing = 10
        rightStack.alignment = .center
        rightStack.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(rightStack)

        NSLayoutConstraint.activate([
            rightStack.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor, constant: -148),
            rightStack.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor)
        ])
        rightStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        pinTitleTrailing(to: rightStack.leadingAnchor, constant: -10)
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

        // Two-finger pinch zoom & two-finger pan while annotating
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handleAnnotationPinch(_:)))
        pinch.delegate = self
        canvasView.addGestureRecognizer(pinch)

        let twoFingerPan = UIPanGestureRecognizer(target: self, action: #selector(handleAnnotationTwoFingerPan(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        twoFingerPan.delegate = self
        canvasView.addGestureRecognizer(twoFingerPan)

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

    private func loadDocument() {
        // Read saved page BEFORE assigning pdfView.document so page-0 notification cannot overwrite it
        isRestoringPosition = true
        pendingRestorePageIndex = DeskPDFProgressStore.shared.savedPage(for: fileURL)

        guard let doc = PDFDocument(url: fileURL) else {
            isRestoringPosition = false
            return
        }
        self.pdfDocument = doc
        pdfView.document = doc
        currentPageIndex = min(pendingRestorePageIndex, max(0, doc.pageCount - 1))
        updatePageIndicator()
    }

    private func persistCurrentPage() {
        guard !isRestoringPosition else { return }
        if let doc = pdfDocument, let page = pdfView.currentPage {
            currentPageIndex = doc.index(for: page)
        }
        DeskPDFProgressStore.shared.savePage(currentPageIndex, for: fileURL)
    }

    @objc private func pdfPageDidChange() {
        guard !isRestoringPosition else { return }
        if isAnnotating {
            saveCurrentCanvasToMemory()
        }
        if let doc = pdfDocument, let page = pdfView.currentPage {
            currentPageIndex = doc.index(for: page)
            DeskPDFProgressStore.shared.savePage(currentPageIndex, for: fileURL)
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

    // MARK: - 2-Finger Zoom & Pan During Annotation
    private func pdfInternalScrollView() -> UIScrollView? {
        for sub in pdfView.subviews {
            if let sv = sub as? UIScrollView { return sv }
        }
        return nil
    }

    @objc private func handleAnnotationPinch(_ gesture: UIPinchGestureRecognizer) {
        guard isAnnotating else { return }
        switch gesture.state {
        case .began:
            pinchStartScale = pdfView.scaleFactor
        case .changed:
            let minScale = max(0.3, pdfView.minScaleFactor)
            let maxScale = max(4.0, pdfView.maxScaleFactor)
            let target = min(max(pinchStartScale * gesture.scale, minScale), maxScale)
            pdfView.scaleFactor = target
        default:
            break
        }
    }

    @objc private func handleAnnotationTwoFingerPan(_ gesture: UIPanGestureRecognizer) {
        guard isAnnotating, let sv = pdfInternalScrollView() else { return }
        switch gesture.state {
        case .began:
            panStartOffset = sv.contentOffset
        case .changed:
            let t = gesture.translation(in: canvasView)
            let maxX = max(0, sv.contentSize.width - sv.bounds.width)
            let maxY = max(0, sv.contentSize.height - sv.bounds.height)
            let newX = min(max(0, panStartOffset.x - t.x), maxX)
            let newY = min(max(0, panStartOffset.y - t.y), maxY)
            sv.contentOffset = CGPoint(x: newX, y: newY)
        default:
            break
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        let isPinchOrPan = (gestureRecognizer is UIPinchGestureRecognizer || gestureRecognizer is UIPanGestureRecognizer)
        let otherIsPinchOrPan = (otherGestureRecognizer is UIPinchGestureRecognizer || otherGestureRecognizer is UIPanGestureRecognizer)
        return isPinchOrPan && otherIsPinchOrPan
    }

    // MARK: - Toolbar Actions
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

        // Never alter pdfView.displayMode here so continuous / dual-page layout stays completely intact!
        if isAnnotating {
            canvasView.drawing = pageDrawings[currentPageIndex] ?? PKDrawing()
            canvasView.becomeFirstResponder()
        } else {
            canvasView.resignFirstResponder()
            saveCurrentCanvasToMemory()
        }
    }

    @objc private func didTapSave() {
        flattenDrawingsIntoDocument()
        pdfDocument?.write(to: fileURL)
        let alert = UIAlertController(title: "已保存到原文档", message: "所有手写与荧光笔批注已永久写入当前 PDF。如需下载副本，请点击「导出批注版」。", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }

    @objc private func didTapExportAnnotated() {
        flattenDrawingsIntoDocument()
        guard let doc = pdfDocument else { return }
        doc.write(to: fileURL)

        let baseName = fileURL.deletingPathExtension().lastPathComponent
        let tempExportURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(baseName)_已批注.pdf")
        try? FileManager.default.removeItem(at: tempExportURL)
        doc.write(to: tempExportURL)

        let picker = UIDocumentPickerViewController(forExporting: [tempExportURL], asCopy: true)
        present(picker, animated: true)
    }

    private func flattenDrawingsIntoDocument() {
        saveCurrentCanvasToMemory()
        guard let doc = pdfDocument else { return }

        for (pageIndex, drawing) in pageDrawings where !drawing.strokes.isEmpty {
            guard let page = doc.page(at: pageIndex) else { continue }
            let pageBounds = page.bounds(for: .mediaBox)
            let pageRectInCanvas = pdfView.convert(pageBounds, from: page)
            let renderRect = (pageRectInCanvas.width > 10 && pageRectInCanvas.height > 10)
                ? pageRectInCanvas
                : canvasView.bounds
            guard renderRect.width > 0 && renderRect.height > 0 else { continue }

            let renderedInk = drawing.image(from: renderRect, scale: 2.0)
            let annotation = InkOverlayAnnotation(bounds: pageBounds, image: renderedInk)
            page.addAnnotation(annotation)
        }

        pageDrawings.removeAll()
        canvasView.drawing = PKDrawing()
    }

    override func windowWillClose() {
        persistCurrentPage()
        if !pageDrawings.isEmpty || !canvasView.drawing.strokes.isEmpty {
            flattenDrawingsIntoDocument()
            pdfDocument?.write(to: fileURL)
        }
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
