//
//  DesktopIconCell.swift
//  DeskOS
//

import UIKit

final class DesktopIconCell: UICollectionViewCell {
    static let reuseID = "DesktopIconCell"

    private let iconImageView = UIImageView()
    private let titleLabel = UILabel()
    private let highlightBackdrop = UIView()
    private var iconWidthConstraint: NSLayoutConstraint?
    private var iconHeightConstraint: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        highlightBackdrop.backgroundColor = UIColor(white: 1.0, alpha: 0.18)
        highlightBackdrop.layer.cornerRadius = 14
        highlightBackdrop.layer.cornerCurve = .continuous
        highlightBackdrop.layer.borderWidth = 1.2
        highlightBackdrop.layer.borderColor = DeskTheme.accentColor.cgColor
        highlightBackdrop.alpha = 0
        highlightBackdrop.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(highlightBackdrop)

        iconImageView.contentMode = .scaleAspectFit
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(iconImageView)

        titleLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.layer.shadowColor = UIColor.black.cgColor
        titleLabel.layer.shadowOpacity = 0.75
        titleLabel.layer.shadowRadius = 2.0
        titleLabel.layer.shadowOffset = CGSize(width: 0, height: 1)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(titleLabel)

        let wC = iconImageView.widthAnchor.constraint(equalToConstant: 62)
        let hC = iconImageView.heightAnchor.constraint(equalToConstant: 62)
        iconWidthConstraint = wC
        iconHeightConstraint = hC

        NSLayoutConstraint.activate([
            highlightBackdrop.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            highlightBackdrop.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 2),
            highlightBackdrop.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            highlightBackdrop.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -2),

            iconImageView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            iconImageView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            wC,
            hC,

            titleLabel.topAnchor.constraint(equalTo: iconImageView.bottomAnchor, constant: 5),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4)
        ])
    }

    func configure(with item: DeskFileItem, iconSize: CGFloat, textColor: UIColor = .white) {
        iconWidthConstraint?.constant = iconSize
        iconHeightConstraint?.constant = iconSize
        iconImageView.image = DeskIconRenderer.shared.icon(for: item, size: iconSize)
        titleLabel.text = item.displayName
        titleLabel.textColor = textColor
        setDropTargetHighlighted(false)
    }

    func setDropTargetHighlighted(_ highlighted: Bool) {
        highlightBackdrop.alpha = highlighted ? 1.0 : 0.0
    }

    override var isHighlighted: Bool {
        didSet {
            contentView.alpha = isHighlighted ? 0.72 : 1.0
        }
    }
}
