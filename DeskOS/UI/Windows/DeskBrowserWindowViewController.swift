//
//  DeskBrowserWindowViewController.swift
//  DeskOS
//
//  Ultra-lightweight built-in WKWebView browser inside DeskFloatingWindowViewController:
//  - Full Minimize / Maximize / Shrunk Floating / Close controls
//  - Left/Right edge split-screen (e.g. Browser on Left + PDF/Notes on Right!)
//  - Back, Forward, Reload, URL / Search bar
//

import UIKit
import WebKit

final class DeskBrowserWindowViewController: DeskFloatingWindowViewController, UITextFieldDelegate, WKNavigationDelegate {

    private let urlField = UITextField()
    private let backBtn = UIButton(type: .system)
    private let forwardBtn = UIButton(type: .system)
    private let reloadBtn = UIButton(type: .system)
    private let webView: WKWebView

    override var startsMaximized: Bool { false }
    override var supportsSplitScreen: Bool { true }

    init(initialURL: String = "https://www.bing.com") {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init(nibName: nil, bundle: nil)
        if let url = URL(string: initialURL) {
            webView.load(URLRequest(url: url))
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        windowTitleLabel.isHidden = true
        setupBrowserChrome()
    }

    private func setupBrowserChrome() {
        let cfg = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        backBtn.setImage(UIImage(systemName: "chevron.left", withConfiguration: cfg), for: .normal)
        forwardBtn.setImage(UIImage(systemName: "chevron.right", withConfiguration: cfg), for: .normal)
        reloadBtn.setImage(UIImage(systemName: "arrow.clockwise", withConfiguration: cfg), for: .normal)

        for btn in [backBtn, forwardBtn, reloadBtn] {
            btn.tintColor = DeskTheme.primaryText
            btn.translatesAutoresizingMaskIntoConstraints = false
        }
        backBtn.addTarget(self, action: #selector(didTapBack), for: .touchUpInside)
        forwardBtn.addTarget(self, action: #selector(didTapForward), for: .touchUpInside)
        reloadBtn.addTarget(self, action: #selector(didTapReload), for: .touchUpInside)

        urlField.backgroundColor = UIColor(white: 1.0, alpha: 0.10)
        urlField.layer.cornerRadius = 9
        urlField.layer.cornerCurve = .continuous
        urlField.textColor = DeskTheme.primaryText
        urlField.font = .systemFont(ofSize: 13.5)
        urlField.attributedPlaceholder = NSAttributedString(
            string: "输入网址或搜索内容…",
            attributes: [.foregroundColor: DeskTheme.secondaryText]
        )
        urlField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 1))
        urlField.leftViewMode = .always
        urlField.clearButtonMode = .whileEditing
        urlField.keyboardType = .URL
        urlField.autocapitalizationType = .none
        urlField.autocorrectionType = .no
        urlField.returnKeyType = .go
        urlField.keyboardAppearance = .dark
        urlField.delegate = self
        urlField.translatesAutoresizingMaskIntoConstraints = false

        titleBar.addSubview(backBtn)
        titleBar.addSubview(forwardBtn)
        titleBar.addSubview(reloadBtn)
        titleBar.addSubview(urlField)

        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(webView)

        NSLayoutConstraint.activate([
            backBtn.leadingAnchor.constraint(equalTo: titleBar.leadingAnchor, constant: 12),
            backBtn.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),
            backBtn.widthAnchor.constraint(equalToConstant: 28),

            forwardBtn.leadingAnchor.constraint(equalTo: backBtn.trailingAnchor, constant: 4),
            forwardBtn.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),
            forwardBtn.widthAnchor.constraint(equalToConstant: 28),

            reloadBtn.leadingAnchor.constraint(equalTo: forwardBtn.trailingAnchor, constant: 4),
            reloadBtn.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),
            reloadBtn.widthAnchor.constraint(equalToConstant: 28),

            urlField.leadingAnchor.constraint(equalTo: reloadBtn.trailingAnchor, constant: 10),
            urlField.trailingAnchor.constraint(equalTo: titleBar.trailingAnchor, constant: -148),
            urlField.centerYAnchor.constraint(equalTo: titleBar.centerYAnchor),
            urlField.heightAnchor.constraint(equalToConstant: 30),

            webView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            webView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor)
        ])
    }

    @objc private func didTapBack() { webView.goBack() }
    @objc private func didTapForward() { webView.goForward() }
    @objc private func didTapReload() { webView.reload() }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        let raw = (textField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return true }

        let urlString: String
        if raw.contains("://") {
            urlString = raw
        } else if raw.contains(".") && !raw.contains(" ") {
            urlString = "https://\(raw)"
        } else {
            let encoded = raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? raw
            urlString = "https://www.bing.com/search?q=\(encoded)"
        }
        if let url = URL(string: urlString) {
            webView.load(URLRequest(url: url))
        }
        return true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        urlField.text = webView.url?.absoluteString
        windowTitleLabel.text = webView.title ?? "浏览器"
        backBtn.alpha = webView.canGoBack ? 1.0 : 0.4
        forwardBtn.alpha = webView.canGoForward ? 1.0 : 0.4
    }
}
