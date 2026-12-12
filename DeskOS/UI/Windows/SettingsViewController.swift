//
//  SettingsViewController.swift
//  DeskOS
//
//  macOS-style System Settings:
//  - Per-format Default Document Open Mode (PDF, PPT, Word, Excel, Notes)
//  - Modular Desktop Widgets & Appearance (Wallpaper, Icon Size, Performance Mode)
//  - Jailbreak SpringBoard Boot Replacement (DeskOSLauncher Tweak)
//

import UIKit
import PhotosUI
import UniformTypeIdentifiers

final class SettingsViewController: UITableViewController, PHPickerViewControllerDelegate, UIDocumentPickerDelegate {

    private enum Section: Int, CaseIterable {
        case appCustomization
        case defaultHandlers
        case modularWidgets
        case appearance
        case jailbreakAndMemory

        var title: String {
            switch self {
            case .appCustomization: return "自定义桌面与任务栏应用"
            case .defaultHandlers: return "文档与笔记默认打开方式（点击切换）"
            case .modularWidgets: return "桌面模块化小组件（可自由拖动）"
            case .appearance: return "外观与性能（iPad Air 2 专项优化）"
            case .jailbreakAndMemory: return "越狱开机接管与内存优化"
            }
        }
    }

    private let configurableKinds: [(DeskFileKind, String)] = [
        (.pdf, "PDF 文档 (.pdf)"),
        (.ppt, "演示文稿 (.ppt / .pptx)"),
        (.word, "Word 文档 (.doc / .docx)"),
        (.excel, "表格文档 (.xls / .xlsx)"),
        (.note, "文本与 Markdown 笔记")
    ]

    init() {
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "DeskOS 系统设置"
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = DeskTheme.windowBodyBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "完成", style: .done, target: self, action: #selector(didTapDone))
    }

    @objc private func didTapDone() {
        dismiss(animated: true)
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        Section(rawValue: section)?.title
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch Section(rawValue: section)! {
        case .appCustomization: return 3
        case .defaultHandlers: return configurableKinds.count
        case .modularWidgets: return 8
        case .appearance: return 4
        case .jailbreakAndMemory: return 3
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        cell.backgroundColor = UIColor(red: 0.16, green: 0.18, blue: 0.23, alpha: 1.0)
        cell.textLabel?.textColor = DeskTheme.primaryText
        cell.detailTextLabel?.textColor = DeskTheme.secondaryText
        let s = DeskSettings.shared

        switch Section(rawValue: indexPath.section)! {
        case .appCustomization:
            if indexPath.row == 0 {
                cell.textLabel?.text = "管理桌面显示的软件"
                cell.detailTextLabel?.text = "\(DeskFileManager.shared.desktopAppShortcutBundleIDs().count) 个"
            } else if indexPath.row == 1 {
                cell.textLabel?.text = "管理底部任务栏 (Dock) 软件"
                cell.detailTextLabel?.text = "\(s.pinnedDockBundleIDs.count) 个"
            } else {
                cell.textLabel?.text = "绑定「我的 iPad」桌面映射目录"
                if let bound = DeskFileManager.shared.boundDesktopFolderName {
                    cell.detailTextLabel?.text = "已映射: \(bound)"
                    cell.detailTextLabel?.textColor = UIColor(red: 0.30, green: 0.82, blue: 0.52, alpha: 1)
                } else {
                    cell.detailTextLabel?.text = "点击选择文件夹…"
                }
            }
            cell.accessoryType = .disclosureIndicator

        case .defaultHandlers:
            let (kind, label) = configurableKinds[indexPath.row]
            cell.textLabel?.text = label
            cell.detailTextLabel?.text = s.defaultOpenMode(for: kind).title
            cell.accessoryType = .disclosureIndicator

        case .modularWidgets:
            switch indexPath.row {
            case 0, 1, 2, 3, 4:
                let sw = UISwitch()
                sw.tag = indexPath.row
                sw.addTarget(self, action: #selector(widgetSwitchChanged(_:)), for: .valueChanged)
                switch indexPath.row {
                case 0:
                    cell.textLabel?.text = "时钟与日期模块"
                    sw.isOn = s.showClockWidget
                case 1:
                    cell.textLabel?.text = "时钟显示秒数"
                    sw.isOn = s.showClockSeconds
                case 2:
                    cell.textLabel?.text = "性能与内存监控模块"
                    sw.isOn = s.showSystemMonitorWidget
                case 3:
                    cell.textLabel?.text = "桌面快捷便签模块"
                    sw.isOn = s.showScratchpadWidget
                default:
                    cell.textLabel?.text = "快捷待办清单模块 (Todo)"
                    sw.isOn = s.showTodoWidget
                }
                cell.accessoryView = sw
                cell.selectionStyle = .none
            case 5:
                cell.textLabel?.text = "小组件主题强调色"
                cell.detailTextLabel?.text = s.widgetAccentTheme.title
                cell.detailTextLabel?.textColor = s.widgetAccentTheme.color
                cell.accessoryType = .disclosureIndicator
            case 6:
                cell.textLabel?.text = "小组件卡片底色风格"
                cell.detailTextLabel?.text = s.widgetCardStyle.title
                cell.accessoryType = .disclosureIndicator
            default:
                cell.textLabel?.text = "重置所有小组件到默认位置"
                cell.textLabel?.textColor = DeskTheme.accentColor
            }

        case .appearance:
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "内置桌面壁纸"
                cell.detailTextLabel?.text = s.wallpaperPreset.title
                cell.accessoryType = .disclosureIndicator
            case 1:
                cell.textLabel?.text = "从相册选择自定义壁纸…"
                cell.accessoryType = .disclosureIndicator
            case 2:
                cell.textLabel?.text = "桌面图标尺寸与密度"
                cell.detailTextLabel?.text = s.iconDensity.title
                cell.accessoryType = .disclosureIndicator
            default:
                cell.textLabel?.text = "极致流畅模式（关闭高耗 GPU 实时模糊）"
                let sw = UISwitch()
                sw.isOn = s.performanceMode
                sw.addTarget(self, action: #selector(performanceSwitchChanged(_:)), for: .valueChanged)
                cell.accessoryView = sw
                cell.selectionStyle = .none
            }

        case .jailbreakAndMemory:
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "Home 键接管（单击最小化 / 双击多任务）"
                let sw = UISwitch()
                sw.isOn = PrivateAppBridge.isSpringBoardReplacementEnabled()
                sw.addTarget(self, action: #selector(springBoardSwitchChanged(_:)), for: .valueChanged)
                cell.accessoryView = sw
                cell.selectionStyle = .none
            case 1:
                let mem = DeskMemoryOptimizer.shared.processMemoryMB()
                cell.textLabel?.text = "立即释放图标与缩略图缓存"
                cell.detailTextLabel?.text = String(format: "当前 %.1f MB", mem)
                cell.textLabel?.textColor = DeskTheme.accentColor
            default:
                cell.textLabel?.text = "临时返回原版 iPad 桌面 (SpringBoard)"
                cell.textLabel?.textColor = UIColor(red: 1.0, green: 0.42, blue: 0.40, alpha: 1.0)
            }
        }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        switch Section(rawValue: indexPath.section)! {
        case .appCustomization:
            if indexPath.row == 2 {
                presentDesktopFolderMappingOptions()
            } else {
                let mode: AppCustomizationViewController.Mode = (indexPath.row == 0) ? .desktop : .dock
                let vc = AppCustomizationViewController(initialMode: mode)
                navigationController?.pushViewController(vc, animated: true)
            }

        case .defaultHandlers:
            let (kind, label) = configurableKinds[indexPath.row]
            presentOpenModePicker(for: kind, title: label)

        case .modularWidgets:
            if indexPath.row == 5 {
                presentWidgetAccentPicker()
            } else if indexPath.row == 6 {
                presentWidgetCardStylePicker()
            } else if indexPath.row == 7 {
                DeskSettings.shared.resetWidgetPositions()
            }

        case .appearance:
            if indexPath.row == 0 {
                presentWallpaperPicker()
            } else if indexPath.row == 1 {
                presentPhotoLibraryPicker()
            } else if indexPath.row == 2 {
                presentDensityPicker()
            }

        case .jailbreakAndMemory:
            if indexPath.row == 1 {
                DeskMemoryOptimizer.shared.purgeCaches()
                tableView.reloadRows(at: [indexPath], with: .automatic)
            } else if indexPath.row == 2 {
                dismiss(animated: false) {
                    PrivateAppBridge.exitToStockSpringBoard()
                }
            }
        }
    }

    private func presentDesktopFolderMappingOptions() {
        let sheet = UIAlertController(
            title: "绑定「我的 iPad」桌面映射目录",
            message: "选择系统「文件」App 中的任意文件夹（例如在「我的 iPad」里新建一个 DeskOS 文件夹）后，微信「储存到文件」直接保存到该目录即可实时同步到桌面。",
            preferredStyle: .actionSheet
        )
        sheet.addAction(UIAlertAction(title: "选择 / 新建映射文件夹…", style: .default) { [weak self] _ in
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
            picker.delegate = self
            picker.allowsMultipleSelection = false
            self?.present(picker, animated: true)
        })
        if DeskFileManager.shared.boundDesktopFolderName != nil {
            sheet.addAction(UIAlertAction(title: "恢复默认内置桌面目录", style: .destructive) { [weak self] _ in
                DeskFileManager.shared.unbindExternalDesktopFolder()
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let folderURL = urls.first else { return }
        _ = DeskFileManager.shared.bindExternalDesktopFolder(folderURL)
        tableView.reloadData()
    }

    private func presentOpenModePicker(for kind: DeskFileKind, title: String) {
        let sheet = UIAlertController(title: title, message: "选择此格式文件的默认打开方式", preferredStyle: .actionSheet)
        for mode in DocumentOpenMode.allCases {
            // For PPT/Word/Excel, builtIn falls back to QuickLook, so clarify label
            if (kind == .ppt || kind == .word || kind == .excel) && mode == .builtIn {
                continue
            }
            sheet.addAction(UIAlertAction(title: mode.title, style: .default) { [weak self] _ in
                DeskSettings.shared.setDefaultOpenMode(mode, for: kind)
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func presentWallpaperPicker() {
        let sheet = UIAlertController(title: "选择桌面壁纸", message: nil, preferredStyle: .actionSheet)
        for preset in WallpaperPreset.allCases where preset != .custom {
            sheet.addAction(UIAlertAction(title: preset.title, style: .default) { [weak self] _ in
                DeskSettings.shared.wallpaperPreset = preset
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func presentDensityPicker() {
        let sheet = UIAlertController(title: "图标尺寸与排列密度", message: nil, preferredStyle: .actionSheet)
        for d in IconGridDensity.allCases {
            sheet.addAction(UIAlertAction(title: d.title, style: .default) { [weak self] _ in
                DeskSettings.shared.iconDensity = d
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func presentPhotoLibraryPicker() {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else { return }
        provider.loadObject(ofClass: UIImage.self) { [weak self] obj, _ in
            guard let img = obj as? UIImage,
                  let data = img.jpegData(compressionQuality: 0.85) else { return }
            try? data.write(to: DeskFileManager.shared.customWallpaperURL, options: .atomic)
            DispatchQueue.main.async {
                DeskSettings.shared.wallpaperPreset = .custom
                self?.tableView.reloadData()
            }
        }
    }

    private func presentWidgetAccentPicker() {
        let sheet = UIAlertController(title: "小组件主题强调色", message: nil, preferredStyle: .actionSheet)
        for theme in WidgetAccentTheme.allCases {
            sheet.addAction(UIAlertAction(title: theme.title, style: .default) { [weak self] _ in
                DeskSettings.shared.widgetAccentTheme = theme
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func presentWidgetCardStylePicker() {
        let sheet = UIAlertController(title: "小组件卡片底色风格", message: nil, preferredStyle: .actionSheet)
        for style in WidgetCardStyle.allCases {
            sheet.addAction(UIAlertAction(title: style.title, style: .default) { [weak self] _ in
                DeskSettings.shared.widgetCardStyle = style
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    @objc private func widgetSwitchChanged(_ sender: UISwitch) {
        switch sender.tag {
        case 0: DeskSettings.shared.showClockWidget = sender.isOn
        case 1: DeskSettings.shared.showClockSeconds = sender.isOn
        case 2: DeskSettings.shared.showSystemMonitorWidget = sender.isOn
        case 3: DeskSettings.shared.showScratchpadWidget = sender.isOn
        default: DeskSettings.shared.showTodoWidget = sender.isOn
        }
    }

    @objc private func performanceSwitchChanged(_ sender: UISwitch) {
        DeskSettings.shared.performanceMode = sender.isOn
    }

    @objc private func springBoardSwitchChanged(_ sender: UISwitch) {
        PrivateAppBridge.setSpringBoardReplacementEnabled(sender.isOn)
    }
}
