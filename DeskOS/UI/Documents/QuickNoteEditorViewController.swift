//
//  QuickNoteEditorViewController.swift
//  DeskOS
//
//  Clean Markdown & plain-text note editor inside a macOS floating/maximizable/shrinkable window.
//

import UIKit

final class QuickNoteEditorViewController: DeskFloatingWindowViewController, UITextViewDelegate {

    private let fileURL: URL
    private let wordCountLabel = UILabel()
    private let textView = UITextView()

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
        setupEditorUI()
        loadContent()
    }

    private func setupEditorUI() {
        wordCountLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        wordCountLabel.textColor = DeskTheme.secondaryText
        wordCountLabel.translatesAutoresizingMaskIntoConstraints = false

        let shareBtn = UIButton(type: .system)
        shareBtn.setImage(UIImage(systemName: "arrow.up.forward.app"), for: .normal)
        shareBtn.tintColor = DeskTheme.primaryText
        shareBtn.addTarget(self, action: #selector(didTapOpenExternal), for: .touchUpInside)
        shareBtn.translatesAutoresizingMaskIntoConstraints = false

        titleBar.addSubview(wordCountLabel)
        titleBar.addSubview(shareBtn)

        textView.backgroundColor = .clear
        textView.font = .systemFont(ofSize: 16)
        textView.textColor = DeskTheme.primaryText
        textView.textContainerInset = UIEdgeInsets(top: 18, left: 22, bottom: 22, right: 22)
        textView.keyboardAppearance = .dark
        textView.delegate = self
        textView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(textView)

        NSLayoutConstraint.activate([
            shareBtn.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor, constant: -148),
            shareBtn.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            wordCountLabel.trailingAnchor.constraint(equalTo: shareBtn.leadingAnchor, constant: -12),
            wordCountLabel.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),

            textView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            textView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor)
        ])
        wordCountLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        pinTitleTrailing(to: wordCountLabel.leadingAnchor, constant: -10)
    }

    private func loadContent() {
        textView.text = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        updateWordCount()
    }

    private func saveContent() {
        try? textView.text.write(to: fileURL, atomically: true, encoding: .utf8)
    }

    private func updateWordCount() {
        wordCountLabel.text = "\(textView.text.count) 字"
    }

    func textViewDidChange(_ textView: UITextView) {
        updateWordCount()
        saveContent()
    }

    @objc private func didTapOpenExternal() {
        saveContent()
        DocumentRouter.shared.presentOpenInExternalApp(url: fileURL, from: self, sourceView: titleBar)
    }

    override func windowWillClose() {
        saveContent()
    }
}
