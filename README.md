# DeskOS — iPad Air 2 (iOS 15.8 越狱 / TrollStore) 仿 macOS 桌面系统

DeskOS 是专为 **iPad Air 2 (A8X, 2GB RAM, iOS 15.8)** 打造的超轻量、原生 UIKit 类 macOS 桌面环境，适配 **Dopamine 无根越狱 + TrollStore**。

## 核心特性

1. **极低内存占用与 60fps 专项优化**
   - 纯原生 Swift / UIKit + CoreGraphics，无 Electron / Flutter / 重度 SwiftUI 渲染开销。
   - 默认开启「极致流畅模式」（关闭 A8X 上高耗 GPU 的实时高斯模糊，使用精致半透明玻璃质感）。
   - 内置严格限额的 `NSCache` 图标/缩略图缓存池与实时 RAM 监控，支持一键释放内存缓存。
2. **类 macOS 横屏桌面与文件管理**
   - 顶部 30pt 状态菜单栏（ DeskOS、文件、视图、聚焦搜索、RAM 占用、电量、时钟）。
   - 桌面自由新建文件夹、导入任意格式文件（自动创建本地副本）、**直接拖放文件进文件夹**、重命名、创建副本、移入废纸篓。
   - 底部悬浮玻璃 Dock（访达 Finder、启动台 Launchpad、新建手写笔记本、系统设置、固定已安装 iPad 应用、废纸篓）。
   - 通过 TrollStore 无沙盒权限与 `LSApplicationWorkspace`，支持在 **启动台 / 桌面快捷方式 / Dock** 中直接列出并启动 iPad 上已安装的所有 App。
3. **极简笔记与可切换默认打开方式**
   - 内置 **PDFKit + PencilKit 极简批注阅读器**（支持 Apple Pencil / 手指书写、荧光笔、翻页、保存批注回 PDF，支持一键新建 A4 横线手写笔记本）与 **Markdown 笔记编辑器**。
   - PPT / PPTX / Word / Excel / 图片 / 音视频支持系统原生 **QuickLook 极速预览**（零额外内存开销）。
   - 可在「系统设置 → 文档与笔记默认打开方式」中，为 PDF / PPT / Word / Excel / 笔记**分别切换默认打开方式**（内置批注 / QuickLook / 调用 GoodNotes、Notability、WPS 等第三方 App），也可随时长按任意文件选择「用第三方 App 打开…」。
4. **精美 macOS 风格矢量图标与模块化桌面**
   - 程序化高分矢量绘制 macOS 风格文件夹、PDF、PPT、DOC、XLS、笔记、访达、启动台图标，完美适配 iPad Air 2 Retina 屏幕。
   - 支持自定义开关右侧模块化桌面小组件（时钟日期、性能监控、桌面便签），支持内置壁纸与相册自定义壁纸、图标尺寸调节。
5. **Dopamine 无根越狱开机自启取代原桌面**
   - 附带轻量 SpringBoard 伴侣插件 `DeskOSLauncher`（Rootless `.deb`）：开机/注销后自动进入 DeskOS，按 Home 键直接返回 DeskOS；菜单栏与设置内提供「返回原版 iPad 桌面」安全退出通道，绝不锁死设备。

---

## 一键云端编译打包 `.ipa` 和 `.deb`（Windows 适用）

本项目已内置 GitHub Actions 自动编译流程（[.github/workflows/build-ipa.yml](.github/workflows/build-ipa.yml)）：

1. 在 GitHub 上新建一个仓库（公开或私有均可），并将本目录推送到 `main` 分支：
   ```powershell
   git init
   git add .
   git commit -m "Initial DeskOS"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/DeskOS.git
   git push -u origin main
   ```
2. 打开 GitHub 仓库的 **Actions** 页面，等待 **Build DeskOS IPA & Rootless Tweak** 运行完成（约 2–3 分钟）。
3. 在运行结果底部 **Artifacts** 中下载：
   - `DeskOS-IPA-TrollStore`（包含 `DeskOS.ipa` 和 `DeskOS.tipa`）
   - `DeskOSLauncher-Rootless-DEB`（包含 `com.deskos.launcher_1.0.0_iphoneos-arm64.deb`）

---

## iPad Air 2 安装步骤

1. **安装 DeskOS 主程序（推荐 TrollStore）**
   - 将 `DeskOS.ipa`（或 `DeskOS.tipa`）发送到 iPad，通过 **TrollStore** 打开并安装。
   - 由于已使用 `ldid` 签入无沙盒及 `LSApplicationWorkspace` 权限，TrollStore 安装后即可直接读取并启动 iPad 上的全部 App。
2. **安装开机自启替换桌面插件（可选，Dopamine 无根越狱）**
   - 将 `com.deskos.launcher_1.0.0_iphoneos-arm64.deb` 发送到 iPad，用 **Sileo / Zebra** 打开安装并注销（Respring）。
   - 如需临时切回原版桌面，点击 DeskOS 左上角 ** DeskOS → 返回原版 iPad 桌面**，或在 **系统设置** 中关闭「开机/按 Home 键自动取代原桌面」开关。
