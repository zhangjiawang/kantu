import AppKit
import CoreGraphics
import QuartzCore

/// `CADisplayLink` 的弱引用代理，避免 displayLink 强持有 player 造成循环引用。
private final class DisplayLinkProxy: NSObject {
    weak var player: AnimationPlayer?

    init(player: AnimationPlayer) {
        self.player = player
        super.init()
    }

    @objc func tick(_ link: CADisplayLink) {
        // displayLink 注册在主 RunLoop，回调一定在主线程。
        MainActor.assumeIsolated {
            player?.tick()
        }
    }
}

/// 动图播放器：硬件时钟驱动、单解码在途、2~3 帧环形缓存。
@MainActor
final class AnimationPlayer {
    private enum PauseReason: Hashable {
        case user
        case zoom
        case mode
        case system
    }

    let info: AnimationInfo
    let generation = UUID()

    private weak var view: InteractiveImageNSView?
    private let decoder = AnimationFrameDecoder()
    private let cache = AnimationFrameCache()

    private var targetPixelSize = 1024
    private var timeline: AnimationTimeline?
    private var reasons: Set<PauseReason> = []
    private var isPrepared = false
    private var isReady = false
    private var isStopped = false
    private var isDecoding = false
    private var didReportFailure = false
    private var prefetchTask: Task<Void, Never>?
    private var stillFrameTask: Task<Void, Never>?
    private(set) var currentIndex = 0

    private var link: CADisplayLink?
    private var proxy: DisplayLinkProxy?
    private var memorySource: DispatchSourceMemoryPressure?
    private var observers: [NSObjectProtocol] = []

    private(set) var displayedFrame: CGImage?
    private(set) var isRunning = false

    /// 播放状态变化（播放/暂停/结束）时回调，用于工具栏图标。
    var onStateChange: ((Bool) -> Void)?
    /// 所有窗口帧都无法解码时回调，让 AppModel 回退静态首帧。
    var onFailure: (() -> Void)?

    init(info: AnimationInfo) {
        self.info = info
    }

    // MARK: - 生命周期

    func attach(view: InteractiveImageNSView) {
        self.view = view
        view.beginAnimationFrames(generation: generation)
    }

    /// 先显示首帧，再按 `reasons` 决定是否启动 displayLink。
    func prepare() {
        guard !isPrepared, !isStopped, let view else { return }
        isPrepared = true

        let displayLongest = view.displayTargetPixelSize
        targetPixelSize = AnimationFrameBudget.targetLongestSide(
            canvas: info.pixelSize,
            displayLongestSide: displayLongest
        )
        let frameBytes = AnimationFrameBudget.estimatedFrameBytes(
            canvas: info.pixelSize,
            targetLongestSide: targetPixelSize
        )
        let cacheAllFrames = AnimationFrameBudget.shouldCacheAllFrames(
            frameCount: info.frameCount,
            frameBytes: frameBytes
        )
        let slots = min(
            AnimationFrameBudget.slotCount(frameBytes: frameBytes),
            info.frameCount
        )
        cache.configure(
            frameCount: info.frameCount,
            slotCount: cacheAllFrames ? info.frameCount : slots,
            mode: cacheAllFrames ? .allFrames : .ring
        )

        registerObservers()
        startMemoryPressureMonitor()
        decodeNextMissingFrame()
    }

    func stop() {
        guard !isStopped else { return }
        isStopped = true
        reasons.insert(.system)

        stopLink()
        prefetchTask?.cancel()
        prefetchTask = nil
        stillFrameTask?.cancel()
        stillFrameTask = nil
        isDecoding = false

        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        memorySource?.cancel()
        memorySource = nil

        cache.clear()
        timeline = nil
        displayedFrame = nil
        isReady = false

        view?.endAnimationFrames(generation: generation)
        view = nil
        notifyState()
    }

    // MARK: - 播放控制

    func playByUser() {
        reasons.remove(.user)
        if timeline?.isFinished == true {
            restartFromBeginning()
        }
        updateLink()
    }

    func pauseByUser() {
        reasons.insert(.user)
        updateLink()
    }

    func setZoomPaused(_ paused: Bool) {
        let wasPaused = reasons.contains(.zoom)
        set(paused, reason: .zoom)
        guard paused != wasPaused else { return }
        if paused {
            loadDetailedStillFrame()
        } else {
            stillFrameTask?.cancel()
            stillFrameTask = nil
        }
    }

    func setModePaused(_ paused: Bool) {
        set(paused, reason: .mode)
    }

    func setSystemPaused(_ paused: Bool) {
        set(paused, reason: .system)
    }

    private func set(_ paused: Bool, reason: PauseReason) {
        if paused {
            reasons.insert(reason)
        } else {
            reasons.remove(reason)
        }
        updateLink()
    }

    private func restartFromBeginning() {
        guard let view else { return }
        timeline = AnimationTimeline(
            durations: info.durations,
            loopCount: info.loopCount,
            startIndex: 0,
            startTime: CACurrentMediaTime()
        )
        cache.setCurrent(0)
        currentIndex = 0
        isReady = true
        // 首帧可能已被淘汰，重新解码；到达后会立即显示。
        if let first = cache.frame(at: 0) {
            displayedFrame = first
            view.updateAnimationFrame(first, generation: generation)
        }
        decodeNextMissingFrame()
    }

    private func updateLink() {
        let shouldRun = isPrepared
            && isReady
            && !isStopped
            && reasons.isEmpty
            && timeline?.isFinished != true
            && view != nil

        if shouldRun {
            startLinkIfNeeded()
        } else {
            stopLink()
        }
        notifyState()
    }

    private func startLinkIfNeeded() {
        guard link == nil, let view else { return }
        let proxy = DisplayLinkProxy(player: self)
        let link = view.displayLink(target: proxy, selector: #selector(DisplayLinkProxy.tick(_:)))
        link.add(to: .main, forMode: .common)
        self.proxy = proxy
        self.link = link
        // 每次恢复都重置 deadline，不追补暂停期间的时间。
        timeline?.restart(at: CACurrentMediaTime())
        isRunning = true
    }

    private func stopLink() {
        link?.invalidate()
        link = nil
        proxy = nil
        isRunning = false
    }

    private func notifyState() {
        onStateChange?(isRunning)
    }

    // MARK: - 时钟与预取

    fileprivate func tick() {
        guard isRunning, var timeline else { return }
        let now = CACurrentMediaTime()

        let newIndex = timeline.advance(to: now)
        self.timeline = timeline
        guard let newIndex else {
            if timeline.isFinished {
                updateLink()
            } else {
                decodeNextMissingFrame()
            }
            return
        }

        cache.setCurrent(newIndex)
        currentIndex = newIndex
        if let image = cache.frame(at: newIndex) {
            displayedFrame = image
            view?.updateAnimationFrame(image, generation: generation)
        }
        // 未就绪时保留当前帧，不阻塞时钟；解码完成后会直接跳到应显示的帧。
        decodeNextMissingFrame()
    }

    /// 同一时刻只允许一个解码在途，按“当前帧 → 未来帧”的顺序补齐。
    /// 放大暂停时解码当前帧的高清静态版本；只保留这一帧，不进入播放 ring。
    private func loadDetailedStillFrame() {
        guard !isStopped, let view else { return }
        prefetchTask?.cancel()
        prefetchTask = nil
        isDecoding = false
        cache.clearFuture()

        stillFrameTask?.cancel()
        let index = timeline?.index ?? currentIndex
        let target = AnimationFrameBudget.stillTargetLongestSide(canvas: info.pixelSize)
        let url = info.url
        let generation = generation
        stillFrameTask = Task { [weak self] in
            guard let self else { return }
            let image = await self.decoder.frame(
                at: url,
                index: index,
                targetPixelSize: target
            )
            guard
                !Task.isCancelled,
                !self.isStopped,
                self.reasons.contains(.zoom),
                self.view === view,
                self.generation == generation
            else { return }
            guard let image else { return }
            self.displayedFrame = image
            self.currentIndex = index
            view.updateAnimationFrame(image, generation: generation)
        }
    }

    private func reportFailure() {
        guard !didReportFailure else { return }
        didReportFailure = true
        stopLink()
        onFailure?()
    }

    private func decodeNextMissingFrame() {
        guard !isDecoding, !isStopped, isPrepared else { return }
        guard let index = cache.missingWindowIndices().first else { return }

        isDecoding = true
        let target = targetPixelSize
        let url = info.url
        let generation = generation

        prefetchTask = Task { [weak self] in
            guard let self else { return }
            let image = await self.decoder.frame(at: url, index: index, targetPixelSize: target)
            guard !Task.isCancelled, !self.isStopped, self.generation == generation else { return }

            self.isDecoding = false
            if let image {
                self.cache.store(image, at: index)
                if self.timeline == nil {
                    self.timeline = AnimationTimeline(
                        durations: self.info.durations,
                        loopCount: self.info.loopCount,
                        startIndex: index,
                        startTime: CACurrentMediaTime()
                    )
                }
                if self.timeline?.index == index {
                    self.currentIndex = index
                }
                if let timeline = self.timeline, timeline.index == index {
                    self.displayedFrame = image
                    self.view?.updateAnimationFrame(image, generation: generation)
                }
                if !self.isReady {
                    self.isReady = true
                    self.updateLink()
                }
            } else {
                self.cache.markFailed(index)
                if !self.isReady,
                   self.cache.cachedIndices.isEmpty,
                   self.cache.missingWindowIndices().isEmpty {
                    self.reportFailure()
                    return
                }
            }
            self.decodeNextMissingFrame()
        }
    }

    // MARK: - 系统状态

    private func registerObservers() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.setSystemPaused(true) }
        })
        observers.append(center.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshSystemPause() }
        })
        observers.append(center.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshSystemPause() }
        })
        refreshSystemPause()
    }

    private func refreshSystemPause() {
        let active = NSApp.isActive
        let visible = view?.window?.occlusionState.contains(.visible) ?? true
        setSystemPaused(!(active && visible))
    }

    private func startMemoryPressureMonitor() {
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.cache.clearFuture()
            }
        }
        source.resume()
        memorySource = source
    }
}
