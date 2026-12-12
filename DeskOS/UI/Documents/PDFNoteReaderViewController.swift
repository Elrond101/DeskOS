//
//  PDFNoteReaderViewController.swift
//  DeskOS
//
//  Smooth continuous-scroll PDFKit + PencilKit reader & annotator:
//  - Respects PKToolPicker "Draw with Finger" toggle (canvasView.drawingPolicy = .default)
//  - Mutually exclusive 2-finger pinch zoom vs 2-finger pan (no accidental scroll while zooming)
//  - Editable vector sidecar saving (annotations stay 100% erasable & editable after saving & reopening!)
//  - Lasso Selection Tool with interactive drag-to-move & pinch/button scale on selected strokes
//  - Export flattened annotated PDF copy ("导出批注版")
//

import UIKit
import PDFKit
import PencilKit

/// Persistent JSON file store for PDF reading positions.
private final class DeskPDFProgressStore {
    static let shared = DeskPDFProgressStore()
    private var cache: [String: Int] = [:]

    private var storeURL: URL {
        DeskFileManager.shared.metaRootURL.appendingPathComponent("pdf_reading_progress.json")
    }

    private init() { load() }

    private func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let dict = try? JSONDecoder().decode([String: Int].self, from: data) else { return }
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

/// Persistent editable PencilKit vector annotation store (keeps strokes erasable & editable forever).
private final class DeskPDFAnnotationStore {
    static let shared = DeskPDFAnnotationStore()

    private func sidecarURL(for pdfURL: URL) -> URL {
        let safeName = pdfURL.lastPathComponent.replacingOccurrences(of: "/", with: "_")
        return DeskFileManager.shared.annotationsURL.appendingPathComponent("\(safeName).pkjson")
    }

    func loadDrawings(for pdfURL: URL) -> [Int: PKDrawing] {
        guard let data = try? Data(contentsOf: sidecarURL(for: pdfURL)),
              let raw = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        var result: [Int: PKDrawing] = [:]
        for (k, b64) in raw {
            if let pageIdx = Int(k),
               let d = Data(base64Encoded: b64),
               let drawing = try? PKDrawing(data: d) {
                result[pageIdx] = drawing
            }
        }
        return result
    }

    func saveDrawings(_ drawings: [Int: PKDrawing], for pdfURL: URL) {
        var encoded: [String: String] = [:]
        for (pageIdx, drawing) in drawings where !drawing.strokes.isEmpty {
            encoded["\(pageIdx)"] = drawing.dataRepresentation().base64EncodedString()
        }
        if let data = try? JSONEncoder().encode(encoded) {
            try? data.write(to: sidecarURL(for: pdfURL), options: .atomic)
        }
    }
}

final class PDFNoteReaderViewController: DeskFloatingWindowViewController, UIGestureRecognizerDelegate, PKCanvasViewDelegate {

    private let fileURL: URL
    private let pageLabel = UILabel()
    private let layoutModeButton = UIButton(type: .system)
    private let annotateButton = UIButton(type: .system)
    private let lassoButton = UIButton(type: .system)
    private let pdfView = PDFView()
    private let canvasView = PKCanvasView()
    private let lassoOverlay = LassoScaleOverlayView()
    private let toolPicker = PKToolPicker()

    // Compact floating Pen Width & Palm-Rejection Lock bar (visible in annotation mode)
    private let penToolbar = UIView()
    private let widthSlider = UISlider()
    private let widthValueLabel = UILabel()
    private let widthPreviewDot = UIView()
    private let palmLockButton = UIButton(type: .system)

    private var pdfDocument: PDFDocument?
    private var isAnnotating = false
    private var isLassoMode = false
    private var isPalmLocked = false
    private var isDualPage = false
    private var isRestoringPosition = true
    private var didScheduleRestore = false
    private var pendingRestorePageIndex: Int = 0
    private var currentPageIndex: Int = 0
    private var pageDrawings: [Int: PKDrawing] = [:]

    private var pinchStartScale: CGFloat = 1.0
    private var panStartOffset: CGPoint = .zero
    private var isPinching = false
    private var lastStrokeEndTime: CFTimeInterval = 0
    private var pinchGesture: UIPinchGestureRecognizer!
    private var twoFingerPanGesture: UIPanGestureRecognizer!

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
        if isRestoringPosition && !didScheduleRestore && pdfView.bounds.height > 100, let doc = pdfDocument {
            didScheduleRestore = true
            let targetIndex = pendingRestorePageIndex
            if targetIndex > 0, targetIndex < doc.pageCount, let targetPage = doc.page(at: targetIndex) {
                currentPageIndex = targetIndex
                pdfView.go(to: targetPage)
                canvasView.drawing = pageDrawings[currentPageIndex] ?? PKDrawing()
                updatePageIndicator()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                    guard let self = self else { return }
                    self.pdfView.go(to: targetPage)
                    self.currentPageIndex = targetIndex
                    self.canvasView.drawing = self.pageDrawings[targetIndex] ?? PKDrawing()
                    self.updatePageIndicator()
                    self.isRestoringPosition = false
                }
            } else {
                isRestoringPosition = false
                canvasView.drawing = pageDrawings[currentPageIndex] ?? PKDrawing()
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

        lassoButton.setImage(UIImage(systemName: "lasso"), for: .normal)
        lassoButton.setTitle(" 套索缩放", for: .normal)
        lassoButton.titleLabel?.font = .systemFont(ofSize: 12.5, weight: .medium)
        lassoButton.tintColor = DeskTheme.primaryText
        lassoButton.isHidden = true
        lassoButton.addTarget(self, action: #selector(didToggleLassoMode), for: .touchUpInside)

        let saveBtn = UIButton(type: .system)
        saveBtn.setTitle("保存", for: .normal)
        saveBtn.titleLabel?.font = .systemFont(ofSize: 12.5, weight: .semibold)
        saveBtn.tintColor = DeskTheme.accentColor
        saveBtn.addTarget(self, action: #selector(didTapSave), for: .touchUpInside)

        let exportBtn = UIButton(type: .system)
        exportBtn.setImage(UIImage(systemName: "square.and.arrow.up", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)), for: .normal)
        exportBtn.setTitle(" 导出", for: .normal)
        exportBtn.titleLabel?.font = .systemFont(ofSize: 12.5, weight: .medium)
        exportBtn.tintColor = DeskTheme.primaryText
        exportBtn.addTarget(self, action: #selector(didTapExportAnnotated), for: .touchUpInside)

        let rightStack = UIStackView(arrangedSubviews: [pageLabel, layoutModeButton, annotateButton, lassoButton, saveBtn, exportBtn])
        rightStack.axis = .horizontal
        rightStack.spacing = 9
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

        // IMPORTANT: Use .default drawingPolicy so PKToolPicker's "Draw with Finger" toggle is strictly obeyed!
        canvasView.backgroundColor = .clear
        canvasView.isOpaque = false
        canvasView.drawingPolicy = .default
        canvasView.isUserInteractionEnabled = false
        canvasView.delegate = self
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(canvasView)

        toolPicker.showsDrawingPolicyControls = true

        // Mutually exclusive 2-finger pinch zoom vs 2-finger pan with strict Palm Rejection & zero stroke lead-in delay
        pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handleAnnotationPinch(_:)))
        pinchGesture.delaysTouchesBegan = false
        pinchGesture.delaysTouchesEnded = false
        pinchGesture.cancelsTouchesInView = false
        pinchGesture.delegate = self
        canvasView.addGestureRecognizer(pinchGesture)

        twoFingerPanGesture = UIPanGestureRecognizer(target: self, action: #selector(handleAnnotationTwoFingerPan(_:)))
        twoFingerPanGesture.minimumNumberOfTouches = 2
        twoFingerPanGesture.maximumNumberOfTouches = 2
        twoFingerPanGesture.delaysTouchesBegan = false
        twoFingerPanGesture.delaysTouchesEnded = false
        twoFingerPanGesture.cancelsTouchesInView = false
        twoFingerPanGesture.delegate = self
        canvasView.addGestureRecognizer(twoFingerPanGesture)

        // Custom Lasso selection & scale overlay
        lassoOverlay.isHidden = true
        lassoOverlay.translatesAutoresizingMaskIntoConstraints = false
        lassoOverlay.onRequestDrawing = { [weak self] in
            self?.canvasView.drawing ?? PKDrawing()
        }
        lassoOverlay.onApplyTransformedDrawing = { [weak self] updatedDrawing in
            guard let self = self else { return }
            self.canvasView.drawing = updatedDrawing
            self.pageDrawings[self.currentPageIndex] = updatedDrawing
        }
        contentContainer.addSubview(lassoOverlay)

        setupPenWidthAndPalmBar()

        NSLayoutConstraint.activate([
            pdfView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            pdfView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            pdfView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),

            canvasView.topAnchor.constraint(equalTo: pdfView.topAnchor),
            canvasView.leadingAnchor.constraint(equalTo: pdfView.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: pdfView.trailingAnchor),
            canvasView.bottomAnchor.constraint(equalTo: pdfView.bottomAnchor),

            lassoOverlay.topAnchor.constraint(equalTo: pdfView.topAnchor),
            lassoOverlay.leadingAnchor.constraint(equalTo: pdfView.leadingAnchor),
            lassoOverlay.trailingAnchor.constraint(equalTo: pdfView.trailingAnchor),
            lassoOverlay.bottomAnchor.constraint(equalTo: pdfView.bottomAnchor),

            penToolbar.topAnchor.constraint(equalTo: contentContainer.topAnchor, constant: 10),
            penToolbar.centerXAnchor.constraint(equalTo: contentContainer.centerXAnchor),
            penToolbar.heightAnchor.constraint(equalToConstant: 40)
        ])

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(pdfPageDidChange),
            name: .PDFViewPageChanged,
            object: pdfView
        )
    }

    private func setupPenWidthAndPalmBar() {
        penToolbar.backgroundColor = UIColor(red: 0.11, green: 0.13, blue: 0.18, alpha: 0.92)
        penToolbar.layer.cornerRadius = 20
        penToolbar.layer.cornerCurve = .continuous
        penToolbar.layer.borderWidth = 0.8
        penToolbar.layer.borderColor = UIColor(white: 1.0, alpha: 0.18).cgColor
        penToolbar.isHidden = true
        penToolbar.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(penToolbar)

        let titleLbl = UILabel()
        titleLbl.text = "笔粗"
        titleLbl.font = .systemFont(ofSize: 12, weight: .semibold)
        titleLbl.textColor = DeskTheme.secondaryText

        widthPreviewDot.backgroundColor = .white
        widthPreviewDot.layer.cornerRadius = 3
        widthPreviewDot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthPreviewDot.widthAnchor.constraint(equalToConstant: 12),
            widthPreviewDot.heightAnchor.constraint(equalToConstant: 12)
        ])

        widthSlider.minimumValue = 1.0
        widthSlider.maximumValue = 22.0
        widthSlider.value = 3.5
        widthSlider.tintColor = DeskTheme.accentColor
        widthSlider.addTarget(self, action: #selector(penWidthSliderChanged(_:)), for: .valueChanged)
        widthSlider.translatesAutoresizingMaskIntoConstraints = false
        widthSlider.widthAnchor.constraint(equalToConstant: 120).isActive = true

        widthValueLabel.text = "3.5"
        widthValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        widthValueLabel.textColor = DeskTheme.primaryText
        widthValueLabel.widthAnchor.constraint(equalToConstant: 30).isActive = true

        let fineBtn = makePresetWidthButton("细", width: 2.0)
        let medBtn = makePresetWidthButton("中", width: 5.0)
        let boldBtn = makePresetWidthButton("粗", width: 10.0)

        let divider = UIView()
        divider.backgroundColor = UIColor(white: 1.0, alpha: 0.22)
        divider.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            divider.widthAnchor.constraint(equalToConstant: 1),
            divider.heightAnchor.constraint(equalToConstant: 20)
        ])

        palmLockButton.setImage(UIImage(systemName: "hand.raised"), for: .normal)
        palmLockButton.setTitle(" 防误触锁", for: .normal)
        palmLockButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        palmLockButton.tintColor = DeskTheme.primaryText
        palmLockButton.addTarget(self, action: #selector(didTogglePalmLock), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [titleLbl, widthPreviewDot, widthSlider, widthValueLabel, fineBtn, medBtn, boldBtn, divider, palmLockButton])
        stack.axis = .horizontal
        stack.spacing = 8
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        penToolbar.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: penToolbar.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: penToolbar.trailingAnchor, constant: -14),
            stack.centerYAnchor.constraint(equalTo: penToolbar.centerYAnchor)
        ])
    }

    private func makePresetWidthButton(_ title: String, width: CGFloat) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        btn.setTitleColor(DeskTheme.primaryText, for: .normal)
        btn.backgroundColor = UIColor(white: 1.0, alpha: 0.10)
        btn.layer.cornerRadius = 7
        btn.contentEdgeInsets = UIEdgeInsets(top: 3, left: 7, bottom: 3, right: 7)
        btn.tag = Int(width * 10)
        btn.addTarget(self, action: #selector(didTapPresetWidth(_:)), for: .touchUpInside)
        return btn
    }

    @objc private func didTapPresetWidth(_ sender: UIButton) {
        let w = CGFloat(sender.tag) / 10.0
        widthSlider.value = Float(w)
        applyPenWidth(w)
    }

    @objc private func penWidthSliderChanged(_ sender: UISlider) {
        applyPenWidth(CGFloat(sender.value))
    }

    private func applyPenWidth(_ width: CGFloat) {
        widthValueLabel.text = String(format: "%.1f", width)
        let dotScale = max(0.35, min(1.35, width / 12.0))
        widthPreviewDot.transform = CGAffineTransform(scaleX: dotScale, y: dotScale)

        let currentTool = toolPicker.selectedTool
        if let inking = currentTool as? PKInkingTool {
            let updated = PKInkingTool(inking.inkType, color: inking.color, width: width)
            canvasView.tool = updated
            toolPicker.selectedTool = updated
            widthPreviewDot.backgroundColor = inking.color
        } else {
            let updated = PKInkingTool(.pen, color: .systemBlue, width: width)
            canvasView.tool = updated
            toolPicker.selectedTool = updated
            widthPreviewDot.backgroundColor = .systemBlue
        }
    }

    @objc private func didTogglePalmLock() {
        isPalmLocked.toggle()
        palmLockButton.setImage(UIImage(systemName: isPalmLocked ? "lock.fill" : "hand.raised"), for: .normal)
        palmLockButton.setTitle(isPalmLocked ? " 已锁定画面" : " 防误触锁", for: .normal)
        palmLockButton.tintColor = isPalmLocked ? UIColor(red: 1.0, green: 0.78, blue: 0.24, alpha: 1.0) : DeskTheme.primaryText
    }

    // MARK: - PKCanvasViewDelegate (Track active writing for Palm Rejection cooldown)
    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        lastStrokeEndTime = CACurrentMediaTime() + 10.0
    }

    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
        lastStrokeEndTime = CACurrentMediaTime()
    }

    private func loadDocument() {
        isRestoringPosition = true
        pendingRestorePageIndex = DeskPDFProgressStore.shared.savedPage(for: fileURL)
        pageDrawings = DeskPDFAnnotationStore.shared.loadDrawings(for: fileURL)

        guard let doc = PDFDocument(url: fileURL) else {
            isRestoringPosition = false
            return
        }
        self.pdfDocument = doc
        pdfView.document = doc
        currentPageIndex = min(pendingRestorePageIndex, max(0, doc.pageCount - 1))
        canvasView.drawing = pageDrawings[currentPageIndex] ?? PKDrawing()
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
        saveCurrentCanvasToMemory()
        if let doc = pdfDocument, let page = pdfView.currentPage {
            currentPageIndex = doc.index(for: page)
            DeskPDFProgressStore.shared.savePage(currentPageIndex, for: fileURL)
        }
        canvasView.drawing = pageDrawings[currentPageIndex] ?? PKDrawing()
        updatePageIndicator()
    }

    private func saveCurrentCanvasToMemory() {
        pageDrawings[currentPageIndex] = canvasView.drawing
    }

    private func updatePageIndicator() {
        let total = pdfDocument?.pageCount ?? 0
        pageLabel.text = total > 0 ? "\(currentPageIndex + 1) / \(total)" : "0 / 0"
    }

    // MARK: - Mutually Exclusive 2-Finger Zoom vs Pan During Annotation
    private func pdfInternalScrollView() -> UIScrollView? {
        for sub in pdfView.subviews {
            if let sv = sub as? UIScrollView { return sv }
        }
        return nil
    }

    @objc private func handleAnnotationPinch(_ gesture: UIPinchGestureRecognizer) {
        guard isAnnotating && !isLassoMode && !isPalmLocked else { return }
        switch gesture.state {
        case .began:
            isPinching = true
            pinchStartScale = pdfView.scaleFactor
        case .changed:
            let minScale = max(0.3, pdfView.minScaleFactor)
            let maxScale = max(4.0, pdfView.maxScaleFactor)
            let target = min(max(pinchStartScale * gesture.scale, minScale), maxScale)
            pdfView.scaleFactor = target
        case .ended, .cancelled, .failed:
            isPinching = false
        default:
            break
        }
    }

    @objc private func handleAnnotationTwoFingerPan(_ gesture: UIPanGestureRecognizer) {
        // Strictly block page scrolling while pinching or when Palm Lock is active!
        guard isAnnotating && !isLassoMode && !isPinching && !isPalmLocked, let sv = pdfInternalScrollView() else { return }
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

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer === pinchGesture || gestureRecognizer === twoFingerPanGesture {
            // Hard Palm Lock disables all 2-finger zoom/pan completely while writing
            if isPalmLocked || isLassoMode { return false }
            // Never let Apple Pencil / stylus touches trigger pinch or pan (prevents dropped stroke start!)
            if touch.type == .pencil { return false }
            // Palm rejection: reject large palm/wrist contact areas (normal fingertip radius is ~15-24pt)
            if touch.majorRadius > 32.0 { return false }
            // Reject zoom/pan during active writing or within 0.45s after lifting the pen
            let drawState = canvasView.drawingGestureRecognizer.state
            if drawState == .began || drawState == .changed { return false }
            if CACurrentMediaTime() - lastStrokeEndTime < 0.45 { return false }
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // Never allow pinch zoom and 2-finger pan to fire simultaneously
        return false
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
        if !isAnnotating {
            setLassoMode(false)
        }
        lassoButton.isHidden = !isAnnotating
        penToolbar.isHidden = !isAnnotating
        canvasView.isUserInteractionEnabled = isAnnotating
        // Disable pdfView's own gesture competition during annotation so stroke lead-in is never dropped!
        pdfView.isUserInteractionEnabled = !isAnnotating
        annotateButton.tintColor = isAnnotating ? DeskTheme.accentColor : DeskTheme.primaryText
        toolPicker.setVisible(isAnnotating, forFirstResponder: canvasView)
        toolPicker.addObserver(canvasView)

        if isAnnotating {
            canvasView.drawing = pageDrawings[currentPageIndex] ?? PKDrawing()
            canvasView.becomeFirstResponder()
        } else {
            canvasView.resignFirstResponder()
            saveCurrentCanvasToMemory()
            DeskPDFAnnotationStore.shared.saveDrawings(pageDrawings, for: fileURL)
        }
    }

    @objc private func didToggleLassoMode() {
        setLassoMode(!isLassoMode)
    }

    private func setLassoMode(_ enabled: Bool) {
        isLassoMode = enabled
        lassoButton.tintColor = enabled ? DeskTheme.accentColor : DeskTheme.primaryText
        lassoOverlay.isHidden = !enabled
        if !enabled {
            lassoOverlay.clearSelection()
        }
    }

    @objc private func didTapSave() {
        saveCurrentCanvasToMemory()
        // Save as editable PencilKit vector data so all strokes remain 100% erasable & editable forever!
        DeskPDFAnnotationStore.shared.saveDrawings(pageDrawings, for: fileURL)
        let alert = UIAlertController(title: "已保存可编辑批注", message: "所有笔迹已保存为可编辑矢量图层，下次打开仍可随时擦除、修改或套索缩放。如需导出给他人查看，请点击「导出」。", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default))
        present(alert, animated: true)
    }

    @objc private func didTapExportAnnotated() {
        saveCurrentCanvasToMemory()
        DeskPDFAnnotationStore.shared.saveDrawings(pageDrawings, for: fileURL)

        // Create a fresh flattened copy ONLY for exporting/downloading without destroying editable strokes
        guard let exportDoc = PDFDocument(url: fileURL) else { return }
        for (pageIndex, drawing) in pageDrawings where !drawing.strokes.isEmpty {
            guard let page = exportDoc.page(at: pageIndex) else { continue }
            let pageBounds = page.bounds(for: .mediaBox)
            let pageRectInCanvas = pdfView.convert(pageBounds, from: page)
            let renderRect = (pageRectInCanvas.width > 10 && pageRectInCanvas.height > 10)
                ? pageRectInCanvas
                : canvasView.bounds
            guard renderRect.width > 0 && renderRect.height > 0 else { continue }
            let renderedInk = drawing.image(from: renderRect, scale: 2.0)
            page.addAnnotation(InkOverlayAnnotation(bounds: pageBounds, image: renderedInk))
        }

        let baseName = fileURL.deletingPathExtension().lastPathComponent
        let tempExportURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(baseName)_已批注.pdf")
        try? FileManager.default.removeItem(at: tempExportURL)
        exportDoc.write(to: tempExportURL)

        let picker = UIDocumentPickerViewController(forExporting: [tempExportURL], asCopy: true)
        present(picker, animated: true)
    }

    override func windowWillClose() {
        persistCurrentPage()
        saveCurrentCanvasToMemory()
        DeskPDFAnnotationStore.shared.saveDrawings(pageDrawings, for: fileURL)
    }
}

/// Interactive Lasso Selection & Vector Transform Overlay:
/// Circle any strokes to select them, then drag to move or pinch / tap +/- to scale selected strokes!
private final class LassoScaleOverlayView: UIView {

    var onRequestDrawing: (() -> PKDrawing)?
    var onApplyTransformedDrawing: ((PKDrawing) -> Void)?

    private let lassoLayer = CAShapeLayer()
    private let selectionBoxLayer = CAShapeLayer()
    private let actionBar = UIStackView()

    private var lassoPoints: [CGPoint] = []
    private var selectedIndices: [Int] = []
    private var selectionBounds: CGRect = .zero
    private var baseDrawingForTransform: PKDrawing?
    private var isDraggingSelection = false
    private var dragStartPoint: CGPoint = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        lassoLayer.strokeColor = DeskTheme.accentColor.cgColor
        lassoLayer.fillColor = DeskTheme.accentColor.withAlphaComponent(0.12).cgColor
        lassoLayer.lineWidth = 2.0
        lassoLayer.lineDashPattern = [6, 4]
        layer.addSublayer(lassoLayer)

        selectionBoxLayer.strokeColor = DeskTheme.accentColor.cgColor
        selectionBoxLayer.fillColor = DeskTheme.accentColor.withAlphaComponent(0.08).cgColor
        selectionBoxLayer.lineWidth = 1.8
        selectionBoxLayer.lineDashPattern = [5, 3]
        layer.addSublayer(selectionBoxLayer)

        let scaleUpBtn = makePillButton("放大 +", action: #selector(didTapScaleUp))
        let scaleDownBtn = makePillButton("缩小 -", action: #selector(didTapScaleDown))
        let deleteBtn = makePillButton("删除", tint: UIColor(red: 1.0, green: 0.4, blue: 0.38, alpha: 1), action: #selector(didTapDeleteSelected))
        let clearBtn = makePillButton("取消选区", action: #selector(didTapClear))

        actionBar.axis = .horizontal
        actionBar.spacing = 8
        actionBar.alignment = .center
        actionBar.isHidden = true
        actionBar.backgroundColor = UIColor(red: 0.11, green: 0.13, blue: 0.18, alpha: 0.94)
        actionBar.layer.cornerRadius = 12
        actionBar.layoutMargins = UIEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
        actionBar.isLayoutMarginsRelativeArrangement = true
        [scaleUpBtn, scaleDownBtn, deleteBtn, clearBtn].forEach { actionBar.addArrangedSubview($0) }
        addSubview(actionBar)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handleSelectionPinch(_:)))
        addGestureRecognizer(pinch)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func makePillButton(_ title: String, tint: UIColor = .white, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.setTitleColor(tint, for: .normal)
        btn.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }

    func clearSelection() {
        lassoPoints.removeAll()
        selectedIndices.removeAll()
        selectionBounds = .zero
        lassoLayer.path = nil
        selectionBoxLayer.path = nil
        actionBar.isHidden = true
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pt = touches.first?.location(in: self) else { return }
        if !selectedIndices.isEmpty && selectionBounds.insetBy(dx: -16, dy: -16).contains(pt) {
            isDraggingSelection = true
            dragStartPoint = pt
            baseDrawingForTransform = onRequestDrawing?()
            return
        }
        clearSelection()
        isDraggingSelection = false
        lassoPoints = [pt]
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pt = touches.first?.location(in: self) else { return }
        if isDraggingSelection, let base = baseDrawingForTransform {
            let dx = pt.x - dragStartPoint.x
            let dy = pt.y - dragStartPoint.y
            let transform = CGAffineTransform(translationX: dx, y: dy)
            applyTransform(transform, to: base)
            updateSelectionBox(selectionBounds.offsetBy(dx: dx, dy: dy))
            return
        }
        lassoPoints.append(pt)
        let path = UIBezierPath()
        for (i, p) in lassoPoints.enumerated() {
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        lassoLayer.path = path.cgPath
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if isDraggingSelection {
            isDraggingSelection = false
            recomputeSelectionBounds()
            return
        }
        lassoLayer.path = nil
        guard lassoPoints.count > 3, let drawing = onRequestDrawing?() else { return }

        let lassoPath = UIBezierPath()
        for (i, p) in lassoPoints.enumerated() {
            if i == 0 { lassoPath.move(to: p) } else { lassoPath.addLine(to: p) }
        }
        lassoPath.close()
        let lassoBounds = lassoPath.bounds

        var matched: [Int] = []
        var unionRect = CGRect.null
        for (idx, stroke) in drawing.strokes.enumerated() {
            let r = stroke.renderBounds
            if lassoBounds.intersects(r) && (lassoPath.contains(CGPoint(x: r.midX, y: r.midY)) || lassoBounds.contains(r)) {
                matched.append(idx)
                unionRect = unionRect.union(r)
            }
        }
        if !matched.isEmpty && !unionRect.isNull {
            selectedIndices = matched
            selectionBounds = unionRect
            updateSelectionBox(unionRect)
        }
    }

    @objc private func handleSelectionPinch(_ gesture: UIPinchGestureRecognizer) {
        guard !selectedIndices.isEmpty else { return }
        switch gesture.state {
        case .began:
            baseDrawingForTransform = onRequestDrawing?()
        case .changed:
            guard let base = baseDrawingForTransform else { return }
            let s = min(max(gesture.scale, 0.35), 3.0)
            let center = CGPoint(x: selectionBounds.midX, y: selectionBounds.midY)
            let t = CGAffineTransform(translationX: center.x, y: center.y)
                .scaledBy(x: s, y: s)
                .translatedBy(x: -center.x, y: -center.y)
            applyTransform(t, to: base)
        case .ended, .cancelled:
            recomputeSelectionBounds()
        default:
            break
        }
    }

    @objc private func didTapScaleUp() { scaleSelected(by: 1.18) }
    @objc private func didTapScaleDown() { scaleSelected(by: 0.85) }
    @objc private func didTapClear() { clearSelection() }

    @objc private func didTapDeleteSelected() {
        guard !selectedIndices.isEmpty, let drawing = onRequestDrawing?() else { return }
        let removeSet = Set(selectedIndices)
        let remaining = drawing.strokes.enumerated().compactMap { removeSet.contains($0.offset) ? nil : $0.element }
        onApplyTransformedDrawing?(PKDrawing(strokes: remaining))
        clearSelection()
    }

    private func scaleSelected(by factor: CGFloat) {
        guard !selectedIndices.isEmpty, let drawing = onRequestDrawing?() else { return }
        let center = CGPoint(x: selectionBounds.midX, y: selectionBounds.midY)
        let t = CGAffineTransform(translationX: center.x, y: center.y)
            .scaledBy(x: factor, y: factor)
            .translatedBy(x: -center.x, y: -center.y)
        applyTransform(t, to: drawing)
        recomputeSelectionBounds()
    }

    private func applyTransform(_ transform: CGAffineTransform, to baseDrawing: PKDrawing) {
        var strokes = baseDrawing.strokes
        for idx in selectedIndices where idx < strokes.count {
            var s = strokes[idx]
            s.transform = s.transform.concatenating(transform)
            strokes[idx] = s
        }
        onApplyTransformedDrawing?(PKDrawing(strokes: strokes))
    }

    private func recomputeSelectionBounds() {
        guard let drawing = onRequestDrawing?() else { return }
        var unionRect = CGRect.null
        for idx in selectedIndices where idx < drawing.strokes.count {
            unionRect = unionRect.union(drawing.strokes[idx].renderBounds)
        }
        if !unionRect.isNull {
            selectionBounds = unionRect
            updateSelectionBox(unionRect)
        }
    }

    private func updateSelectionBox(_ rect: CGRect) {
        let padded = rect.insetBy(dx: -8, dy: -8)
        selectionBoxLayer.path = UIBezierPath(roundedRect: padded, cornerRadius: 8).cgPath
        actionBar.isHidden = false
        let barSize = actionBar.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        let barX = min(max(12, padded.midX - barSize.width / 2), max(12, bounds.width - barSize.width - 12))
        let barY = max(12, padded.minY - barSize.height - 10)
        actionBar.frame = CGRect(origin: CGPoint(x: barX, y: barY), size: barSize)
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
