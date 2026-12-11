//
//  SpotlightSearchViewController.swift
//  DeskOS
//
//  Fast macOS Spotlight-style search across Desktop files, folders, and installed iPad apps.
//

import UIKit

final class SpotlightSearchViewController: UIViewController, UITextFieldDelegate, UITableViewDataSource, UITableViewDelegate {

    private enum ResultRow {
        case file(DeskFileItem)
        case app(DeskInstalledApp)
    }

    private let panel = UIView()
    private let searchField = UITextField()
    private let tableView = UITableView(frame: .zero, style: .plain)

    private var allApps: [DeskInstalledApp] = []
    private var results: [ResultRow] = []
    var onSelectFile: ((DeskFileItem) -> Void)?

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0, alpha: 0.40)

        let tap = UITapGestureRecognizer(target: self, action: #selector(didTapBackdrop(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)

        DeskTheme.styleGlassSurface(panel, cornerRadius: 18, background: DeskTheme.windowBodyBackground)
        panel.clipsToBounds = true
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)

        let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
        icon.tintColor = DeskTheme.secondaryText
        icon.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(icon)

        searchField.placeholder = "聚焦搜索文件、文件夹或应用…"
        searchField.font = .systemFont(ofSize: 18, weight: .regular)
        searchField.textColor = DeskTheme.primaryText
        searchField.attributedPlaceholder = NSAttributedString(
            string: "聚焦搜索文件、文件夹或应用…",
            attributes: [.foregroundColor: DeskTheme.secondaryText]
        )
        searchField.clearButtonMode = .whileEditing
        searchField.keyboardAppearance = .dark
        searchField.addTarget(self, action: #selector(queryChanged), for: .editingChanged)
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(searchField)

        tableView.backgroundColor = .clear
        tableView.separatorColor = DeskTheme.hairlineBorder
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "SpotlightCell")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(tableView)

        NSLayoutConstraint.activate([
            panel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            panel.topAnchor.constraint(equalTo: view.topAnchor, constant: 90),
            panel.widthAnchor.constraint(equalToConstant: 560),
            panel.heightAnchor.constraint(equalToConstant: 400),

            icon.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 18),
            icon.topAnchor.constraint(equalTo: panel.topAnchor, constant: 18),
            icon.widthAnchor.constraint(equalToConstant: 22),
            icon.heightAnchor.constraint(equalToConstant: 22),

            searchField.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
            searchField.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            searchField.centerYAnchor.constraint(equalTo: icon.centerYAnchor),
            searchField.heightAnchor.constraint(equalToConstant: 36),

            tableView.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 10),
            tableView.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: panel.bottomAnchor)
        ])

        DispatchQueue.global(qos: .userInitiated).async {
            let apps = PrivateAppBridge.installedApplications()
            DispatchQueue.main.async {
                self.allApps = apps
            }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        searchField.becomeFirstResponder()
    }

    @objc private func didTapBackdrop(_ gesture: UITapGestureRecognizer) {
        if !panel.frame.contains(gesture.location(in: view)) {
            dismiss(animated: true)
        }
    }

    @objc private func queryChanged() {
        let q = (searchField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            results = []
            tableView.reloadData()
            return
        }
        let lower = q.lowercased()
        let matchedApps = allApps.filter { $0.displayName.lowercased().contains(lower) }.prefix(8).map { ResultRow.app($0) }
        let matchedFiles = DeskFileManager.shared.searchAllItems(query: q).prefix(15).map { ResultRow.file($0) }
        results = Array(matchedApps) + Array(matchedFiles)
        tableView.reloadData()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        results.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "SpotlightCell", for: indexPath)
        cell.backgroundColor = .clear
        cell.textLabel?.textColor = DeskTheme.primaryText
        cell.textLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        switch results[indexPath.row] {
        case .app(let app):
            cell.textLabel?.text = "\(app.displayName)  ·  应用"
            cell.imageView?.image = PrivateAppBridge.icon(forBundleID: app.bundleIdentifier)
        case .file(let item):
            cell.textLabel?.text = "\(item.displayName)  ·  \(item.kind.displayLabel)"
            cell.imageView?.image = DeskIconRenderer.shared.icon(for: item, size: 30)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let row = results[indexPath.row]
        dismiss(animated: true) {
            switch row {
            case .app(let app):
                _ = PrivateAppBridge.launchApplication(withBundleID: app.bundleIdentifier)
            case .file(let item):
                self.onSelectFile?(item)
            }
        }
    }
}
