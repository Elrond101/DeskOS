//
//  DesktopIconCell.swift
//  DeskOS
//

import UIKit

enum DeskDropHoverStyle: Equatable {
    case none
    case openFolder
    case mergeIntoNewFolder
}

final class DesktopIconCell: UICollectionViewCell {
    static let reuseID = "DesktopIconCell"

    private let iconImageView = UIImageView()
    private let titleLabel = UILabel()
    private var iconWidthConstraint: NSLayoutConstraint?
    private var iconHeightConstraint: NSLayoutConstraint?

    private var baseIcon: UIImage?
    private var currentIconSize: CGFloat = 62
    private var currentHoverStyle: DeskDropHoverStyle = .none

    var iconBoundsInCell: CGRect {
        iconImageView.frame
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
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
        currentIconSize = iconSize
        iconWidthConstraint?.constant = iconSize
        iconHeightConstraint?.constant = iconSize
        let rendered = DeskIconRenderer.shared.icon(for: item, size: iconSize)
        baseIcon = rendered
        iconImageView.image = rendered
        iconImageView.transform = .identity
        titleLabel.text = item.displayName
        titleLabel.textColor = textColor
        currentHoverStyle = .none
    }

    func setDropHoverStyle(_ style: DeskDropHoverStyle) {
        guard currentHoverStyle != style else { return }
        currentHoverStyle = style

        switch style {
        case .none:
            iconImageView.image = baseIcon
            UIView.animate(withDuration: 0.16) {
                self.iconImageView.transform = .identity
            }
        case .openFolder:
            iconImageView.image = DeskIconRenderer.shared.openFolderIcon(size: currentIconSize)
            UIView.animate(withDuration: 0.16) {
                self.iconImageView.transform = CGAffineTransform(scaleX: 1.12, y: 1.12)
            }
        case .mergeIntoNewFolder:
            iconImageView.image = DeskIconRenderer.shared.mergeFolderIcon(size: currentIconSize)
            UIView.animate(withDuration: 0.16) {
                self.iconImageView.transform = CGAffineTransform(scaleX: 1.12, y: 1.12)
            }
        }
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.12) {
                self.iconImageView.transform = self.isHighlighted
                    ? CGAffineTransform(scaleX: 1.08, y: 1.08)
                    : .identity
            }
        }
    }
}
