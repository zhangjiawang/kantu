# 看图（TuYue）原生 macOS 项目

**GitHub：** https://github.com/zhangjiawang/kantu  
**Releases：** https://github.com/zhangjiawang/kantu/releases

**当前版本：** 1.1.0
**技术栈：** Swift、SwiftUI、AppKit、ImageIO  
**最低系统：** macOS 15.0  
**产品基线：** 以 V0.8 交互原型为准

## 当前已实现

- 原生 macOS 窗口：隐藏标题栏但保留标准红绿灯，图片画布占满窗口内容区域；红色关闭按钮走未保存编辑确认和退出设置。
- 应用图标：深色玻璃底 + 薄荷绿相框与山景，按 macOS 26 满幅 squircle 规范设计，避免系统白底托盘。
- 单图沉浸式浏览：默认不显示工具栏、缩略图和信息面板。
- 悬浮 Liquid Glass 风格主工具栏：浏览模式鼠标移到窗口顶部时显示；网格和比较模式持续显示。
- Finder 文件打开事件、打开图片面板、打开文件夹面板。
- 同目录图片连续浏览，支持方向键。
- 图片缩放：触控板捏合、工具栏缩放、适合窗口；浏览模式以画布中心为锚点，比较模式跟随指针位置，锚点在捏合开始时固定，缩放过程不会漂移。
- 平移边界：放大后的双指平移被限制在图片范围内，不会把图片拖出视野。
- 缩放上限：设置中可调整（100%–10000%），默认 3200%，也可以关闭上限；浏览和比较模式共用。
- 图片平移：放大后双指滑动，方向跟随手指；单指拖动和空格拖动图片已移除。
- 窗口拖动：拖动图片区域（含系统三指拖移）移动整个窗口；最小窗口宽度自动取工具栏宽度加左右各 10pt。
- 网格浏览：缩略图、文件名、格式、大小、搜索和排序。
- 双图比较：两侧独立选择图片；工具栏 A/B 选择当前侧，←/→ 切换该侧图片；交换 A/B 与 1:1 像素对照；标题栏和底栏使用毛玻璃，浅色图片上仍可读。
- **跨目录对比（0.7.1）：** A/B 任一侧都可以从「选择其他图片…」打开任意路径的图片，或直接把 Finder 中的图片拖到该侧；外部图片同样支持复制路径/显示，移入废纸篓请在 Finder 中处理。
- **同倍率比较（0.3）：** 两侧按原图像素共享同一缩放基准，不同分辨率图片保持相同的像素密度。
- **同步视图（0.3）：** 同步缩放与平移，可随时切回独立查看；`+` / `-` / `0` 在比较模式下同样生效。
- 按需显示底部缩略图条和右侧图片信息浮层。
- 常用图片格式通过 Uniform Type Identifiers 和 ImageIO 识别/解码。
- **文件操作（0.4）：** 右键菜单和“图片”菜单支持复制图片、复制路径、在 Finder 中显示、移到废纸篓。
- **撤销废纸篓（0.4）：** 移入废纸篓后可通过浮层按钮或菜单撤销，文件按栈恢复到原位置。
- **编辑（0.5）：** 顺时针/逆时针旋转、水平/垂直翻转、交互式裁剪、重置编辑；工具栏直接提供旋转/翻转按钮，编辑只影响显示，不修改原图。
- **防误操作（0.5.1）：** 有未导出编辑时，切换图片、打开其他图片、移到废纸篓或退出 App 都会二次确认。
- **导出（0.5）：** 另存为 PNG / JPEG / HEIC / TIFF，默认保存到原图所在目录，禁止覆盖原文件。
- **色彩与元数据（0.6.3）：** 16-bit 与 Display P3 尽量保留；CMYK/灰度安全转换到 RGB；导出保留 EXIF/GPS/TIFF/DPI/ICC，并将方向归一化为 1。
- **测试（0.6.3）：** 新增 `TuYueTests`，覆盖色彩管线、导出元数据、裁剪、平移边界、缓存键、ROI、画布重绘、ROI 缓存、大图模式与动图；`./test.sh` 一键执行，当前 64 项。
- **缩略图磁盘缓存（0.7）：** 网格/胶片条优先读磁盘缩略图；按 URL + 修改时间 + 尺寸生成键，PNG 原子写入，512 MB 上限并按修改时间清理。
- **捏合锚点（0.7）：** 设置中可选「窗口中心 / 鼠标指针」，默认窗口中心；比较模式仍始终跟随指针。
- **沙盒与书签（0.9）：** 已启用 App Sandbox；打开文件夹/图片和外部对比图使用 security-scoped access；上次打开项通过 bookmark 持久化，启动时自动恢复。
- **动图播放（1.1）：** GIF / APNG / WebP 使用 ImageIO 元数据 + 2–3 帧环形缓存，displayLink 直驱 NSView；小动图（≤16MiB）全帧缓存；超过 1.5× 自动暂停并显示当前帧高清静态图。
- **大图显示模式（0.8.5）：** 默认「整图优先」，按物理内存预算解码（32 GB 约 120 MP），滚动全程稳定；超过预算才降采样。设置中可切换「局部高清」ROI 模式。
- **ROI 高清浏览（0.8.1）：** 局部高清模式只解码可见区域，平移/缩放防抖更新，ROI 位图上限 2400 万像素。
- **ROI 历史缓存（0.8.4）：** 局部高清模式下，最近浏览过的 ROI 区域按 LRU 保留（约 192 MB），滑回已看区域直接命中。
- **窗口行为（0.6）：** 可在设置中开启/关闭「按 Esc 关闭窗口」和「关闭窗口时退出看图」；后者开启时关闭窗口会同步移除 Dock 图标。全屏时 Esc 先退出全屏；裁剪层内 Esc 或「取消」会先确认是否放弃裁剪；网格搜索框有内容时 Esc 也能关闭窗口。
- **渐进式加载（0.2）：** 先按窗口像素尺寸解码预览图，放大到 100% 以上再在后台解码原图。
- **内存缓存（0.2）：** `NSCache` 按 URL + 目标尺寸 + 修改时间缓存，上限 256 MB；切图时释放上一张原图缓存。
- **相邻预加载（0.2）：** 预加载前后各两张预览图，切图时取消过期任务。
- **可取消目录枚举（0.2）：** 文件夹扫描在后台执行，打开新目录会取消旧任务，UI 不冻结。

## 独立分发（DMG / ZIP）

本项目按官网 / GitHub 独立分发准备，暂不上架 Mac App Store：

```bash
./release.sh
```

本地生成 `dist/看图-1.1.0.dmg`、`dist/看图-1.1.0.zip`、`dist/SHA256SUMS`。

GitHub Release：https://github.com/zhangjiawang/kantu/releases/tag/v1.1.0（GitHub 会剥离资产名中的中文，下载文件名为 `kantu-1.1.0.dmg` / `kantu-1.1.0.zip`）。

正式发布需要 Developer ID 签名和公证，详见 [RELEASE.md](RELEASE.md)。

## 在 Mac 上运行

最快的方式是在终端执行：

```bash
./run.sh
```

脚本会用本机架构执行 `xcodebuild`（Debug），然后打开 `build/Build/Products/Debug/看图.app`。当前工程使用 ad-hoc 签名（`CODE_SIGN_IDENTITY = "-"`），无需 Apple Developer Team 即可在本机运行。

也可以在 Xcode 中运行：

1. 使用 Xcode 26 或更新版本打开 `TuYue.xcodeproj`，选择共享 Scheme `TuYue`。
2. 选择 `My Mac`，按 `⌘R` 运行。
3. 将图片拖入窗口，或按 `⌘O` 打开图片；按 `⌘⇧O` 选择文件夹。

命令行构建（等价于 `run.sh` 的前半段）：

```bash
xcodebuild -project TuYue.xcodeproj -scheme TuYue -configuration Debug \
  -derivedDataPath build -destination 'platform=macOS,arch=arm64' \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES build
```

如果要通过 Finder 双击图片打开看图，可以先在 Finder 中对一张图片选择“打开方式 → 其他…”，选中看图并设置默认应用。项目的 `Info.plist` 已声明 `public.image` 文档类型，但 Launch Services 的首次注册需要在 Mac 上实际安装/运行后验证。

## 手势约定

| 操作 | 行为 |
|---|---|
| 双指捏合 | 以手势位置为锚点缩放 |
| 双指滑动 | 图片放大后平移图片，方向跟随手指 |
| 单指 / 三指拖动 | 移动整个窗口；三指系统拖移同样生效 |
| ← / → | 浏览模式上一张 / 下一张；比较模式切换当前 A/B 侧 |
| 0 | 适合窗口 |
| + / - | 放大 / 缩小 |
| T | 显示/隐藏底部缩略图 |
| I | 显示/隐藏图片信息 |
| ⌘O | 打开图片 |
| ⌘⇧O | 打开文件夹 |
| ⌥⌘C | 复制图片 |
| ⇧⌘C | 复制路径 |
| ⇧⌘R | 在 Finder 中显示 |
| ⌘R | 顺时针旋转 90° |
| ⌥⌘R | 逆时针旋转 90° |
| ⇧⌘H | 水平翻转 |
| ⇧⌘V | 垂直翻转 |
| ⌘K | 裁剪 |
| Esc | 退出全屏 / 确认放弃裁剪 / 关闭窗口（按设置） |
| ⌘W | 关闭窗口（按设置决定是否退出） |
| ⌘Q | 退出看图 |

图片本身不再响应单指拖动。系统“三指拖移”会把三指动作合成为普通鼠标拖动，因此应用无法区分单指与三指：拖动图片区域（含三指）都会移动窗口，这也是 macOS 无标题栏窗口的标准行为。

## 项目结构

```text
TuYue/
├── App/
│   ├── TuYueApp.swift
│   ├── AppDelegate.swift
│   └── TuYueCommands.swift
├── Core/
│   ├── AppModel.swift
│   ├── Models/ImageItem.swift
│   └── Services/
│       ├── ImageLibrary.swift
│       ├── ImageDecoder.swift
│       ├── ImageCache.swift
│       ├── ThumbnailDiskCache.swift
│       ├── ImageDecodePolicy.swift
│       ├── CompareItemResolver.swift
│       ├── AnimationDecoder.swift
│       └── AnimationFrameCache.swift
├── Views/
│   ├── ContentView.swift
│   ├── ImageCanvasView.swift
│   ├── FloatingToolbar.swift
│   ├── GridView.swift
│   ├── CompareView.swift
│   ├── CropView.swift
│   ├── SettingsView.swift
│   ├── FilmstripView.swift
│   ├── InspectorView.swift
│   ├── ThumbnailView.swift
│   └── AnimationPlayer.swift
├── Utilities/
│   ├── GlassStyle.swift
│   ├── ViewportMath.swift
│   ├── UndoStack.swift
│   ├── WindowBehaviorSettings.swift
│   ├── WindowConfigurator.swift
│   ├── ZoomSettings.swift
│   ├── LargeImageSettings.swift
│   └── BookmarkStore.swift
└── TuYue.entitlements   # App Sandbox / 用户选择文件权限

TuYueTests/
├── TestSupport.swift
├── ImageEditorTests.swift
├── ImageDecoderTests.swift
├── ViewportMathTests.swift
├── UndoStackTests.swift
├── ThumbnailDiskCacheTests.swift
├── ZoomSettingsTests.swift
├── CompareExternalTests.swift
├── ImageDecodePolicyTests.swift
├── InteractiveImageNSViewTests.swift
├── ROICacheTests.swift
├── LargeImageSettingsTests.swift
├── BookmarkStoreTests.swift
├── AnimationDecoderTests.swift
└── AnimationPlayerTests.swift

Benchmarks/
└── main.swift          # 性能基准命令行工具（独立 target）
docs/archive/             # 动图 2.0 方案历史稿
run.sh                  # 构建并启动 App
test.sh                 # 构建并运行单元测试
benchmark.sh            # 构建并运行性能基准
release.sh              # Release / DMG / ZIP / 公证打包
RELEASE.md              # 独立分发与签名说明
```

## 性能基准

```bash
./benchmark.sh
```

基准工具会临时生成 24MP / 50MP / 80MP JPEG 和 500 个文件，测量目录枚举、取消响应、预览/缩略图冷热解码、原图解码、超大图保护与内存占用，结束后自动清理临时文件。当前基线见 `docs/PERFORMANCE_BASELINE.md`。

## 当前限制（如实标注）

- 代码版本 1.1.0；当前仓库内 `release.sh` 在无开发者证书时产出 ad-hoc、未公证的 DMG/ZIP，正式外部分发前需要 Developer ID 签名 + 公证。
- 已在 macOS 26.6.2 / Xcode 27.2 / Swift 6.4.2 上通过 `xcodebuild` 编译并实际启动；浏览、网格、双图比较三种模式已用测试图片验证。真实触控板双指捏合、双指滚动和三指系统拖移仍未在 MacBook 触控板上逐项验收，请按 `docs/MAC_ACCEPTANCE_CHECKLIST.md` 完成。
- 图片主画布采用预览优先：首次按窗口像素尺寸解码（最长边不超过 4096），默认整图模式在放大到 100% 以上解码整图；超过物理内存预算（32 GB 约 120 MP）才降采样。局部高清模式改为预览 + ROI。50MP JPEG 打开时进程常驻内存约 140 MB，放大后峰值约 470 MB，切图后会释放上一张原图。导出仍可能因预算降采样，尚未实现导出分块。
- 网格/胶片条缩略图使用内存 + 磁盘二级缓存（`~/Library/Containers/com.jiawang.kantu/Data/Library/Caches/com.jiawang.kantu/Thumbnails`（沙盒容器内），上限 512 MB）；首次冷启动仍需解码原图。
- 动图目前只在浏览模式播放；比较/网格只取首帧。
- 动图的 ImageIO disposal/blend 合成尚未做完整的自动化夹具覆盖；4K/100 帧的正式内存基准尚未补测。
- 比较模式的两侧始终以画面中心对齐；对于构图不同的图片，同步平移只能保证相同的像素位移，不能保证相同的内容区域。
- 批量处理、颜色/亮度调整、编辑历史尚未实现；文件移动到其他文件夹也未实现。
- 已启用 App Sandbox，并通过 security-scoped bookmark 恢复上次打开项；外部对比图使用临时安全作用域，未持久化到下次启动。
- Bundle ID 为 `com.jiawang.kantu`；Release 已启用 Hardened Runtime，但尚未配置 Developer ID 签名与公证（需要开发者证书）。
- RAW 格式是否能解码取决于 macOS ImageIO 对具体相机编码的支持，不能仅凭扩展名保证。

## 文档

- `docs/TECHNICAL_PLAN.md`：技术架构与后续路线。
- `docs/INTERACTION_SPEC.md`：交互和窗口行为规范。
- `docs/MAC_ACCEPTANCE_CHECKLIST.md`：需要在真实 Mac 上完成的验收清单。
- `docs/PERFORMANCE_BASELINE.md`：性能基准环境、方法与基线数据。
- [RELEASE.md](RELEASE.md)：独立分发、签名、公证与 GitHub Release 步骤。
- `docs/archive/ANIMATION_2.0_01.md`、`docs/archive/ANIMATION_2.0_02.md`：动图 2.0 方案历史稿。

## 参考原型

`DesignReference/V0.5-HTML-Prototype.html` 是此前确认的 V0.5 交互原型，供原生开发时对照布局和操作层级。

## 发布前配置

Bundle Identifier 已设为 `com.jiawang.kantu`。正式签名、升级或分发前，请配置 Apple Developer Team，并按 [RELEASE.md](RELEASE.md) 完成 Developer ID 签名与公证。
