//
//  QuickNoteEditorViewController.swift
//  DeskOS
//
//  Clean, ultra-fast Markdown & plain-text note editor.
//

import UIKit

final class QuickNoteEditorViewController: UIViewController, UITextViewDelegate {

    private let fileURL: URL
    private let topBar = UIView()
    private let titleLabel = UILabel()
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
        view.backgroundColor = DeskTheme.windowBodyBackground
        setupUI()
        loadContent()
    }

    private func setupUI() {
        topBar.backgroundColor = DeskTheme.windowChromeBackground
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)

        let closeBtn = UIButton(type: .system)
        closeBtn.setTitle("完成", for: .normal)
        closeBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        closeBtn.setTitleColor(DeskTheme.accentColor, for: .normal)
        closeBtn.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)
        closeBtn.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.text = fileURL.lastPathComponent
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = DeskTheme.primaryText
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        wordCountLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        wordCountLabel.textColor = DeskTheme.secondaryText
        wordCountLabel.translatesAutoresizingMaskIntoConstraints = false

        let shareBtn = UIButton(type: .system)
        shareBtn.setImage(UIImage(systemName: "arrow.up.forward.app"), for: .normal)
        shareBtn.tintColor = DeskTheme.primaryText
        shareBtn.addTarget(self, action: #selector(didTapOpenExternal), for: .touchUpInside)
        shareBtn.translatesAutoresizingMaskIntoConstraints = false

        topBar.addSubview(closeBtn)
        topBar.addSubview(titleLabel)
        topBar.addSubview(wordCountLabel)
        topBar.addSubview(shareBtn)

        textView.backgroundColor = .clear
        textView.font = .systemFont(ofSize: 16)
        textView.textColor = DeskTheme.primaryText
        textView.textContainerInset = UIEdgeInsets(top: 20, left: 24, bottom: 24, right: 24)
        textView.keyboardAppearance = .dark
        textView.delegate = self
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(textView)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 46),

            closeBtn.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 16),
            closeBtn.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            titleLabel.centerXAnchor.constraint(equalTo: topBar.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            shareBtn.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -16),
            shareBtn.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            wordCountLabel.trailingAnchor.constraint(equalTo: shareBtn.leadingAnchor, constant: -14),
            wordCountLabel.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            textView.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func loadContent() {
        let content = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        textView.text = content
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
        DocumentRouter.shared.presentOpenInExternalApp(url: fileURL, from: self, sourceView: topBar)
    }

    @objc private func didTapClose() {
        saveContent()
        dismiss(animated: true)
    }
}
