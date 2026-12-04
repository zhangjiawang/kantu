# 看图动图播放 2.0 最终版

定稿原则：**采用 C 的分层与格式处理，采用 D 的字节预算；不再保留 8MP × 3 帧 × 64MB 这组互相矛盾的参数。**

## 1. 目标与边界

- 保留现有捏合缩放、平移、边界限制、ROI 静态管线；
- 动图不进入 256MB `ImageCache`，不触发 ROI；
- 帧更新不经过 SwiftUI `@Published`；
- **帧缓存硬预算 20MiB**，整体动画增量目标 ≤25MB；
- 1080p 常规动图稳定播放，4K 动图降采样播放；
- 超过 1.5× 暂停播放，转静态高清单帧；
- GIF / APNG / WebP 支持检测，无法可靠解码时回退静态首帧；
- 比较模式、网格、编辑默认只取首帧/当前帧。

> 25MB 指“动图相关增量”，不是整个 App RSS。ImageIO 内部解码瞬态必须用 Instruments 单独验收；如果某格式解码瞬态超预算，就降低目标尺寸或回退静态。

## 2. 总体架构

```text
ImageDecoder
  ├─ animationInfo(at:)            只读元数据
  ├─ animationFrame(at:index:target:) 按显示尺寸解帧
  └─ AnimationFrameCompositor      仅当 ImageIO 返回未合成帧时启用

AnimationFrameCache (actor)
  ├─ 小动图全帧模式：总字节 ≤16MiB
  └─ 大动图环形模式：2~3 槽，总字节 ≤20MiB

AnimationPlayer (@MainActor)
  ├─ NSView.displayLink 绝对时间驱动
  ├─ 单在途预取 + 超时跳帧
  └─ 生命周期、无障碍、1.5× 暂停

InteractiveImageNSView
  └─ setAnimationFrame(_:)
       self.image = frame
       needsDisplay = true
```

## 3. 解码层

### 元数据

```swift
struct AnimationInfo: Equatable {
    let url: URL
    let frameCount: Int
    let durations: [TimeInterval]
    let loopCount: Int        // 0 = 无限
    let pixelSize: CGSize
    let type: UTType
}
```

- `CGImageSourceGetCount(source) <= 1`：返回 nil，走现有静态管线；
- 延时读取顺序：
  - GIF：`UnclampedDelayTime` → `DelayTime`
  - APNG：`APNGUnclampedDelayTime` → `APNGDelayTime`
  - WebP：对应 delay 字段
- `<= 0.01s` 按 0.1s；限制在 `0.02s…5s`；
- loopCount 缺失按无限循环；
- 只读元数据，不解码帧；
- 首帧仍由现有 preview 管线立即显示。

### 帧解码

```swift
animationFrame(
    at url: URL,
    index: Int,
    targetPixelSize: Int
) -> (image: CGImage, bytes: Int)?
```

- 使用 `CGImageSourceCreateThumbnailAtIndex`；
- 必须带 `WithTransform`；
- `targetPixelSize` 由显示尺寸和帧预算共同决定；
- 串行队列/actor 解码，`autoreleasepool` 包裹；
- 同一时刻只允许一个解码在途；
- 解码完成后按 `bytesPerRow * height` 计算实际成本；
- `CGImageSource` 使用 `ShouldCache=false`，避免 ImageIO 内部再缓存一份。

### 帧合成兜底

先对三种格式做夹具验证：

- GIF：`DoNotDispose`、`RestoreToBackground`、`RestoreToPrevious`；
- APNG：帧偏移、透明、不同帧尺寸；
- WebP：动画帧数量、合成结果、延时。

验证 `CreateThumbnailAtIndex` 是否返回**已合成画布帧**：

- 已合成：直接使用；
- 未合成：启用 `AnimationFrameCompositor`，用一块复用 `CGContext` 按 disposal/blend 叠加；
- 合成画布必须计入预算；如果画布本身已超过 20MiB，回退静态首帧；
- **不使用 `CGAnimateImageAtURLWithBlock` 作为正式播放后端**：它主要面向 GIF/APNG，主队列回调和内部缓存不可控，无法与 displayLink、暂停、3 帧预算共存。它最多作为测试对照。

## 4. 帧预算：最终公式

```text
frameBudget = 20 MiB          // 给帧缓存
frameBytes  = width × height × 4
slots       = min(3, max(2, floor(frameBudget / frameBytes)))
```

并强制：

```text
frameBytes <= frameBudget / 2 = 10 MiB
```

也就是单帧最多约 **2.5MP**：

| 场景      |                 解码目标 |   单帧 | 槽位 | 总帧缓存 |
| --------- | -----------------------: | -----: | ---: | -------: |
| 1080p     |                1920×1080 | 7.9MiB |    2 |  15.8MiB |
| 1600×1000 |                1600×1000 | 6.1MiB |    3 |  18.3MiB |
| 4K        | 约 2.5MP（如 2100×1200） | 9.6MiB |    2 |  19.2MiB |
| 8MP 原图  |             降到约 2.5MP | 9.6MiB |    2 |  19.2MiB |

**不再出现“8MP 单帧 32MB × 3 帧”的配置。**

## 5. 双模式缓存

### 小动图全帧模式

条件：

```text
frameCount × estimatedFrameBytes <= 16 MiB
frameCount <= 240
```

- 缓存全部帧；
- 首轮解码后循环不再重复解压；
- 仍由 displayLink 控制播放节奏；
- 全帧缓存不使用 24MB 上限，留 4MB 给当前帧引用、元数据和对象开销。

### 大动图环形模式

- 槽位按上面的公式取 2 或 3；
- 只保留当前帧和未来帧，不保留上一帧；
- 预取 `slots - 1` 帧；
- 总字节超过 20MiB 时立即降低 `targetPixelSize`，不能只靠淘汰；
- 内存压力通知：清空未来帧，保留当前显示帧。

缓存 key：

```text
fileSignature + frameIndex + targetPixelSize
```

## 6. displayLink 播放器

```swift
@MainActor
final class AnimationPlayer {
    weak var view: InteractiveImageNSView?
    private var link: CADisplayLink?
    private var proxy: DisplayLinkProxy?
    private var nextDeadline: CFTimeInterval = 0
}
```

### 时钟

- `view.displayLink(target:selector:)`；
- `add(to: .main, forMode: .common)`；
- 用绝对 deadline，不用“每帧累加经过时间”；
- callback 中只在 `CACurrentMediaTime() >= nextDeadline` 时切换帧；
- 120Hz 屏幕不会盲目 120fps 换图；
- 下一帧未准备好时保留当前帧，不排队；
- 解码明显落后时按累计时间跳到应显示的帧，宁可丢帧不补帧；
- 暂停/恢复时重置 deadline，不追补暂停期间的时间。

### 生命周期

- `CADisplayLink` 通过 weak proxy 持有 player，避免循环引用；
- `dismantleNSView`、切图、进入网格/比较/裁剪时 `stop()`；
- `stop()`：invalidate link、清空 ring、释放 player；
- 旧 player 的回调必须校验图片 ID/generation，不能覆盖新图；
- 窗口失焦、被遮挡、App 后台、系统“减少动态效果”时暂停；
- 用户缩放超过 1.5× 时暂停。

## 7. 画布接入

`InteractiveImageNSView` 新增：

```swift
func setAnimationFrame(_ frame: CGImage) {
    self.image = frame
    needsDisplay = true
}
```

明确不做：

- 不调用 `setImage(_:identifier:pixelSize:)`；
- 不重置 `zoomScale` / `panOffset`；
- 不调用 `clampPan`；
- 不触发 `notifyViewportChanged()`；
- 不触发 ROI。

`updateNSView` 在动画播放期间跳过静态 `image` 回写，避免 SwiftUI 覆盖当前帧。

### 1.5× 策略

- ≤1.5×：播放显示尺寸帧；
- >1.5×：暂停并释放 ring，解码**当前帧的一张高清静态图**（单帧可临时超出 20MiB 帧预算）；
- 缩回 ≤1.5×：释放高清静态帧，重建 ring，恢复播放；
- 这样播放阶段内存可控，放大查看时只承担一张静态帧。

## 8. AppModel 与 UI

只增加粗粒度状态：

```swift
@Published private(set) var animationInfo: AnimationInfo?
@Published var isAnimationPlaying = false
```

- 每帧 `CGImage` 绝不进入 `@Published`；
- 工具栏仅在 `animationInfo != nil` 时显示“播放/暂停”和“动图”标识；
- 默认自动播放；系统开启“减少动态效果”时默认暂停在首帧；
- 切图、编辑、网格、比较时把 `isAnimationPlaying` 置 false；
- 暂停用于编辑时，通过一次性回调把当前帧交给 `ImageEditor`，不是逐帧发布。

## 9. 功能边界

| 功能        | 行为                           |
| ----------- | ------------------------------ |
| 浏览        | 播放动图，保留所有手势         |
| 网格/胶片条 | 第 0 帧缩略图，不解析动画      |
| 比较模式    | 第 0 帧静态；v2.0 不做双播放器 |
| 编辑/裁剪   | 暂停，锁定当前帧；导出静态图   |
| 超大图 ROI  | 动图期间禁用；静态模式恢复     |
| 沙盒        | 复用当前 URL 的 security scope |
| WebP 不支持 | 回退首帧，隐藏播放控件         |

比较模式先不做双播放器，是为了避免两份 ring 把总内存翻倍；后续如需双动图，另立预算。

## 10. 验收指标

1. 1080p 300 帧 GIF/WebP：帧缓存 ≤16MiB，动画增量目标 ≤25MB；
2. 4K 100 帧：解码目标约 2.5MP，帧缓存 ≤20MiB，播放不因淘汰当前帧卡死；
3. 播放期间 SwiftUI 不因帧变化重绘；
4. 缩放、平移、边界、捏合锚点全部保持；
5. 切图/网格/裁剪/最小化后 displayLink 停止、ring 释放；
6. GIF disposal、APNG 偏移、WebP 帧合成测试通过；
7. 1.5× 暂停/恢复状态机无跳帧、无旧帧覆盖；
8. 用 `phys_footprint` 记录稳态与解码瞬态，瞬态超 25MB 必须记录并调低目标尺寸。

## 11. 实施顺序

1. `AnimationInfo` + 三格式元数据/合成夹具；
2. `AnimationFrameCache`：16MiB 全帧模式 + 20MiB 环形模式 + 淘汰测试；
3. `animationFrame` 按显示尺寸解码 + 8MP/2.5MP 预算；
4. `AnimationPlayer` + displayLink + weak proxy；
5. `InteractiveImageNSView.setAnimationFrame`；
6. AppModel/工具栏/1.5×/生命周期；
7. 1080p、4K、100 帧、GIF/APNG/WebP 内存与掉帧验收。

这版的关键数字只有两个：**单帧 ≤10MiB、帧缓存 ≤20MiB**；小动图再用 16MiB 全帧旁路。其余 displayLink、缓存、缩放和生命周期都围绕这两个约束展开。