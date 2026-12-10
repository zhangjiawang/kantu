import AppKit
import Darwin
import Combine
import Foundation
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics

struct AppToast: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let canUndo: Bool
}

struct FolderAccessRequest: Identifiable {
    let id = UUID()
    let fileURL: URL
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    /// 预览图与大图切换的滞回阈值：放大到 1.10 才用大图，缩回 1.03 以下再用预览图。
    private static let previewToFullZoom: CGFloat = 1.10
    private static let fullToPreviewZoom: CGFloat = 1.03

    @Published private(set) var images: [ImageItem] = []
    @Published var currentIndex: Int = 0
    @Published var mode: ViewerMode = .browse
    @Published var currentImage: CGImage?
    /// 低倍率保留的预览位图；高倍率显示 currentImage（原图或降采样大图）。
    @Published private(set) var previewImageForCurrentItem: CGImage?
    @Published private(set) var previewImageItemID: String?
    @Published private(set) var usesPreviewImage = true
    /// 与“当前实际显示的位图”同步的画布标识，切图时不会在加载完成前提前变化。
    @Published private(set) var canvasImageID: String?
    private var canvasImageItemID: String?
    @Published private(set) var editedImage: CGImage?
    @Published private(set) var editState = ImageEditState()
    /// 已应用裁剪/变换后的编辑基图；后续旋转、翻转基于它继续处理。
    private var editBaseImage: CGImage?
    /// 已烘焙的编辑阶段；保存时在原始全分辨率图上按顺序重放。
    private var editSegments: [ImageEditState] = []
    /// 当前编辑结果是否已经成功保存；保存后不再重复提示未保存。
    private var editWasExported = false
    @Published private(set) var editRevision = 0
    /// 编辑撤销/重做栈。仅在浏览模式、同一张图内有效，切图时清空。
    private struct EditSnapshot {
        let state: ImageEditState
        let baseImage: CGImage?
        let segments: [ImageEditState]
    }
    private var editUndoStack: [EditSnapshot] = []
    private var editRedoStack: [EditSnapshot] = []
    @Published private(set) var canUndoEdits = false
    @Published private(set) var canRedoEdits = false
    @Published private(set) var isCropping = false
    /// 卷帘分割线拖拽期间关闭窗口背景拖动，避免拖分割线变成拖窗口。
    @Published private(set) var isDividerDragging = false
    @Published private(set) var cropSourceImage: CGImage?
    @Published private(set) var cropInitialRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    @Published var isLoading = false
    @Published var isScanning = false
    @Published var loadError: String?
    @Published var toast: AppToast?
    @Published private(set) var canUndoFileOperation = false
    @Published var zoomScale: CGFloat = 1 {
        didSet {
            // 动图模式全程绕开静态整图/ROI 管线，避免被第 0 帧覆盖。
            if animationInfo != nil {
                animationPlayer?.setZoomPaused(zoomScale > 1.5)
                return
            }
            updatePreviewImagePreference()
            guard !isCanvasMagnifying else { return }
            guard zoomScale > Self.previewToFullZoom else { return }
            loadFullResolutionIfNeeded()
        }
    }
    @Published private(set) var animationInfo: AnimationInfo?
    @Published private(set) var isAnimationPlaying = false
    @Published var showToolbar = false
    @Published var showFilmstrip = false
    @Published var showInspector = false
    @Published var folderAccessRequest: FolderAccessRequest?
    @Published var isToolbarHovered = false
    @Published var searchText = ""
    @Published var sortOrder: ImageSortOrder = .name
    @Published var compareLeftIndex = 0
    @Published var compareRightIndex = 1
    @Published private(set) var compareLeftExternal: ImageItem?
    @Published private(set) var compareRightExternal: ImageItem?
    @Published var compareActiveSide: CompareSide = .left
    @Published var syncCompareZoom = true
    @Published var compareLayout: CompareLayout = .sideBySide
    @Published var compareZoomScale: CGFloat = 1
    @Published var compareLeftZoomScale: CGFloat = 1
    @Published var compareRightZoomScale: CGFloat = 1
    @Published var comparePanOffset = CGPoint.zero
    @Published var compareLeftPanOffset = CGPoint.zero
    @Published var compareRightPanOffset = CGPoint.zero

    @Published private(set) var compareLeftBaseScale: CGFloat = 1
    @Published private(set) var compareRightBaseScale: CGFloat = 1

    private var currentLoadToken = UUID()
    private var toolbarHideTask: Task<Void, Never>?
    private var lastToolbarActivity: TimeInterval = 0
    private var scanTask: Task<Void, Never>?
    private var folderMonitor: DispatchSourceFileSystemObject?
    private var folderMonitorURL: URL?
    private var folderRefreshTask: Task<Void, Never>?
    private var previewTask: Task<Void, Never>?
    private var fullResolutionTask: Task<Void, Never>?
    private var preloadTasks: [Task<Void, Never>] = []
    private var fullResolutionTarget: String?
    @Published private(set) var isCanvasMagnifying = false
    private var fullResolutionLoadedFor: String?
    private var lastFullResolutionURL: URL?
    private var downsampledNoticeItemID: String?
    private var editRenderTask: Task<Void, Never>?
    private var editRenderToken = UUID()
    private var roiTask: Task<Void, Never>?
    private var roiDebounceTask: Task<Void, Never>?
    private var roiToken = UUID()
    private weak var animationView: InteractiveImageNSView?
    private var animationPlayer: AnimationPlayer?
    private var animationInfoTask: Task<Void, Never>?
    private var frozeAnimationForEditing = false
    private var orientedSizeCache: (itemID: String, size: CGSize)?
    private let roiCache = ROICache()
    private var activeSecurityScope: URL?
    private var compareLeftScope: URL?
    private var compareRightScope: URL?
    private var currentFolderURL: URL?
    private var toastTask: Task<Void, Never>?
    private var slideshowTask: Task<Void, Never>?
    @Published private(set) var isSlideshowPlaying = false
    @Published private(set) var sampledColor: SampledColor?
    @Published var colorCopyFormat: ColorCopyFormat = ColorCopySettings.defaultValue
    private var trashOperations = UndoStack<TrashOperation>()
    @Published private(set) var minimumWindowWidth: CGFloat = 0
    @Published private(set) var roiImage: CGImage?
    @Published private(set) var roiSourceRect: CGRect = .zero
    var isPresentingConfirmation = false
    private var defaultsObserver: NSObjectProtocol?
    private var lastLargeImageMode = LargeImageSettings.defaultMode

    private struct TrashOperation {
        let item: ImageItem
        let trashURL: URL?
        let originalIndex: Int
        let wasCurrent: Bool
        let compareSide: CompareSide?
    }

    private init() {
        ZoomSettings.registerDefaults()
        WindowBehaviorSettings.registerDefaults()
        LargeImageSettings.registerDefaults()
        SlideshowSettings.registerDefaults()
        ColorCopySettings.registerDefaults()
        colorCopyFormat = ColorCopySettings.current
        lastLargeImageMode = LargeImageSettings.mode
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSettingsChanged()
            }
        }
    }

    deinit {
        folderRefreshTask?.cancel()
        folderMonitor?.cancel()
        if let defaultsObserver {
            NotificationCenter.default.removeObserver(defaultsObserver)
        }
    }

    var currentItem: ImageItem? {
        guard images.indices.contains(currentIndex) else { return nil }
        return images[currentIndex]
    }

    var compareLeftItem: ImageItem? {
        CompareItemResolver.item(external: compareLeftExternal, images: images, index: compareLeftIndex)
    }

    var compareRightItem: ImageItem? {
        CompareItemResolver.item(external: compareRightExternal, images: images, index: compareRightIndex)
    }

    /// 画布显示的图片；有未保存编辑时使用渲染后的版本。
    /// 低倍率优先用预览图，避免大图重采样拖慢捏合；高倍率切回大图。
    var displayImage: CGImage? {
        if hasEdits { return editedImage ?? editBaseImage ?? currentImage }
        // 捏合全程用预览图：即使大图已缓存，也不要在刚过阈值时画近整张 120MP 位图。
        if (isCanvasMagnifying || usesPreviewImage),
           let itemID = currentItem?.id,
           previewImageItemID == itemID,
           let previewImageForCurrentItem {
            return previewImageForCurrentItem
        }
        return currentImage
    }

    private func clearPreviewImage() {
        previewImageForCurrentItem = nil
        previewImageItemID = nil
    }

    /// 用滞回阈值切换预览图/大图，避免临界倍率附近来回抖动。
    private func updatePreviewImagePreference() {
        guard animationInfo == nil else { return }
        if usesPreviewImage {
            if zoomScale > Self.previewToFullZoom {
                usesPreviewImage = false
            }
        } else if zoomScale < Self.fullToPreviewZoom {
            usesPreviewImage = true
        }
    }

    /// 当前操作目标：浏览/网格用选中图片，比较模式用 A/B 中当前选中的一侧。
    var targetItem: ImageItem? {
        if mode == .compare {
            return compareActiveSide == .left ? compareLeftItem : compareRightItem
        }
        return currentItem
    }

    var currentMetadata: ImageMetadata {
        guard let item = currentItem else { return .empty }
        return ImageDecoder.metadata(at: item.url)
    }

    /// 工具栏宽度 + 左右各 10pt 的窗口最小宽度。
    /// 允许回落（如从网格切回浏览、动图播放按钮消失），用滞回阈值避免布局抖动。
    func reportToolbarWidth(_ width: CGFloat) {
        let needed = ceil(width) + 20
        let hysteresis: CGFloat = 8
        if needed > minimumWindowWidth || needed < minimumWindowWidth - hysteresis {
            minimumWindowWidth = needed
        }
    }

    var currentFolderName: String {
        currentItem?.url.deletingLastPathComponent().lastPathComponent ?? "未打开图片"
    }

    var zoomText: String {
        zoomScale <= 1.01 ? "适合窗口" : "\(Int((zoomScale * 100).rounded()))%"
    }

    var filteredImages: [ImageItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var result = images.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        switch sortOrder {
        case .name:
            result.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .fileSize:
            result.sort { $0.fileSize > $1.fileSize }
        case .modified:
            result.sort { ($0.modifiedDate ?? .distantPast) > ($1.modifiedDate ?? .distantPast) }
        }
        return result
    }

    func openImagePanel() {
        let panel = NSOpenPanel()
        panel.title = "打开图片"
        panel.prompt = "打开"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url {
            open(url: url)
        }
    }

    func openFolderPanel() {
        let panel = NSOpenPanel()
        panel.title = "打开图片文件夹"
        panel.prompt = "打开文件夹"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            open(url: url)
        }
    }

    func open(url: URL, selectingFileURL: URL? = nil) {
        guard confirmDiscardEdits(action: "打开其他图片") else { return }
        folderAccessRequest = nil
        compareLeftExternal = nil
        compareRightExternal = nil
        stopScope(&compareLeftScope)
        stopScope(&compareRightScope)
        scanTask?.cancel()
        previewTask?.cancel()
        fullResolutionTask?.cancel()
        preloadTasks.forEach { $0.cancel() }
        preloadTasks.removeAll()

        loadError = nil
        currentLoadToken = UUID()
        let token = currentLoadToken
        currentImage = nil
        clearPreviewImage()
        usesPreviewImage = true
        canvasImageID = nil
        canvasImageItemID = nil
        isLoading = false
        isScanning = true
        fullResolutionTarget = nil

        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        let folder = isDirectory ? url : url.deletingLastPathComponent()
        let requestedFile = selectingFileURL ?? (isDirectory ? nil : url)
        currentFolderURL = folder.standardizedFileURL

        stopFolderMonitor()
        activeSecurityScope?.stopAccessingSecurityScopedResource()
        activeSecurityScope = nil

        // 单文件打开时，优先复用之前授权过的父文件夹；
        // 否则只能拿到单个文件的安全作用域。
        var folderAccessStarted = false
        if isDirectory {
            folderAccessStarted = folder.startAccessingSecurityScopedResource()
        } else if let savedFolder = BookmarkStore.resolve(key: BookmarkStore.lastFolderKey),
                  savedFolder.standardizedFileURL == folder.standardizedFileURL {
            folderAccessStarted = savedFolder.startAccessingSecurityScopedResource()
        }

        if folderAccessStarted {
            activeSecurityScope = folder
            BookmarkStore.save(folder, key: BookmarkStore.lastFolderKey)
        } else if url.startAccessingSecurityScopedResource() {
            activeSecurityScope = url
        }

        let scopeURL = activeSecurityScope ?? url
        BookmarkStore.save(scopeURL)
        let shouldMonitorFolder = folderAccessStarted

        scanTask = Task { [weak self] in
            guard let self else { return }
            do {
                var found = try await ImageLibrary.images(in: folder)
                guard !Task.isCancelled, self.currentLoadToken == token else { return }

                let needsFolderAccess = !isDirectory
                    && !folderAccessStarted
                    && found.count <= 1
                if !isDirectory, !found.contains(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) {
                    found.append(ImageItem(url: url))
                }
                found.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                self.images = found
                self.isScanning = false
                if shouldMonitorFolder {
                    self.startFolderMonitor(folder)
                }

                guard !found.isEmpty else {
                    self.currentIndex = 0
                    self.currentImage = nil
                    self.clearPreviewImage()
                    self.canvasImageID = nil
                    self.canvasImageItemID = nil
                    self.loadError = "这个文件夹中没有找到支持的图片。"
                    return
                }

                if let requestedFile,
                   let index = found.firstIndex(where: {
                       $0.url.standardizedFileURL == requestedFile.standardizedFileURL
                   }) {
                    self.currentIndex = index
                } else {
                    self.currentIndex = isDirectory
                        ? 0
                        : (found.firstIndex(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) ?? 0)
                }
                self.resetEditStateForNewImage()
                self.compareLeftIndex = self.currentIndex
                self.compareRightIndex = min(self.currentIndex + 1, found.count - 1)
                self.mode = .browse
                self.showFilmstrip = false
                self.showInspector = false
                self.loadCurrentImage(resetZoom: true)
                self.revealToolbar()
                if needsFolderAccess, let requestedFile {
                    self.folderAccessRequest = FolderAccessRequest(fileURL: requestedFile)
                }
            } catch is CancellationError {
                // 被更新的打开请求取代，保持新请求的状态。
            } catch {
                guard self.currentLoadToken == token else { return }
                if !isDirectory {
                    // 沙盒下只拿到单文件授权时，无法枚举父目录，退化为单图浏览。
                    self.images = [ImageItem(url: url)]
                    self.currentIndex = 0
                    self.isScanning = false
                    self.resetEditStateForNewImage()
                    self.mode = .browse
                    self.loadCurrentImage(resetZoom: true)
                    self.revealToolbar()
                    self.folderAccessRequest = FolderAccessRequest(fileURL: requestedFile ?? url)
                } else {
                    self.isScanning = false
                    self.loadError = "无法读取文件夹：\(error.localizedDescription)"
                }
            }
        }
    }

    func selectImage(at index: Int) {
        guard images.indices.contains(index) else { return }
        if index != currentIndex {
            stopSlideshowForManualNavigation()
            if !confirmDiscardEdits(action: "切换图片") { return }
        }
        resetEditStateForNewImage()
        currentIndex = index
        loadCurrentImage(resetZoom: true)
    }

    func selectImage(_ item: ImageItem) {
        guard let index = images.firstIndex(where: { $0.id == item.id }) else { return }
        selectImage(at: index)
    }

    func nextImage() {
        if mode == .compare {
            stepCompare(1)
            return
        }
        guard !images.isEmpty else { return }
        selectImage(at: (currentIndex + 1) % images.count)
    }

    func previousImage() {
        if mode == .compare {
            stepCompare(-1)
            return
        }
        guard !images.isEmpty else { return }
        selectImage(at: (currentIndex - 1 + images.count) % images.count)
    }

    /// 以指定图片为 A 侧进入比较模式（右键菜单入口）。
    func startCompare(with item: ImageItem) {
        guard let index = images.firstIndex(where: { $0.id == item.id }) else { return }
        compareLeftExternal = nil
        // 先进入比较模式完成默认状态初始化，再覆盖为右键指定的图片；
        // 否则 setMode 会用 currentIndex 把这里的左侧选择改回当前网格选中项。
        setMode(.compare)
        compareLeftIndex = index
        if compareRightExternal == nil,
           images.count > 1,
           !images.indices.contains(compareRightIndex) || compareRightIndex == index {
            compareRightIndex = adjacentIndex(from: index, direction: 1, excluding: index)
        }
        compareActiveSide = .left
    }

    func setMode(_ newMode: ViewerMode) {
        if newMode != .browse { stopSlideshow() }
        if newMode == .compare, mode != .compare {
            // 进入比较模式时，左侧跟随当前正在浏览的图片；外部选择保留。
            if compareLeftExternal == nil {
                compareLeftIndex = currentIndex
            }
            if compareRightExternal == nil,
               images.count > 1,
               !images.indices.contains(compareRightIndex) || compareRightIndex == compareLeftIndex {
                compareRightIndex = adjacentIndex(
                    from: compareLeftIndex,
                    direction: 1,
                    excluding: compareLeftIndex
                )
            }
            compareActiveSide = .left
            compareZoomScale = 1
            compareLeftZoomScale = 1
            compareRightZoomScale = 1
            resetComparePan()
        }

        mode = newMode
        animationPlayer?.setModePaused(newMode != .browse)
        if newMode != .browse {
            clearROI()
            showFilmstrip = false
            showInspector = false
            showToolbar = true
        } else {
            showToolbar = false
            if animationInfo != nil, animationPlayer == nil, !isCropping, !hasEdits {
                startAnimationPlayer()
            }
        }
    }

    // MARK: - 幻灯片播放

    func toggleSlideshow() {
        if isSlideshowPlaying {
            stopSlideshow()
        } else {
            startSlideshow()
        }
    }

    private func startSlideshow() {
        guard mode == .browse, images.count > 1 else { return }
        // 动图与幻灯片互斥：播放幻灯片时暂停当前动图。
        if let player = animationPlayer, isAnimationPlaying { player.pauseByUser() }
        isSlideshowPlaying = true
        showToolbar = false
        showToast("幻灯片播放中 · 按 Return 停止")
        scheduleNextSlide()
    }

    private func scheduleNextSlide() {
        slideshowTask?.cancel()
        let interval = SlideshowSettings.interval
        slideshowTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            guard let self, self.isSlideshowPlaying else { return }
            self.advanceSlideshow()
        }
    }

    private func advanceSlideshow() {
        guard isSlideshowPlaying, !images.isEmpty else { return }
        let target = currentIndex + 1 < images.count ? currentIndex + 1 : 0
        // 幻灯片推进不弹出未保存编辑确认：切换前先按用户选择处理。
        if images.indices.contains(target) {
            resetEditStateForNewImage()
            currentIndex = target
            loadCurrentImage(resetZoom: true)
        }
        scheduleNextSlide()
    }

    func stopSlideshow() {
        guard isSlideshowPlaying else { return }
        isSlideshowPlaying = false
        slideshowTask?.cancel()
        slideshowTask = nil
    }

    /// 手动导航时停止幻灯片，避免用户操作与自动播放打架。
    private func stopSlideshowForManualNavigation() {
        if isSlideshowPlaying { stopSlideshow() }
    }

    // MARK: - 动图播放

    func attachAnimationView(_ view: InteractiveImageNSView) {
        animationView = view
        guard animationInfo != nil, animationPlayer == nil, mode == .browse, !isCropping, !hasEdits else {
            return
        }
        // makeNSView 阶段视图还没有尺寸；等一次布局后再按实际显示尺寸解码首帧。
        DispatchQueue.main.async { [weak self, weak view] in
            guard let self, let view, self.animationView === view else { return }
            self.startAnimationPlayer()
        }
    }

    func detachAnimationView(_ view: InteractiveImageNSView) {
        guard animationView === view else { return }
        animationView = nil
        // 画布被模式切换/裁剪层移除时暂停，但保留元数据，回到浏览态可恢复。
        animationPlayer?.stop()
        animationPlayer = nil
        isAnimationPlaying = false
    }

    func toggleAnimationPlayback() {
        guard animationInfo != nil else { return }
        if let player = animationPlayer {
            if isAnimationPlaying {
                player.pauseByUser()
            } else {
                // 放大到 1.5× 以上会因清晰度保护暂停播放，此时点播放先回到适合窗口。
                if zoomScale > 1.5 { fitToWindow() }
                player.playByUser()
            }
        } else if animationView != nil {
            startAnimationPlayer()
            if zoomScale > 1.5 { fitToWindow() }
            animationPlayer?.playByUser()
        }
    }

    private func startAnimationPlayer() {
        guard !hasEdits, !isCropping else { return }
        guard
            let info = animationInfo,
            let view = animationView,
            animationPlayer == nil
        else { return }

        let player = AnimationPlayer(info: info)
        player.onStateChange = { [weak self] playing in
            self?.isAnimationPlaying = playing
        }
        player.onFailure = { [weak self] in
            self?.handleAnimationFailure()
        }
        player.attach(view: view)
        player.setModePaused(mode != .browse)
        player.setZoomPaused(zoomScale > 1.5)

        let autoplay = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            && !isCropping
            && !hasEdits
            && mode == .browse
        if autoplay {
            player.playByUser()
        } else {
            player.pauseByUser()
        }

        player.prepare()
        animationPlayer = player
    }

    private func handleAnimationFailure() {
        guard animationInfo != nil else { return }
        stopAnimation(restoreStatic: true)
        showToast("这张动图无法解码，已显示首帧")
    }

    private func stopAnimation(restoreStatic: Bool) {
        animationInfoTask?.cancel()
        animationInfoTask = nil
        animationPlayer?.stop()
        animationPlayer = nil
        animationInfo = nil
        isAnimationPlaying = false
        frozeAnimationForEditing = false
        updatePreviewImagePreference()

        if restoreStatic, let view = animationView {
            view.setImage(displayImage, identifier: currentCanvasIdentifier, pixelSize: nil)
        }
    }

    /// 进入编辑/裁剪前冻结当前帧，后续旋转、翻转、裁剪都基于用户看到的画面。
    private func freezeAnimationForEditing() {
        guard animationInfo != nil else { return }
        let frame = animationPlayer?.displayedFrame
        stopAnimation(restoreStatic: false)
        frozeAnimationForEditing = true
        editBaseImage = nil
        editSegments.removeAll()
        editWasExported = false
        if let frame {
            currentImage = frame
        }
    }

    private var currentCanvasIdentifier: String? { canvasImageID }

    private func canvasImageID(for itemID: String, revision: Int) -> String {
        "\(itemID)#\(revision)"
    }

    func zoomIn() {
        if mode == .compare {
            setCompareZoomScale(currentCompareZoom * 1.25)
        } else {
            setZoom(zoomScale * 1.25)
        }
    }

    func zoomOut() {
        if mode == .compare {
            setCompareZoomScale(currentCompareZoom / 1.25)
        } else {
            setZoom(zoomScale / 1.25)
        }
    }

    func fitToWindow() {
        if mode == .compare {
            setCompareZoomScale(1)
            resetComparePan()
        } else {
            setZoom(1)
        }
    }

    private var currentCompareZoom: CGFloat {
        if syncCompareZoom {
            return compareZoomScale
        }
        return compareActiveSide == .left ? compareLeftZoomScale : compareRightZoomScale
    }

    func setCompareZoomScale(_ value: CGFloat) {
        setCompareZoomScale(value, side: compareActiveSide)
    }

    /// 比较模式缩放写回：同步时写共享倍率，独立时写给实际交互的那一侧。
    func setCompareZoomScale(_ value: CGFloat, side: CompareSide) {
        let clamped = ZoomSettings.clamp(value)
        if syncCompareZoom {
            compareZoomScale = clamped
        } else if side == .left {
            compareLeftZoomScale = clamped
        } else {
            compareRightZoomScale = clamped
        }
    }

    /// 比较模式平移写回：同步时写共享值，独立时写当前侧。
    func setComparePan(_ value: CGPoint) {
        setComparePan(value, side: compareActiveSide)
    }

    func setComparePan(_ value: CGPoint, side: CompareSide) {
        if syncCompareZoom {
            comparePanOffset = value
        } else if side == .left {
            compareLeftPanOffset = value
        } else {
            compareRightPanOffset = value
        }
    }

    func setZoom(_ value: CGFloat) {
        zoomScale = ZoomSettings.clamp(value)
    }

    /// 画布双击缩放：浏览模式改静态缩放，比较模式改当前/对应侧的缩放。
    func setCanvasZoom(_ value: CGFloat, side: CompareSide? = nil) {
        if mode == .compare {
            if let side {
                setCompareZoomScale(value, side: side)
            } else {
                setCompareZoomScale(value)
            }
            if abs(value - 1) < 0.01 { resetComparePan() }
        } else {
            setZoom(value)
        }
    }

    /// 设置里的最大缩放变小后，立即把当前缩放收回到上限内。
    private func enforceZoomLimits() {
        zoomScale = ZoomSettings.clamp(zoomScale)
        compareZoomScale = ZoomSettings.clamp(compareZoomScale)
        compareLeftZoomScale = ZoomSettings.clamp(compareLeftZoomScale)
        compareRightZoomScale = ZoomSettings.clamp(compareRightZoomScale)
    }

    // MARK: - 取色

    /// 调用系统吸管取样，结果复制到剪贴板并显示在工具栏。
    func sampleColor() {
        ColorSampler.sample { [weak self] color in
            guard let self, let color else { return }
            DispatchQueue.main.async {
                self.sampledColor = color
                let text = color.copyString(for: self.colorCopyFormat)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                self.showToast("已取色 \(text)，已复制")
            }
        }
    }

    /// 切换取色复制格式；如已有取色结果，立即按新格式重新复制到剪贴板。
    func setColorCopyFormat(_ format: ColorCopyFormat) {
        colorCopyFormat = format
        UserDefaults.standard.set(format.rawValue, forKey: ColorCopySettings.key)
        guard let sampledColor else { return }
        let text = sampledColor.copyString(for: format)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        showToast("取色格式：\(format.title)，已复制 \(text)")
    }

    // MARK: - 文件操作

    func copyPath(for item: ImageItem?) {
        guard let item else { return }
        FileActions.copyPath(item.url)
        showToast("已复制路径")
    }

    func copyImage(for item: ImageItem?) {
        guard let item else { return }
        Task { [weak self] in
            guard let image = await ImageDecoder.fullImageAsync(at: item.url) else {
                self?.showToast("复制图片失败：无法解码")
                return
            }
            FileActions.copyImage(image)
            self?.showToast("已复制图片")
        }
    }

    func reveal(for item: ImageItem?) {
        guard let item else { return }
        FileActions.reveal(item.url)
        showToast("已在 Finder 中显示")
    }

    func moveToTrash(for item: ImageItem?) {
        guard let item else { return }
        guard images.contains(where: { $0.id == item.id }) else {
            showToast("外部对比图请在 Finder 中处理")
            return
        }
        if hasUnsavedWork, currentItem?.id == item.id, !confirmDiscardEdits(action: "移到废纸篓") {
            return
        }

        let originalIndex = images.firstIndex(where: { $0.id == item.id }) ?? currentIndex
        let wasCurrent = currentItem?.id == item.id
        let compareSide: CompareSide?
        if images.indices.contains(compareLeftIndex), images[compareLeftIndex].id == item.id {
            compareSide = .left
        } else if images.indices.contains(compareRightIndex), images[compareRightIndex].id == item.id {
            compareSide = .right
        } else {
            compareSide = nil
        }

        do {
            let trashURL = try FileActions.moveToTrash(item.url)
            if let trashURL {
                trashOperations.push(
                    TrashOperation(
                        item: item,
                        trashURL: trashURL,
                        originalIndex: originalIndex,
                        wasCurrent: wasCurrent,
                        compareSide: compareSide
                    )
                )
                canUndoFileOperation = true
            }
            removeFromLibrary(item, wasCurrent: wasCurrent)
            showToast(trashURL == nil ? "已移到废纸篓（无法撤销）" : "已移到废纸篓", canUndo: trashURL != nil)
        } catch {
            showToast("移到废纸篓失败：\(error.localizedDescription)")
        }
    }

    func undoLastFileOperation() {
        guard let operation = trashOperations.pop() else { return }
        canUndoFileOperation = !trashOperations.isEmpty

        guard let trashURL = operation.trashURL else {
            showToast("无法撤销：没有可用的废纸篓位置")
            return
        }

        do {
            try FileActions.restore(from: trashURL, to: operation.item.url)
        } catch {
            trashOperations.push(operation)
            canUndoFileOperation = true
            showToast("撤销失败：\(error.localizedDescription)")
            return
        }

        let folder = operation.item.url.deletingLastPathComponent().standardizedFileURL
        if currentFolderURL == folder {
            images.append(operation.item)
            images.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

            if let index = images.firstIndex(where: { $0.id == operation.item.id }) {
                if operation.wasCurrent {
                    resetEditStateForNewImage()
                    currentIndex = index
                    loadCurrentImage(resetZoom: true)
                }
                if let side = operation.compareSide {
                    if side == .left { compareLeftIndex = index }
                    else { compareRightIndex = index }
                }
            }
        }

        showToast("已撤销：文件已移回原位置")
    }

    func dismissFolderAccessRequest() {
        folderAccessRequest = nil
    }

    func authorizeFolderAccess() {
        guard let request = folderAccessRequest else { return }
        folderAccessRequest = nil
        NSApp.activate(ignoringOtherApps: true)

        let panel = NSOpenPanel()
        panel.title = "浏览同目录图片"
        panel.message = "macOS 目前只授权了当前文件。选择图片所在文件夹后，看图可以加载并浏览同目录图片。"
        panel.prompt = "授权并浏览"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = request.fileURL.deletingLastPathComponent()
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        open(url: folder, selectingFileURL: request.fileURL)
    }

    // MARK: - 文件夹监听

    private func startFolderMonitor(_ folder: URL) {
        stopFolderMonitor()
        let fd = Darwin.open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .link],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.scheduleFolderRefresh()
            }
        }
        source.setCancelHandler {
            Darwin.close(fd)
        }
        folderMonitor = source
        folderMonitorURL = folder
        source.resume()
    }

    private func stopFolderMonitor() {
        folderRefreshTask?.cancel()
        folderRefreshTask = nil
        folderMonitor?.cancel()
        folderMonitor = nil
        folderMonitorURL = nil
    }

    private func scheduleFolderRefresh() {
        guard currentFolderURL != nil else { return }
        folderRefreshTask?.cancel()
        folderRefreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await self?.refreshFolderContents()
        }
    }

    private func refreshFolderContents() async {
        guard let folder = currentFolderURL, !isScanning else { return }
        let token = currentLoadToken
        let previousCurrentURL = currentItem?.url.standardizedFileURL
        let previousIndex = currentIndex

        guard let found = try? await ImageLibrary.images(in: folder) else { return }
        guard
            !Task.isCancelled,
            currentFolderURL == folder,
            currentLoadToken == token
        else { return }

        var sorted = found
        sorted.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        images = sorted
        loadError = nil

        guard !sorted.isEmpty else {
            stopAnimation(restoreStatic: false)
            clearROI()
            resetEditStateForNewImage()
            currentIndex = 0
            currentImage = nil
            clearPreviewImage()
            canvasImageID = nil
            canvasImageItemID = nil
            isLoading = false
            showToast("文件夹中的图片已全部移除")
            return
        }

        if let previousCurrentURL,
           let index = sorted.firstIndex(where: { $0.url.standardizedFileURL == previousCurrentURL }) {
            currentIndex = index
        } else {
            resetEditStateForNewImage()
            currentIndex = min(previousIndex, sorted.count - 1)
            loadCurrentImage(resetZoom: true)
            showToast("当前图片已被移除，已切换到相邻图片")
        }

        compareLeftIndex = min(compareLeftIndex, sorted.count - 1)
        compareRightIndex = min(compareRightIndex, sorted.count - 1)
        if sorted.count > 1, compareLeftIndex == compareRightIndex {
            compareRightIndex = (compareLeftIndex + 1) % sorted.count
        }
    }

    private func removeFromLibrary(_ item: ImageItem, wasCurrent: Bool) {
        guard let index = images.firstIndex(where: { $0.id == item.id }) else { return }
        images.remove(at: index)
        if compareLeftExternal?.id == item.id { clearCompareExternal(side: .left) }
        if compareRightExternal?.id == item.id { clearCompareExternal(side: .right) }

        guard !images.isEmpty else {
            currentIndex = 0
            compareLeftIndex = 0
            compareRightIndex = 0
            currentImage = nil
            clearPreviewImage()
            canvasImageID = nil
            canvasImageItemID = nil
            isLoading = false
            return
        }

        if index < currentIndex {
            currentIndex -= 1
        }
        currentIndex = min(currentIndex, images.count - 1)
        compareLeftIndex = min(compareLeftIndex, images.count - 1)
        compareRightIndex = min(compareRightIndex, images.count - 1)
        if images.count > 1, compareLeftIndex == compareRightIndex {
            compareRightIndex = (compareLeftIndex + 1) % images.count
        }
        if wasCurrent {
            loadCurrentImage(resetZoom: true)
        }
    }

    func showToast(_ text: String, canUndo: Bool = false) {
        toastTask?.cancel()
        toast = AppToast(text: text, canUndo: canUndo)
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    func dismissToast() {
        toastTask?.cancel()
        toast = nil
    }

    func revealToolbar() {
        guard mode == .browse, !isCropping else { return }
        let wasHidden = !showToolbar
        if wasHidden {
            showToolbar = true
        }
        scheduleToolbarHide()
    }

    func scheduleToolbarHide() {
        lastToolbarActivity = ProcessInfo.processInfo.systemUptime
        guard mode == .browse, !isToolbarHovered, toolbarHideTask == nil else { return }

        // 单个低频轮询任务：鼠标移动只更新时间戳，不发布 @Published，
        // 也不为每个 mouseMoved 事件取消/重建 Task。
        toolbarHideTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, !Task.isCancelled else { break }
                guard self.mode == .browse, !self.isToolbarHovered else { continue }
                if ProcessInfo.processInfo.systemUptime - self.lastToolbarActivity >= 1.8 {
                    self.showToolbar = false
                    break
                }
            }
            self?.toolbarHideTask = nil
        }
    }

    func setToolbarHover(_ hovering: Bool) {
        isToolbarHovered = hovering
        if hovering {
            toolbarHideTask?.cancel()
            toolbarHideTask = nil
            lastToolbarActivity = ProcessInfo.processInfo.systemUptime
            showToolbar = true
        } else {
            scheduleToolbarHide()
        }
    }

    func toggleFullscreen() {
        NSApp.keyWindow?.toggleFullScreen(nil)
    }

    func toggleFilmstrip() {
        showFilmstrip.toggle()
        if showFilmstrip { showInspector = false }
    }

    func toggleInspector() {
        showInspector.toggle()
        if showInspector { showFilmstrip = false }
    }

    func setCompareLeft(_ index: Int) {
        guard images.indices.contains(index) else { return }
        clearCompareExternal(side: .left)
        compareLeftIndex = index
        compareActiveSide = .left
    }

    func setCompareRight(_ index: Int) {
        guard images.indices.contains(index) else { return }
        clearCompareExternal(side: .right)
        compareRightIndex = index
        compareActiveSide = .right
    }

    func setCompareExternal(_ url: URL, side: CompareSide) {
        let accessed = url.startAccessingSecurityScopedResource()
        guard CGImageSourceCreateWithURL(url as CFURL, nil) != nil else {
            if accessed { url.stopAccessingSecurityScopedResource() }
            showToast("无法读取这张图片")
            return
        }
        let item = ImageItem(url: url)
        switch side {
        case .left:
            stopScope(&compareLeftScope)
            compareLeftExternal = item
            compareLeftScope = accessed ? url : nil
            compareActiveSide = .left
        case .right:
            stopScope(&compareRightScope)
            compareRightExternal = item
            compareRightScope = accessed ? url : nil
            compareActiveSide = .right
        }
        compareZoomScale = 1
        compareLeftZoomScale = 1
        compareRightZoomScale = 1
        resetComparePan()
    }

    func clearCompareExternal(side: CompareSide) {
        switch side {
        case .left:
            stopScope(&compareLeftScope)
            compareLeftExternal = nil
        case .right:
            stopScope(&compareRightScope)
            compareRightExternal = nil
        }
    }

    private func stopScope(_ scope: inout URL?) {
        scope?.stopAccessingSecurityScopedResource()
        scope = nil
    }

    func stopSecurityScopes() {
        activeSecurityScope?.stopAccessingSecurityScopedResource()
        activeSecurityScope = nil
        stopScope(&compareLeftScope)
        stopScope(&compareRightScope)
    }

    func restoreLastOpenedItemIfNeeded() {
        guard images.isEmpty, currentFolderURL == nil, !isScanning else { return }
        guard let url = BookmarkStore.resolve() else { return }
        open(url: url)
    }

    func chooseExternalCompareImage(for side: CompareSide) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.prompt = "用于比较"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        setCompareExternal(url, side: side)
    }

    func setCompareActiveSide(_ side: CompareSide) {
        compareActiveSide = side
    }

    /// 方向键在比较模式下切换当前选中侧的图片，跳过另一侧正在显示的图。
    private func stepCompare(_ direction: Int) {
        guard images.count > 1 else { return }
        switch compareActiveSide {
        case .left:
            clearCompareExternal(side: .left)
            compareLeftIndex = adjacentIndex(
                from: compareLeftIndex,
                direction: direction,
                excluding: compareRightIndex
            )
        case .right:
            clearCompareExternal(side: .right)
            compareRightIndex = adjacentIndex(
                from: compareRightIndex,
                direction: direction,
                excluding: compareLeftIndex
            )
        }
    }

    private func adjacentIndex(from index: Int, direction: Int, excluding other: Int) -> Int {
        guard images.count > 1 else { return index }
        var candidate = index
        for _ in 0..<images.count {
            candidate = (candidate + direction + images.count) % images.count
            if candidate != other {
                return candidate
            }
        }
        return index
    }

    func setCompareSync(_ enabled: Bool) {
        // 卷帘模式两张图叠在同一坐标系里共用分割线，只能同倍率对齐。
        guard !(compareLayout == .split && !enabled) else { return }
        if enabled {
            compareZoomScale = currentCompareZoom
            comparePanOffset = .zero
        } else {
            compareLeftZoomScale = compareZoomScale
            compareRightZoomScale = compareZoomScale
            compareLeftPanOffset = comparePanOffset
            compareRightPanOffset = comparePanOffset
        }
        syncCompareZoom = enabled
    }

    func setDividerDragging(_ dragging: Bool) {
        guard isDividerDragging != dragging else { return }
        isDividerDragging = dragging
    }

    func setCompareLayout(_ layout: CompareLayout) {
        guard compareLayout != layout else { return }
        compareLayout = layout
        if layout == .split {
            // 卷帘要求两张图在同一坐标系，强制同步缩放/平移。
            setCompareSync(true)
            resetComparePan()
        }
    }

    func toggleCompareLayout() {
        setCompareLayout(compareLayout == .sideBySide ? .split : .sideBySide)
    }

    /// 两图当前实际显示比例（每个图片像素对应的屏幕点数）。
    var compareBaseScale: CGFloat {
        if syncCompareZoom {
            return min(compareLeftBaseScale, compareRightBaseScale)
        }
        return compareActiveSide == .left ? compareLeftBaseScale : compareRightBaseScale
    }

    func setCompareBaseScale(_ value: CGFloat, side: CompareSide) {
        let clamped = max(value, 0.0001)
        switch side {
        case .left: compareLeftBaseScale = clamped
        case .right: compareRightBaseScale = clamped
        }
    }

    /// 1:1：一个图片像素对应一个屏幕点；再按一次回到适合窗口。
    func compareActualSize() {
        let atActualSize = abs(currentCompareZoom * compareBaseScale - 1) < 0.02
        setCompareZoomScale(atActualSize ? 1 : 1 / compareBaseScale)
        resetComparePan()
    }

    func swapCompareSides() {
        guard compareLeftItem != nil || compareRightItem != nil else { return }
        let leftIndex = compareLeftIndex
        compareLeftIndex = compareRightIndex
        compareRightIndex = leftIndex

        let leftExternal = compareLeftExternal
        compareLeftExternal = compareRightExternal
        compareRightExternal = leftExternal

        let leftScope = compareLeftScope
        compareLeftScope = compareRightScope
        compareRightScope = leftScope

        let leftZoom = compareLeftZoomScale
        compareLeftZoomScale = compareRightZoomScale
        compareRightZoomScale = leftZoom

        let leftPan = compareLeftPanOffset
        compareLeftPanOffset = compareRightPanOffset
        compareRightPanOffset = leftPan

        compareActiveSide = compareActiveSide == .left ? .right : .left
    }

    private func resetComparePan() {
        comparePanOffset = .zero
        compareLeftPanOffset = .zero
        compareRightPanOffset = .zero
    }

    // MARK: - 编辑与保存

    var hasEdits: Bool { editBaseImage != nil || !editSegments.isEmpty || !editState.isIdentity }

    /// 已应用的编辑或尚未应用的裁剪都算未保存内容。
    var hasUnsavedWork: Bool { (hasEdits && !editWasExported) || isCropping }

    var currentImageNeedsROI: Bool {
        // 动图期间禁用 ROI，避免局部解码固定落到第 0 帧。
        guard animationInfo == nil else { return false }
        guard
            LargeImageSettings.mode == .roi,
            let size = currentOrientedPixelSize()
        else { return false }
        return ImageDecodePolicy.needsROI(width: Int(size.width), height: Int(size.height))
    }

    private func handleSettingsChanged() {
        enforceZoomLimits()
        colorCopyFormat = ColorCopySettings.current

        let mode = LargeImageSettings.mode
        guard mode != lastLargeImageMode else { return }
        lastLargeImageMode = mode
        clearROI()
        roiCache.removeAll()

        guard self.mode == .browse else { return }
        if mode == .fullImage {
            if zoomScale > Self.previewToFullZoom {
                loadFullResolutionIfNeeded()
            }
        } else if currentImageNeedsROI {
            loadCurrentImage()
        }
    }

    private func currentOrientedPixelSize() -> CGSize? {
        guard let item = currentItem else { return nil }
        if let cached = orientedSizeCache, cached.itemID == item.id {
            return cached.size
        }
        guard let size = ImageDecoder.orientedPixelSize(at: item.url) else { return nil }
        orientedSizeCache = (item.id, size)
        return size
    }

    /// 浏览画布报告可见区域；只有超大图放大到足够程度才请求 ROI。
    func updateViewport(_ viewport: ImageViewport) {
        guard
            animationInfo == nil,
            mode == .browse,
            !isCropping,
            !hasEdits,
            currentImageNeedsROI,
            let item = currentItem
        else {
            clearROI()
            return
        }

        let visible = viewport.visibleRect
        guard visible.width > 0, visible.height > 0 else {
            clearROI()
            return
        }

        let sourceSize = currentOrientedPixelSize() ?? CGSize(width: 1, height: 1)
        let sourcePixels = Double(visible.width * visible.height)
            * Double(sourceSize.width * sourceSize.height)
        guard sourcePixels <= Double(ImageDecodePolicy.maxROIPixels) else {
            clearROI()
            return
        }

        // 最近看过的区域直接命中缓存，滑回来不再重新解码。
        if let cached = roiCache.entry(for: item.id, containing: visible) {
            roiDebounceTask?.cancel()
            roiTask?.cancel()
            roiToken = UUID()
            if roiImage !== cached.image || roiSourceRect != cached.rect {
                roiImage = cached.image
                roiSourceRect = cached.rect
            }
            return
        }

        // 已在画布上的区域也无需重新解码。
        if roiImage != nil, roiSourceRect.contains(visible) {
            return
        }

        var requestRect = visible.insetBy(
            dx: -visible.width * 0.1,
            dy: -visible.height * 0.1
        ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        let expandedPixels = Double(requestRect.width * requestRect.height)
            * Double(sourceSize.width * sourceSize.height)
        if expandedPixels > Double(ImageDecodePolicy.maxROIPixels) {
            requestRect = visible
        }

        roiDebounceTask?.cancel()
        let token = UUID()
        roiToken = token
        let itemID = item.id
        let url = item.url

        roiDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard
                let self,
                !Task.isCancelled,
                self.roiToken == token,
                self.currentItem?.id == itemID,
                self.mode == .browse,
                !self.isCropping,
                !self.hasEdits
            else { return }

            self.roiTask?.cancel()
            self.roiTask = Task { [weak self] in
                let result = await ImageDecoder.roiAsync(at: url, normalizedRect: requestRect)
                guard
                    let self,
                    !Task.isCancelled,
                    self.roiToken == token,
                    self.currentItem?.id == itemID,
                    self.mode == .browse,
                    !self.isCropping,
                    !self.hasEdits
                else { return }
                if let result {
                    self.roiCache.insert(result.image, rect: result.rect, for: itemID)
                    self.roiImage = result.image
                    self.roiSourceRect = result.rect
                }
            }
        }
    }

    private func clearROI() {
        roiDebounceTask?.cancel()
        roiDebounceTask = nil
        roiTask?.cancel()
        roiTask = nil
        roiToken = UUID()
        if roiImage != nil || roiSourceRect != .zero {
            roiImage = nil
            roiSourceRect = .zero
        }
    }

    func rotateClockwise() {
        applyEditTransform {
            $0.rotationQuarterTurns = ($0.rotationQuarterTurns + 1) % 4
        }
    }

    func rotateCounterClockwise() {
        applyEditTransform {
            $0.rotationQuarterTurns = ($0.rotationQuarterTurns + 3) % 4
        }
    }

    func flipHorizontally() {
        applyEditTransform {
            $0.flipHorizontal.toggle()
        }
    }

    func flipVertically() {
        applyEditTransform {
            $0.flipVertical.toggle()
        }
    }

    func confirmCloseWindow() -> Bool {
        confirmDiscardEdits(action: "关闭窗口")
    }

    func discardEditsForClose() {
        resetEditStateForNewImage()
    }

    private func pushEditSnapshot() {
        editUndoStack.append(
            EditSnapshot(state: editState, baseImage: editBaseImage, segments: editSegments)
        )
        if editUndoStack.count > 50 { editUndoStack.removeFirst() }
        editRedoStack.removeAll()
        syncEditUndoAvailability()
    }

    private func syncEditUndoAvailability() {
        canUndoEdits = !editUndoStack.isEmpty
        canRedoEdits = !editRedoStack.isEmpty
    }

    func undoEdit() {
        guard let snapshot = editUndoStack.popLast() else { return }
        editRedoStack.append(
            EditSnapshot(state: editState, baseImage: editBaseImage, segments: editSegments)
        )
        restoreEditSnapshot(snapshot)
    }

    func redoEdit() {
        guard let snapshot = editRedoStack.popLast() else { return }
        editUndoStack.append(
            EditSnapshot(state: editState, baseImage: editBaseImage, segments: editSegments)
        )
        restoreEditSnapshot(snapshot)
        showToast("已重做")
    }

    private func restoreEditSnapshot(_ snapshot: EditSnapshot) {
        clearROI()
        editRenderTask?.cancel()
        editRenderToken = UUID()
        // 保留上一帧，异步重绘完成前画面不闪回。
        editState = snapshot.state
        editBaseImage = snapshot.baseImage
        editSegments = snapshot.segments
        editWasExported = false
        editRevision += 1
        rebuildEditedImage()
        syncEditUndoAvailability()
    }

    func resetEdits() {
        guard hasEdits else { return }
        pushEditSnapshot()
        clearROI()
        editRenderTask?.cancel()
        editRenderToken = UUID()
        editedImage = nil
        editBaseImage = nil
        editSegments.removeAll()
        editWasExported = false
        editState = ImageEditState()
        editRevision += 1
        if let itemID = canvasImageItemID ?? currentItem?.id {
            canvasImageID = canvasImageID(for: itemID, revision: editRevision)
        }
        // 编辑时冻结了动图；重置后重新识别，让画面恢复播放。
        if frozeAnimationForEditing {
            frozeAnimationForEditing = false
            if let item = currentItem {
                detectAnimation(url: item.url, itemID: item.id, token: currentLoadToken)
            }
        }
    }

    private func applyEditTransform(_ mutate: (inout ImageEditState) -> Void) {
        guard mode == .browse, currentItem != nil else { return }
        freezeAnimationForEditing()
        pushEditSnapshot()

        var state = editState
        if state.cropRect != nil {
            // 旋转/翻转应作用于已裁剪的画面，而不是把裁剪丢掉后回到原图。
            // 先把当前裁剪（以及已有旋转/翻转）烘焙成新的基图，再清空 cropRect。
            guard let base = editBaseImage ?? currentImage else { return }
            guard let baked = editedImage ?? ImageEditor.render(base, state: state) else { return }
            editBaseImage = baked
            editSegments.append(state)
            state = ImageEditState()
        }

        mutate(&state)
        editWasExported = false
        editState = state
        editRevision += 1
        // 保留上一帧编辑结果，异步重绘完成前不要回退到原图/中间态。
        rebuildEditedImage()
    }

    private func rebuildEditedImage() {
        editRenderTask?.cancel()
        guard editBaseImage != nil || !editSegments.isEmpty || !editState.isIdentity,
              let base = editBaseImage ?? currentImage else {
            let hadEditedImage = editedImage != nil
            editedImage = nil
            if hadEditedImage, let itemID = canvasImageItemID ?? currentItem?.id {
                canvasImageID = canvasImageID(for: itemID, revision: editRevision)
            }
            return
        }
        let state = editState
        let revision = editRevision
        let itemID = canvasImageItemID ?? currentItem?.id ?? ""
        let token = UUID()
        editRenderToken = token
        editRenderTask = Task { [weak self] in
            let rendered = await Task.detached(priority: .userInitiated) {
                ImageEditor.render(base, state: state)
            }.value
            guard let self, !Task.isCancelled, self.editRenderToken == token else { return }
            self.editedImage = rendered
            self.canvasImageID = self.canvasImageID(for: itemID, revision: revision)
        }
    }

    func beginCrop() {
        guard mode == .browse, currentItem != nil else { return }
        freezeAnimationForEditing()
        guard let base = editBaseImage ?? currentImage else { return }
        clearROI()
        cropSourceImage = ImageEditor.transformed(
            base,
            rotationQuarterTurns: editState.rotationQuarterTurns,
            flipHorizontal: editState.flipHorizontal,
            flipVertical: editState.flipVertical
        ) ?? base
        cropInitialRect = editState.cropRect ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        isCropping = true
        showToolbar = false
    }

    func applyCrop(_ rect: CGRect) {
        guard isCropping else { return }
        pushEditSnapshot()
        clearROI()
        isCropping = false
        cropSourceImage = nil

        let clamped = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        let isFull = clamped.minX <= 0.001
            && clamped.minY <= 0.001
            && clamped.width >= 0.999
            && clamped.height >= 0.999

        var state = editState
        state.cropRect = isFull ? nil : clamped
        editWasExported = false
        editState = state
        editRevision += 1
        editedImage = nil
        if let itemID = canvasImageItemID ?? currentItem?.id {
            canvasImageID = canvasImageID(for: itemID, revision: editRevision)
        }
        rebuildEditedImage()
    }

    func cancelCrop() {
        isCropping = false
        cropSourceImage = nil
    }

    /// 取消裁剪前确认，避免误丢调整。
    func requestCancelCrop() {
        guard isCropping else { return }

        let alert = NSAlert()
        alert.messageText = "放弃当前裁剪？"
        alert.informativeText = "裁剪框的调整尚未应用，放弃后会回到裁剪前的状态。"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "继续裁剪")
        alert.addButton(withTitle: "放弃裁剪")
        alert.buttons[0].keyEquivalent = "\u{1b}"
        isPresentingConfirmation = true
        defer { isPresentingConfirmation = false }
        if alert.runModal() == .alertSecondButtonReturn {
            cancelCrop()
        }
    }

    /// 未保存操作条的快捷保存：沿用原图格式。
    func saveEditedUsingOriginalFormat() {
        guard let item = currentItem else { return }
        let type: UTType
        switch item.url.pathExtension.lowercased() {
        case "jpg", "jpeg":
            type = .jpeg
        case "heic", "heif":
            type = .heic
        case "tif", "tiff":
            type = .tiff
        default:
            type = .png
        }
        saveEdited(as: type)
    }

    func saveEdited(as type: UTType) {
        guard mode == .browse, let item = currentItem else { return }

        let supported = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
        guard supported.contains(type.identifier) else {
            showToast("当前系统不支持保存这种格式")
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true
        panel.directoryURL = item.url.deletingLastPathComponent()
        let ext = preferredExtension(for: type)
        let stem = item.url.deletingPathExtension().lastPathComponent
        panel.nameFieldStringValue = "\(stem)-编辑.\(ext)"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.standardizedFileURL != item.url.standardizedFileURL else {
            showToast("请选择不同的文件名，避免覆盖原图")
            return
        }

        let state = editState
        let segments = editSegments
        showToast("正在保存…")
        Task { [weak self] in
            guard let base = await ImageDecoder.fullImageAsync(at: item.url) else {
                self?.showToast("保存失败：无法读取原图")
                return
            }
            var rendered = base
            for segment in segments {
                guard let next = ImageEditor.render(rendered, state: segment) else {
                    self?.showToast("保存失败：无法应用编辑")
                    return
                }
                rendered = next
            }
            guard let final = ImageEditor.render(rendered, state: state) else {
                self?.showToast("保存失败：无法应用编辑")
                return
            }
            rendered = final
            do {
                try ImageEditor.write(rendered, to: url, type: type, sourceURL: item.url)
                self?.editedImage = rendered
                self?.editWasExported = true
                let metadata = ImageDecoder.metadata(at: item.url)
                let downsampled = max(metadata.pixelWidth, metadata.pixelHeight) > max(rendered.width, rendered.height)
                self?.showToast("已保存：\(url.lastPathComponent)\(downsampled ? "（超大图已降采样）" : "")")
            } catch {
                try? FileManager.default.removeItem(at: url)
                self?.showToast("保存失败：\(error.localizedDescription)")
            }
        }
    }

    /// 有未保存的编辑时，询问用户是否放弃。
    private func confirmDiscardEdits(action: String) -> Bool {
        guard hasUnsavedWork else { return true }
        let alert = NSAlert()
        if isCropping {
            alert.messageText = "当前裁剪尚未应用"
            alert.informativeText = "\(action)会丢失当前裁剪。"
        } else {
            alert.messageText = "当前图片有未保存的编辑"
            alert.informativeText = "旋转、翻转或裁剪的修改尚未保存，\(action)会丢失这些修改。"
        }
        alert.alertStyle = .warning
        // NSAlert 第一个按钮在最右侧；放弃按钮放右边并标红，取消放左边。
        alert.addButton(withTitle: "放弃修改")
        alert.addButton(withTitle: "取消")
        alert.buttons[0].hasDestructiveAction = true
        alert.buttons[1].keyEquivalent = "\u{1b}"
        isPresentingConfirmation = true
        defer { isPresentingConfirmation = false }
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func preferredExtension(for type: UTType) -> String {
        if type == .jpeg { return "jpg" }
        return type.preferredFilenameExtension ?? "png"
    }

    private func resetEditStateForNewImage() {
        editRenderTask?.cancel()
        editRenderToken = UUID()
        editedImage = nil
        editBaseImage = nil
        editSegments.removeAll()
        editWasExported = false
        editState = ImageEditState()
        editRevision += 1
        isCropping = false
        cropSourceImage = nil
        editUndoStack.removeAll()
        editRedoStack.removeAll()
        syncEditUndoAvailability()
    }

    // MARK: - 渐进式图片加载

    private func loadCurrentImage(resetZoom: Bool = false) {
        stopAnimation(restoreStatic: false)
        clearROI()
        roiCache.removeAll()
        orientedSizeCache = nil
        clearPreviewImage()
        if resetZoom { usesPreviewImage = true }
        guard let item = currentItem else {
            currentImage = nil
            canvasImageID = nil
            canvasImageItemID = nil
            return
        }

        previewTask?.cancel()
        fullResolutionTask?.cancel()
        preloadTasks.forEach { $0.cancel() }
        preloadTasks.removeAll()

        // 只保留当前图片的原图缓存，切图后释放上一张的高分辨率位图。
        if let previous = lastFullResolutionURL,
           previous.standardizedFileURL != item.url.standardizedFileURL {
            ImageDecoder.evictFullImage(at: previous)
            lastFullResolutionURL = nil
        }

        fullResolutionTarget = nil
        fullResolutionLoadedFor = nil

        let token = currentLoadToken
        let url = item.url
        let itemID = item.id
        let previewSize = previewPixelSize
        isLoading = true

        previewTask = Task { [weak self] in
            let preview = await ImageDecoder.decodeAsync(at: url, maxPixelSize: previewSize)
            guard
                let self,
                !Task.isCancelled,
                self.currentLoadToken == token,
                self.currentItem?.id == itemID
            else { return }

            self.isLoading = false
            guard let preview else {
                if self.fullResolutionLoadedFor != itemID {
                    self.currentImage = nil
                    self.clearPreviewImage()
                    self.canvasImageID = nil
                    self.canvasImageItemID = nil
                    self.loadError = "无法解码这张图片，可能是格式暂不支持或文件已损坏。"
                }
                return
            }

            // 即使大图先解码完成，也保留预览图供缩回低倍率时使用。
            self.previewImageForCurrentItem = preview
            self.previewImageItemID = itemID

            // 如果用户已经放大并先拿到了原图，不要用预览覆盖它。
            if self.fullResolutionLoadedFor != itemID {
                // 换图和复位缩放放在同一次更新里；旧图不会先缩回去造成闪回。
                if resetZoom { self.zoomScale = 1 }
                self.canvasImageItemID = itemID
                self.canvasImageID = self.canvasImageID(for: itemID, revision: self.editRevision)
                self.currentImage = preview
                self.rebuildEditedImage()
            }
            self.loadError = nil
            self.preloadNeighbors(around: itemID, previewSize: previewSize)
            if self.zoomScale > Self.previewToFullZoom {
                self.loadFullResolutionIfNeeded()
            }
        }

        // 元数据解析放后台，不阻塞首帧展示。
        detectAnimation(url: url, itemID: itemID, token: token)
    }

    /// 后台识别动图元数据；识别成功后接管画布播放。
    private func detectAnimation(url: URL, itemID: String, token: UUID) {
        animationInfoTask?.cancel()
        animationInfoTask = Task { [weak self] in
            let info = await Task.detached(priority: .utility) {
                AnimationDecoder.info(at: url)
            }.value
            guard let self, !Task.isCancelled else { return }
            guard self.currentLoadToken == token, self.currentItem?.id == itemID else { return }
            // 检测到达前用户已开始编辑/裁剪时，保持静态画面，不再接管画布。
            guard !self.hasEdits, !self.isCropping else { return }
            self.animationInfo = info
            guard info != nil else { return }
            // 元数据到达前可能已因放大启动了静态原图解码，动图模式下不再需要它。
            self.fullResolutionTask?.cancel()
            self.fullResolutionTask = nil
            self.fullResolutionTarget = nil
            self.startAnimationPlayer()
        }
    }

    /// 捏合期间不启动大图解码，避免和手势争抢 CPU/内存。
    func beginCanvasMagnify() {
        isCanvasMagnifying = true
    }

    /// 手势结束后用画布内部最终倍率决定是否启动大图解码。
    func endCanvasMagnify(at zoom: CGFloat) {
        guard isCanvasMagnifying else { return }
        isCanvasMagnifying = false
        // 绑定的写回是异步的，先同步到最终倍率，避免用旧值误判。
        if abs(zoomScale - zoom) > 0.0005 {
            zoomScale = zoom
        }
        if zoom > Self.previewToFullZoom {
            loadFullResolutionIfNeeded()
        }
    }

    /// 放大到切大图阈值时，在后台解码原图并替换画布内容。
    private func loadFullResolutionIfNeeded() {
        guard animationInfo == nil else { return }
        guard !isCanvasMagnifying else { return }
        guard let item = currentItem, zoomScale > Self.previewToFullZoom else { return }
        // 超大图走预览 + ROI，不再整图解码。
        guard !currentImageNeedsROI else { return }
        guard fullResolutionTarget != item.id else { return }
        fullResolutionTarget = item.id

        let token = currentLoadToken
        let itemID = item.id
        let url = item.url

        fullResolutionTask?.cancel()
        fullResolutionTask = Task { [weak self] in
            let full = await ImageDecoder.fullImageAsync(at: url)
            guard
                let self,
                !Task.isCancelled,
                self.currentLoadToken == token,
                self.currentItem?.id == itemID
            else { return }

            guard self.animationInfo == nil else {
                // 解码期间已识别为动图，丢弃静态原图结果并允许后续重试。
                self.fullResolutionTarget = nil
                return
            }
            guard let full else {
                // 解码失败时允许下次缩放重试。
                self.fullResolutionTarget = nil
                return
            }
            self.fullResolutionLoadedFor = itemID
            self.lastFullResolutionURL = url
            self.currentImage = full
            self.rebuildEditedImage()

            if self.downsampledNoticeItemID != itemID {
                let metadata = ImageDecoder.metadata(at: url)
                if max(metadata.pixelWidth, metadata.pixelHeight) > max(full.width, full.height) {
                    self.downsampledNoticeItemID = itemID
                    self.showToast("图片超过 \(ImageDecodePolicy.fullResolutionDescription)，已降采样显示")
                }
            }
        }
    }

    /// 预加载前后各两张，切图时直接命中 NSCache。
    private func preloadNeighbors(around itemID: String, previewSize: Int) {
        guard images.count > 1, let index = images.firstIndex(where: { $0.id == itemID }) else { return }

        for offset in [-2, -1, 1, 2] {
            let target = index + offset
            guard images.indices.contains(target) else { continue }
            let url = images[target].url
            preloadTasks.append(
                Task.detached(priority: .utility) {
                    guard !Task.isCancelled else { return }
                    _ = ImageDecoder.preview(at: url, maxPixelSize: previewSize)
                }
            )
        }
    }

    /// 首次展示的预览尺寸：覆盖当前窗口在屏幕上的像素尺寸，最高 4096。
    private var previewPixelSize: Int {
        let window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        let size = window?.contentLayoutRect.size ?? CGSize(width: 1280, height: 820)
        let longest = max(size.width, size.height) * scale
        return min(max(Int(longest.rounded(.up)), 1600), 4096)
    }
}
