这份 **「看图」动图播放 2.0 最终版** 统一了双方的所有约束：采用**单模 2–3 帧环形缓冲 + 24MiB 硬预算**、`**CADisplayLink**` **硬件时钟直驱 `NSView`**，并补齐了 **ImageIO 帧合成兜底** 与 **1.5× 放大防跳帧闭环**。

### 核心目标与红线

- **稳态帧工作集 ≤ 24MiB**（环形缓冲 + 必要时的合成底图）；ImageIO 解码瞬态峰值（`phys_footprint`）单独记录验收。
- **零 SwiftUI 高频重绘**：不将帧位图写入 `@Published`，不进入现有 256MB `ImageCache`，不触发 ROI。
- **不破坏现有交互**：完整保留 `InteractiveImageNSView` 的捏合缩放、双指平移、边界 `clampPan` 与窗口拖动。

### 1. 数据流与模块职责

```text
ImageDecoder
  ├─ animationMetadata(at:)      // 只读帧数、延时、循环、画布尺寸（< 10KB）
  └─ animationFrame(at:index:)   // 按预算尺寸解码（含单画布合成兜底）
         │
         ▼ 串行队列（单解码在途，autoreleasepool，ShouldCache=false）
AnimationFrameRing (actor)       // 统一 2~3 帧环形窗口，硬预算 24MiB
         │
         ▼ CADisplayLink（DisplayLinkProxy 弱引用 + .common RunLoop）
AnimatedImagePlayer (@MainActor) // 定时、预取、跳帧、生命周期 & 1.5x 暂停
         │
         ▼ generation token 校验
InteractiveImageNSView.updateAnimationFrame(_:)
  └─ 仅替换 self.image + needsDisplay = true
```

### 2. 元数据与按预算解帧（`ImageDecoder`）

- **识别与延时**：`CGImageSourceGetCount(source) > 1` 才视为动图；读取 GIF（`UnclampedDelayTime` → `DelayTime`）、APNG（`APNGUnclampedDelayTime` → `APNGDelayTime`）、WebP 对应延时，`<= 0.01s` 兜底 `0.1s` 并 clamp 到 `0.02s...5.0s`。读取 `loopCount`（缺失按无限循环）。首帧仍走现有 `preview` 保证秒开。
- **按槽位反推解码尺寸**：不使用 `CreateImageAtIndex` 解原尺寸，改用 `CGImageSourceCreateThumbnailAtIndex`（`kCGImageSourceShouldCache: false`，应用 EXIF 方向）。
  - 依据显示尺寸与 `canvasPixelSize` 估算单帧字节数 `frameBytes = width * height * 4`：
    - `frameBytes <= 6 MiB`：**3 帧槽位**（单帧上限 `8 MiB`）
    - `frameBytes > 6 MiB`：**2 帧槽位**（如 1080p 约 `7.9 MiB/帧`，2 帧约 `15.8 MiB`；4K 压至约 `2300×1300`，约 `12 MiB/帧`）
  - 若解码后实际 `bytesPerRow * height` 超出单帧预算，下调 `targetPixelSize` 重约束，绝不突破 24MiB。
- **帧合成兜底（解决 ImageIO 增量帧错位）**：
  - 优先测试验证 `CreateThumbnailAtIndex` 对 GIF disposal 与 APNG 局部偏移是否直接输出已合成帧。
  - 若某格式返回未合成的局部帧，在串行解码器内启用单张可复用合成画布（`CGContext`）按帧序叠加并输出统一 `canvasPixelSize`；此时为守住 24MiB 红线，将该格式的 2 帧单帧预算从 `12 MiB` 降为 `8 MiB`（`2 帧窗口 + 1 张合成底图 = 24 MiB`）。

### 3. 统一环形缓存（`AnimationFrameRing`）

- 删除“小图全帧缓存”分支，所有动图统一走 2–3 帧环形窗口（仅保留当前帧与未来 `slots - 1` 帧，不保留历史帧）。
- 仅允许 **1 个解码任务在途**，避免快速切图或拖动时任务堆积；切图、隐藏或收到系统内存压力通知时立即清空未来帧。

### 4. 时钟、生命周期与画布接入

- `**AnimatedImagePlayer**`：
  - 使用 `view.displayLink(target:selector:)` + `DisplayLinkProxy` 弱引用，加入 `.main` RunLoop 的 `.common` 模式（拖拽工具栏或菜单时不卡顿）。
  - 到点时若下一帧已就绪则切帧，未就绪则停留当前帧不阻塞；解码落后超过 1 帧时按时间差直接跳帧追赶。
  - 每次切帧校验 **图片 ID / generation token**，彻底杜绝旧异步回调覆盖新图。
- `**InteractiveImageNSView**`：
  - 新增 `updateAnimationFrame(_ frame: CGImage)`，只更新 `self.image` 并调用 `needsDisplay = true`，严禁调用 `setImage`、`clampPan` 或 `notifyViewportChanged()`。
  - `updateNSView` 在动图播放期间禁止用静态 `image` 覆盖当前帧；`dismantleNSView` 必须 `player.stop()`。

### 5. 状态机与现有功能边界

- **> 1.5× 放大闭环（防跳回第 0 帧）**：
  - 现有 `fullImageAsync` 与 `roiAsync` 均写死只读第 0 帧，**动图模式下全程跳过两者**。
  - 2.0 状态机：`缩放 <= 1.5×` 正常播放 → `缩放 > 1.5×` 自动暂停 `displayLink` 并**锁定放大环形窗口内的当前第 N 帧**（不释放 Ring，避免切回首帧）→ `缩回 <= 1.5×` 重置 `nextDeadline` 并直接 `resume()`。
- **暂停与互斥规则**：
  - 窗口失焦 / 被遮挡 / 退后台、进入网格 / 比较 / 裁剪 / 编辑时自动暂停并销毁 `displayLink`；
  - 系统开启“减少动态效果”时默认暂停在首帧；
  - 比较模式、网格/胶片条均只取第 0 帧；触发旋转/翻转/裁剪时锁定当前可见帧，按现有静态图管线渲染导出。
- `**AppModel**` **状态**：仅新增 `@Published private(set) var animationMetadata: AnimationMetadata?` 与 `@Published var isAnimationPlaying = false`，工具栏据此按需显示播放/暂停控件。

### 6. 实施与验收路径

1. **解码与合成验证**：实现 `ImageDecoder.animationMetadata` 与 `animationFrame`，用 GIF（含 disposal）、APNG（含透明偏移）、动画 WebP 夹具验证合成正确性。
2. **环形缓冲与播放器**：实现 `AnimationFrameRing`（24MiB 预算与 2/3 槽位切换）及 `AnimatedImagePlayer`（`displayLink` + `DisplayLinkProxy` + 跳帧）。
3. **画布与 UI 接入**：接入 `InteractiveImageNSView.updateAnimationFrame`、`AppModel` 1.5× 缩放暂停闭环及 `FloatingToolbar` 播放按钮。
4. **真机指标验收**：用 1080p 300 帧与 4K 100 帧动图配合 Instruments 验证：稳态帧工作集 `≤ 24MiB`、单独记录解码瞬态峰值、SwiftUI 无逐帧重绘、切图/最小化后 Ring 完整释放。