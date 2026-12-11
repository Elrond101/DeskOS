//
//  DeskTheme.swift
//  DeskOS
//

import UIKit

enum DeskTheme {
    static let menuBarHeight: CGFloat = 30
    static let dockHeight: CGFloat = 78
    static let dockBottomMargin: CGFloat = 12
    static let cornerRadiusLarge: CGFloat = 18
    static let cornerRadiusMedium: CGFloat = 13

    static var accentColor: UIColor {
        UIColor(red: 0.24, green: 0.62, blue: 1.0, alpha: 1.0)
    }

    static var panelBackground: UIColor {
        DeskSettings.shared.performanceMode
            ? UIColor(red: 0.11, green: 0.13, blue: 0.17, alpha: 0.86)
            : UIColor(red: 0.11, green: 0.13, blue: 0.17, alpha: 0.68)
    }

    static var dockBackground: UIColor {
        DeskSettings.shared.performanceMode
            ? UIColor(red: 0.14, green: 0.17, blue: 0.24, alpha: 0.44)
            : UIColor(red: 0.14, green: 0.17, blue: 0.24, alpha: 0.30)
    }

    static var dockBorderColor: UIColor {
        UIColor(white: 1.0, alpha: 0.26)
    }

    static var menuBarBackground: UIColor {
        UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 0.78)
    }

    static var windowChromeBackground: UIColor {
        UIColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 0.97)
    }

    static var windowBodyBackground: UIColor {
        UIColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 0.98)
    }

    static var hairlineBorder: UIColor {
        UIColor(white: 1.0, alpha: 0.14)
    }

    static var primaryText: UIColor {
        UIColor(white: 0.96, alpha: 1.0)
    }

    static var secondaryText: UIColor {
        UIColor(white: 0.70, alpha: 1.0)
    }

    /// Applies crisp macOS-style glass border without expensive dynamic shadows
    static func styleGlassSurface(_ view: UIView, cornerRadius: CGFloat = cornerRadiusLarge, background: UIColor = panelBackground) {
        view.backgroundColor = background
        view.layer.cornerRadius = cornerRadius
        view.layer.cornerCurve = .continuous
        view.layer.borderWidth = 0.75
        view.layer.borderColor = hairlineBorder.cgColor
    }
}
