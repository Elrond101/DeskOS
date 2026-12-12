//
//  DeskDarkMenuView.swift
//  DeskOS
//
//  Bespoke dark macOS-style floating dropdown & context menu matching DeskOS glass UI.
//  Replaces stock iOS light popups & action sheets for Top Menu Bar, Desktop, and Finder.
//

import UIKit

struct DeskMenuOption {
    let title: String
    let symbol: String?
    let isDestructive: Bool
    let isSeparatorAfter: Bool
    let action: () -> Void

    init(title: String, symbol: String? = nil, isDestructive: Bool = false, isSeparatorAfter: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.isDestructive = isDestructive
        self.isSeparatorAfter = isSeparatorAfter
        self.action = action
    }
}

final class DeskDarkMenuView: UIView {

    private let panel = UIView()
    private let stack = UIStackView()

    /// Presents a sleek dark macOS-style menu anchored near `anchorPoint` inside `containerView` (or key window).
    static func show(
        title: String? = nil,
        options: [DeskMenuOption],
        from anchorView: UIView? = nil,
        at pointInHost: CGPoint? = nil,
        in hostView: UIView? = nil
    ) {
        guard let targetHost = hostView ?? UIApplication.shared.windows.first(where: { $0.isKeyWindow }) else { return }

        // Dismiss any already open DeskDarkMenuView
        for sub in targetHost.subviews where sub is DeskDarkMenuView {
            sub.removeFromSuperview()
        }

        let menu = DeskDarkMenuView(frame: targetHost.bounds)
        menu.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        menu.buildMenu(title: title, options: options)
        targetHost.addSubview(menu)

        // Compute ideal anchored origin
        let menuWidth: CGFloat = 236
        let contentHeight = menu.stack.systemLayoutSizeFitting(
            CGSize(width: menuWidth, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height + 16

        let anchor: CGPoint
        if let av = anchorView {
            let rect = av.convert(av.bounds, to: targetHost)
            anchor = CGPoint(x: rect.minX, y: rect.maxY + 6)
        } else if let pt = pointInHost {
            anchor = pt
        } else {
            anchor = CGPoint(x: (targetHost.bounds.width - menuWidth) / 2, y: 60)
        }

        let clampedX = min(max(10, anchor.x), targetHost.bounds.width - menuWidth - 10)
        let clampedY = min(max(10, anchor.y), targetHost.bounds.height - contentHeight - 12)
        menu.panel.frame = CGRect(x: clampedX, y: clampedY, width: menuWidth, height: contentHeight)

        menu.panel.alpha = 0
        menu.panel.transform = CGAffineTransform(scaleX: 0.94, y: 0.94).translatedBy(x: 0, y: -6)
        UIView.animate(withDuration: 0.16, delay: 0, options: .curveEaseOut) {
            menu.panel.alpha = 1
            menu.panel.transform = .identity
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleBackdropTap(_:)))
        tap.cancelsTouchesInView = false
        addGestureRecognizer(tap)

        panel.backgroundColor = UIColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 0.96)
        panel.layer.cornerRadius = 14
        panel.layer.cornerCurve = .continuous
        panel.layer.borderWidth = 0.9
        panel.layer.borderColor = UIColor(white: 1.0, alpha: 0.18).cgColor
        panel.layer.shadowColor = UIColor.black.cgColor
        panel.layer.shadowOpacity = 0.45
        panel.layer.shadowRadius = 18
        panel.layer.shadowOffset = CGSize(width: 0, height: 8)
        addSubview(panel)

        stack.axis = .vertical
        stack.spacing = 2
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: panel.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -6),
            stack.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func buildMenu(title: String?, options: [DeskMenuOption]) {
        if let title = title, !title.isEmpty {
            let header = UILabel()
            header.text = "  \(title)"
            header.font = .systemFont(ofSize: 11.5, weight: .semibold)
            header.textColor = UIColor(white: 0.58, alpha: 1.0)
            header.heightAnchor.constraint(equalToConstant: 24).isActive = true
            stack.addArrangedSubview(header)
            stack.addArrangedSubview(makeSeparator())
        }

        for opt in options {
            let row = DeskMenuRowButton(option: opt) { [weak self] in
                self?.dismiss {
                    opt.action()
                }
            }
            stack.addArrangedSubview(row)
            if opt.isSeparatorAfter {
                stack.addArrangedSubview(makeSeparator())
            }
        }
    }

    private func makeSeparator() -> UIView {
        let wrap = UIView()
        wrap.heightAnchor.constraint(equalToConstant: 7).isActive = true
        let line = UIView()
        line.backgroundColor = UIColor(white: 1.0, alpha: 0.12)
        line.translatesAutoresizingMaskIntoConstraints = false
        wrap.addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: 8),
            line.trailingAnchor.constraint(equalTo: wrap.trailingAnchor, constant: -8),
            line.centerYAnchor.constraint(equalTo: wrap.centerYAnchor),
            line.heightAnchor.constraint(equalToConstant: 0.6)
        ])
        return wrap
    }

    @objc private func handleBackdropTap(_ gesture: UITapGestureRecognizer) {
        if !panel.frame.contains(gesture.location(in: self)) {
            dismiss(completion: nil)
        }
    }

    private func dismiss(completion: (() -> Void)?) {
        UIView.animate(withDuration: 0.12, animations: {
            self.panel.alpha = 0
            self.panel.transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
        }) { _ in
            self.removeFromSuperview()
            completion?()
        }
    }
}

private final class DeskMenuRowButton: UIButton {
    private let onTap: () -> Void

    init(option: DeskMenuOption, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)

        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        contentHorizontalAlignment = .leading
        contentEdgeInsets = UIEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        titleEdgeInsets = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: 0)

        let textColor = option.isDestructive
            ? UIColor(red: 1.0, green: 0.42, blue: 0.40, alpha: 1.0)
            : UIColor(white: 0.95, alpha: 1.0)

        setTitle(option.title, for: .normal)
        setTitleColor(textColor, for: .normal)
        titleLabel?.font = .systemFont(ofSize: 13.5, weight: .medium)

        if let sym = option.symbol {
            let cfg = UIImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
            let img = UIImage(systemName: sym, withConfiguration: cfg)
            setImage(img, for: .normal)
            tintColor = option.isDestructive ? textColor : UIColor(white: 0.80, alpha: 1.0)
        }

        addTarget(self, action: #selector(didTap), for: .touchUpInside)
        addTarget(self, action: #selector(touchDown), for: .touchDown)
        addTarget(self, action: #selector(touchUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        heightAnchor.constraint(equalToConstant: 36).isActive = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func touchDown() {
        backgroundColor = UIColor(red: 0.24, green: 0.62, blue: 1.0, alpha: 0.26)
    }

    @objc private func touchUp() {
        backgroundColor = .clear
    }

    @objc private func didTap() {
        onTap()
    }
}
