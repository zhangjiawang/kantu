# 看图 V1.0 技术方案

## 1. 技术基线

- Swift + SwiftUI：应用状态、工具栏、网格与比较界面。
- AppKit：窗口样式、原生事件、图片画布的缩放与平移。
- ImageIO：图片源读取、完整 CGImage 解码、缩略图和元数据。
- UniformTypeIdentifiers：识别图片类型。
- UserDefaults：轻量偏好（例如最大缩放）；后续需要更多结构化设置时再迁移。

## 2. 架构分层

### App 层

`TuYueApp` 创建主窗口并注入唯一的 `AppModel`。`AppDelegate` 接收 Finder 传入的文件 URL。

### 状态层

`AppModel` 管理当前文件夹图片列表、选中图片、浏览模式、缩放比例、面板可见性、筛选排序和比较两侧选择。视图不直接操作文件系统。

### 服务层

- `ImageLibrary`：枚举目录、过滤受支持图片、建立文件项。
- `ImageDecoder`：使用 ImageIO 解码原图/缩略图，读取尺寸和 EXIF 基础信息。

### 视图层

- `ImageCanvasView`：AppKit 自定义画布，负责渲染、触控板缩放、精确滚动平移和空格拖动。
- `FloatingToolbar`：所有模式共用的悬浮主工具栏；仅上下文操作随模式变化。
- `GridView`、`CompareView`：独立内容模式，不复用单图浏览画布的工具栏层级。
- `FilmstripView`、`InspectorView`：按需叠加于图片画布，不参与画布布局尺寸计算。

## 3. 窗口设计

主窗口使用带标题栏的 NSWindow 样式并启用 `.fullSizeContentView`，将 titlebar 设为透明且隐藏标题文字，隐藏标准交通灯按钮。这样 SwiftUI/AppKit 内容覆盖整个窗口内容区域，同时保留系统窗口生命周期、缩放边框和全屏行为。

0.2.1 起图片不再响应单指拖动，`isMovableByWindowBackground` 改为 true：拖动图片区域（包括系统三指拖移合成的拖动）移动整个窗口。图片平移只由双指滚动完成。

## 4. 图片画布和坐标

- 原图坐标以像素为单位。
- 窗口坐标以 AppKit point 为单位。
- 适应窗口比例：`min(viewWidth / imageWidth, viewHeight / imageHeight)`。
- 用户缩放比例以 1.0 表示“适合窗口”。
- 0.3.1 起捏合缩放以画布中心为锚点，只改变缩放比例、不改变平移量；平移只由双指滚动触发，避免捏合时图片漂移。
- 0.3.2 起最大缩放由设置项 `TuYue.maxZoomPercent` 控制（0 表示无限制），默认 3200%，浏览和比较模式共用。
- 0.3.3 起比较模式捏合以指针为锚点，浏览模式保持中心锚点；所有平移都按图片边界 clamp，避免拖出视野。
- 0.3.4 起捏合锚点在 `phase == .began` 时固定，整个手势期间不再重新读取指针位置；捏合期间完全忽略滚动事件，防止触控板附带滚动量造成平移漂移。
- 图片偏移量在视图坐标中保存；回到 1.0 时归零。

## 5. 手势分配

- `magnify(with:)` 接收捏合缩放事件，按画布中心缩放，期间短暂忽略滚动事件。
- `scrollWheel(with:)` 仅在 `hasPreciseScrollingDeltas` 且缩放大于适合窗口时用于两指平移。
- 双指滚动直接映射为图片位移，方向跟随手指；不再使用空格或单指拖动平移。
- 三指拖动不注册应用级识别，交给窗口系统移动整个窗口。

## 6. 图片加载策略

0.2 已实现（`ImageDecoder` + `ImageCache`）：

1. 打开图片时先解码“适合当前窗口像素尺寸”的预览（最长边 1600–4096），让画面尽快出现。
2. 用户放大到 105% 以上时，在后台解码原图并替换画布内容；解码失败保留预览。
3. 预加载当前图片前后各两张预览图，切图时取消过期任务。
4. `NSCache` 按 URL + 目标像素尺寸 + 修改时间缓存，总成本上限 256 MB。
5. 切图时淘汰上一张的原图缓存，避免多张高分辨率位图同时驻留。
6. 目录枚举在后台任务执行，逐文件检查 `Task.isCancelled`，打开新目录会取消旧扫描。

后续（0.3+）方向：按视口/图块分级解码、磁盘缩略图缓存、窗口尺寸变化后重新取样。

## 7. 文件权限与发布

当前工程关闭 App Sandbox，先用于个人开发和 Developer ID 分发验证。若计划 Mac App Store 发布，必须补齐：

- App Sandbox 与 User Selected File 权限。
- 文件/文件夹 security-scoped bookmark 的创建、保存、恢复、失效处理。
- 对目录枚举授权边界进行测试。
- 删除操作使用系统 Trash API，并提供明确反馈和可撤销范围。

## 8. 迭代路线

### Native 0.1（本包）

原生窗口、单图、打开文件/文件夹、方向键、缩放/平移、网格、双图选择、信息/缩略图浮层。

### Native 0.2（已完成，2026-12-03）

预加载、NSCache、渐进式解码、可取消文件夹枚举、性能基准。基线数据见 `docs/PERFORMANCE_BASELINE.md`，可用 `./benchmark.sh` 复现。

### Native 0.3（已完成，2026-12-03）

完整双图同步缩放/平移、比较交换、按像素尺寸一致对比。实现方式：两侧以原图像素尺寸计算共享“适合窗口”基准，缩放使用同一倍率；平移量共享；新增 A/B 交换与 1:1/适合切换。

### Native 0.4（已完成，2026-12-03）

复制路径、复制图片、Finder 定位、移入废纸篓、撤销移动/删除。实现方式：`FileActions` 封装粘贴板、Finder 与 Trash API；`AppModel` 维护废纸篓操作栈和浮层反馈，撤销时把文件移回原路径。

### Native 1.1.0（已完成，2026-12-04）

动图播放：`AnimationDecoder` 解析 GIF/APNG/WebP 帧元数据；`AnimationFrameCache` 提供 16MiB 全帧模式和 20MiB/2–3 帧环形模式；`AnimationPlayer` 用 `NSView.displayLink` 直驱 `InteractiveImageNSView.updateAnimationFrame`。超过 1.5× 暂停并解码当前帧高清静态图；帧合成依赖 ImageIO 已合成输出，disposal/blend 仍需完整夹具验收。

### Native 0.9.0（已完成，2026-12-04）

沙盒与书签：启用 App Sandbox 和用户选择文件读写；`BookmarkStore` 保存上次打开项的 security-scoped bookmark，启动后恢复。打开文件夹/单文件、外部对比图分别持有/释放安全作用域；单文件授权无法枚举父目录时退化为单图浏览。Developer ID 签名、公证与正式 Bundle ID 待证书/域名确定后处理。

### Native 0.8.5（已完成，2026-12-04）

大图体验回退方案：`LargeImageSettings` 默认整图优先，ROI 改为可选；`ImageDecodePolicy` 按物理内存给出整图预算，32 GB 约 120 MP，超过才降采样；整图单边上限提高到 65536。Canvas 绘制时只裁出可见源区域，避免 CoreGraphics 对超大整图走降采样路径；78MP 长截图整图滚动保持稳定清晰。

### Native 0.8.4（已完成，2026-12-04）

ROI 历史缓存：`ROICache` 以图片 ID + 归一化区域保存最近 ROI，LRU 成本上限 192 MB/12 块；视口变化先查包含关系，命中直接显示，未命中再解码。切图清空缓存；编辑/裁剪只清显示，不清缓存。

### Native 0.8.3（已完成，2026-12-04）

修复 ROI Y 轴翻转：`ImageDecoder.roiAsync` 用于 Core Image 的裁剪 rect 已转换到左下坐标，但返回给画布的归一化 rect 又使用左下坐标，造成上下镜像；现在返回请求的左上 rect，滚动后 ROI 正确跟随。新增非对称纵向 ROI 测试。

### Native 0.8.2（已完成，2026-12-04）

修复 ROI 绘制刷新：`InteractiveImageNSView` 的 ROI 属性变更原先没有触发 `needsDisplay`，导致解码完成但画面仍是预览；现在 `roiImage`/`roiSourceRect` 的 `didSet` 主动重绘，并增加 NSView 级回归测试。

### Native 0.8.1（已完成，2026-12-04）

浏览模式 ROI：预览图作 overview；画布回调归一化可见矩形；AppModel 仅当源区域不超过 2400 万像素时，用 `CIImage` 裁剪 + `CIContext` 渲染可见区域，120ms 防抖并取消过期任务；NSView 将 ROI 按源矩形叠加到预览上。超大图不再整图 fullImage 解码，导出仍保留 6400 万像素保护。

### Native 0.8.0（已完成，2026-12-04）

大图保护与拆分起步：`ImageDecodePolicy` 统一 6400 万像素/16384 长边阈值，`ImageDecoder.fullImage` 超出时降采样并保留方向；浏览与导出提示降采样。抽出 `CompareItemResolver` 作为比较状态拆分第一步。80MP 基准验证长边 8944、位图 244 MB、峰值 628 MB；分块解码仍待评估。

### Native 0.7.1（已完成，2026-12-04）

跨目录对比：比较模式每侧可持有一个外部 `ImageItem`，通过打开面板或 Finder 拖入设置；`compareLeftItem/compareRightItem` 统一解析外部图与图库索引，A/B 菜单、画布、交换和目标图操作复用该解析。外部图不进入图库，移入废纸篓引导回 Finder。

### Native 0.7.0（已完成，2026-12-04）

缩略图磁盘缓存与浏览锚点：`ThumbnailDiskCache` actor 以 URL+mtime+尺寸为键缓存 PNG，原子写入并按容量清理；`ThumbnailView` 走 `thumbnailAsync` 二级缓存。`PinchAnchorMode` 增加窗口中心/鼠标指针设置，浏览画布读取 UserDefaults，比较模式固定指针。新增缓存与设置测试。

### Native 0.6.3（已完成，2026-12-04）

图像管线与测试：`ImageEditor` 按源图位深/色彩空间创建 context，RGB 保留 ICC 与 16-bit，CMYK/灰度回退到 RGB；导出复制 EXIF/GPS/TIFF/DPI 并归一化方向；`ImageDecoder` 记录原图 cache key，切图淘汰不再主线程读文件头；新增 `TuYueTests` target 和 `test.sh`，覆盖色彩、元数据、裁剪、平移边界与缓存键。

### Native 0.6（已完成，2026-12-03）

窗口行为设置：Esc 关闭、关闭窗口时退出。实现上用 `WindowBehaviorSettings` 持久化两个开关；AppDelegate 的本地键盘监听处理 Esc；把系统「关闭」菜单项的 action 重定向到自定义关闭逻辑，确保 ⌘W 也经过未导出编辑确认；`applicationShouldTerminateAfterLastWindowClosed` 按设置决定是否保留 App。网格模式不响应 Esc，避免与搜索框冲突。

### Native 0.5（已完成，2026-12-03）

裁剪、旋转/翻转、另存为、常用格式导出。实现方式：`ImageEditor` 用 CoreGraphics 做旋转/翻转与归一化裁剪，ImageIO 导出 PNG/JPEG/HEIC/TIFF；`CropView` 提供全屏裁剪层；编辑只改显示，导出另存新文件。

### V1.0

兼容性、无障碍、异常恢复、签名、公证和发布文档。
