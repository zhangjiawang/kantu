import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var model: AppModel
    @AppStorage(ZoomSettings.pinchAnchorKey) private var pinchAnchor: PinchAnchorMode = ZoomSettings.defaultPinchAnchor
    @AppStorage(CanvasBackgroundSettings.key) private var canvasBackground: CanvasBackgroundMode = CanvasBackgroundSettings.defaultValue

    var body: some View {
        ZStack {
            WindowGlassBackground()
                .ignoresSafeArea()
                .allowsHitTesting(false)
            LiquidGlassTint()
                .ignoresSafeArea()

            switch model.mode {
            case .browse:
                if model.isCropping {
                    // 裁剪层需要独占鼠标事件；移除底层图片 NSView，避免它拦截拖动。
                    Color.black
                } else {
                    browseCanvas
                }
            case .grid:
                GridView(model: model)
            case .compare:
                CompareView(model: model)
            }

            if (model.mode != .browse || model.showToolbar), !model.isCropping {
                FloatingToolbar(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 16)
                    .zIndex(20)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if showsStatusCapsule, let item = model.currentItem {
                statusCapsule(item: item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 28)
                    .zIndex(23)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if model.mode == .browse, model.showFilmstrip, !model.isCropping {
                FilmstripView(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 17)
                    .zIndex(21)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if model.mode == .browse, model.showInspector, !model.isCropping {
                InspectorView(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(.trailing, 17)
                    .padding(.top, 80)
                    .padding(.bottom, 18)
                    .zIndex(22)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }

            if showsUnsavedEditBar, let item = model.currentItem {
                unsavedEditBar(item: item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, bottomBaseInset)
                    .zIndex(24)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if model.mode == .browse, (model.isLoading || model.isScanning), !model.isCropping {
                ProgressView()
                    .controlSize(.regular)
                    .tint(.white.opacity(0.75))
                    .zIndex(30)
            }

            if model.mode == .grid, model.isScanning {
                HStack(spacing: 7) {
                    ProgressView().controlSize(.small)
                    Text("正在读取文件夹…")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.7))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.3), in: Capsule())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 108)
                .padding(.trailing, 30)
                .zIndex(25)
            }

            if model.mode == .browse, model.currentImage == nil, !model.isLoading, !model.isScanning, !model.isCropping {
                emptyState
                    .zIndex(5)
            }

            if let toast = model.toast {
                HStack(spacing: 10) {
                    Text(toast.text)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))

                    if toast.canUndo {
                        Button("撤销") {
                            model.undoLastFileOperation()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }

                    Button {
                        model.dismissToast()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay {
                    Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, toastBottomInset)
                .zIndex(40)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if model.isCropping, let cropImage = model.cropSourceImage {
                CropView(
                    image: cropImage,
                    initialCrop: model.cropInitialRect,
                    onApply: { model.applyCrop($0) },
                    onCancel: { model.requestCancelCrop() }
                )
                .zIndex(50)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                WindowConfigurator(
                    allowsBackgroundDrag: !model.isCropping && model.compareLayout != .split && !model.isDividerDragging,
                    minimumWidth: max(model.minimumWindowWidth, 760)
                )
                // 隐藏一份工具栏用于测量宽度，保证最小窗口 = 工具栏宽度 + 左右各 10pt。
                FloatingToolbar(model: model)
                    .fixedSize()
                    .opacity(0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            guard let provider = providers.first else { return false }
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let droppedURL: URL?
                if let url = item as? URL {
                    droppedURL = url
                } else if let url = item as? NSURL {
                    droppedURL = url as URL
                } else if let data = item as? Data {
                    droppedURL = URL(dataRepresentation: data, relativeTo: nil)
                } else if let string = item as? String {
                    droppedURL = URL(string: string)
                } else {
                    droppedURL = nil
                }
                if let droppedURL {
                    DispatchQueue.main.async { model.open(url: droppedURL) }
                }
            }
            return true
        }
        .alert("浏览同目录图片？", isPresented: Binding(
            get: { model.folderAccessRequest != nil },
            set: { if !$0 { model.dismissFolderAccessRequest() } }
        )) {
            Button("选择文件夹") { model.authorizeFolderAccess() }
            Button("只打开这张", role: .cancel) { model.dismissFolderAccessRequest() }
        } message: {
            Text("macOS 目前只授权了当前文件。选择图片所在文件夹后，看图可以加载并浏览同目录图片。")
        }
        .animation(.easeInOut(duration: 0.18), value: model.showToolbar)
        .animation(.easeInOut(duration: 0.18), value: model.showFilmstrip)
        .animation(.easeInOut(duration: 0.18), value: model.showInspector)
        .animation(.easeInOut(duration: 0.2), value: model.toast?.id)
        .animation(.easeInOut(duration: 0.2), value: model.isCropping)
        .animation(.easeInOut(duration: 0.2), value: showsUnsavedEditBar)
    }

    private var browseCanvas: some View {
        ZStack {
            CanvasBackgroundView(mode: canvasBackground)
                .ignoresSafeArea()

            ImageCanvasView(
                image: model.displayImage,
                imageID: model.canvasImageID,
                zoomScale: $model.zoomScale,
                resetZoomOnImageChange: false,
                zoomAnchor: pinchAnchor == .pointer ? .pointer : .center,
                roiImage: model.roiImage,
                roiSourceRect: model.roiSourceRect,
                onViewportChanged: { viewport in
                    self.model.updateViewport(viewport)
                },
                onPointerActivity: {
                    self.model.revealToolbar()
                },
                onDoubleClickZoom: { target in
                    self.model.setCanvasZoom(target)
                },
                onMakeView: { view in
                    self.model.attachAnimationView(view)
                },
                onDismantleView: { view in
                    self.model.detachAnimationView(view)
                },
                onMagnifyBegan: {
                    self.model.beginCanvasMagnify()
                },
                onMagnifyEnded: { zoom in
                    self.model.endCanvasMagnify(at: zoom)
                }
            )
        }
        .background(Color.clear)
        .ignoresSafeArea()
        .contextMenu {
            if let item = model.currentItem {
                ImageContextMenu(model: model, item: item)
            }
            if model.currentItem != nil {
                Divider()
            }
            CanvasBackgroundMenu(selection: $canvasBackground)
        }
    }

    private var showsStatusCapsule: Bool {
        model.mode == .browse
            && model.showToolbar
            && !model.isCropping
            && !model.showFilmstrip
            && !model.showInspector
            && !showsUnsavedEditBar
            && model.currentItem != nil
    }

    private var showsUnsavedEditBar: Bool {
        model.mode == .browse
            && !model.isCropping
            && model.hasEdits
            && model.hasUnsavedWork
    }

    private var bottomBaseInset: CGFloat {
        if model.showFilmstrip { return 118 }
        if showsStatusCapsule { return 64 }
        return 28
    }

    private var toastBottomInset: CGFloat {
        bottomBaseInset + (showsUnsavedEditBar ? 58 : 0)
    }

    private func unsavedEditBar(item: ImageItem) -> some View {
        HStack(spacing: 8) {
            Text(item.name)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 180, alignment: .leading)

            Text("·")
                .foregroundStyle(.white.opacity(0.38))

            Text("\(model.currentIndex + 1)/\(model.images.count)")
                .monospacedDigit()

            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 1, height: 14)
                .padding(.horizontal, 2)

            Text("编辑尚未保存")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))

            Button("还原") {
                model.resetEdits()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.74))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.08), in: Capsule())
            .contentShape(Capsule())
            .help("放弃当前编辑，恢复原图")

            Button("保存") {
                model.saveEditedUsingOriginalFormat()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.black.opacity(0.82))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.88), in: Capsule())
            .contentShape(Capsule())
            .help("按原图格式保存编辑后的图片")
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(.white.opacity(0.72))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay {
            Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func statusCapsule(item: ImageItem) -> some View {
        HStack(spacing: 7) {
            Text(item.name)
                .lineLimit(1)
                .frame(maxWidth: 260, alignment: .leading)
            Text("·")
                .foregroundStyle(.white.opacity(0.38))
            Text("\(model.currentIndex + 1)/\(model.images.count)")
                .monospacedDigit()
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(.white.opacity(0.78))
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay {
            Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.28), radius: 12, y: 5)
        .fixedSize(horizontal: true, vertical: false)
        .allowsHitTesting(false)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 36, weight: .ultraLight))
                .foregroundStyle(.white.opacity(0.38))
            Text(model.loadError ?? "将图片拖入窗口，或按 ⌘O 打开图片")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.62))
            HStack(spacing: 10) {
                Button("打开图片") { model.openImagePanel() }
                Button("打开文件夹") { model.openFolderPanel() }
            }
            .buttonStyle(.bordered)
            .tint(.white.opacity(0.75))
        }
        .padding(28)
        .floatingGlass(cornerRadius: 20)
    }
}

struct CanvasBackgroundView: View {
    let mode: CanvasBackgroundMode

    var body: some View {
        Group {
            switch mode {
            case .dark:
                Color(white: 0.06, opacity: 0.94)
            case .light:
                Color(white: 0.86)
            case .checkerboard:
                CheckerboardBackground()
            }
        }
        .allowsHitTesting(false)
    }
}

private struct CheckerboardBackground: View {
    private let tileSize: CGFloat = 12

    var body: some View {
        Canvas { context, size in
            let columns = Int(ceil(size.width / tileSize)) + 1
            let rows = Int(ceil(size.height / tileSize)) + 1
            for row in 0..<rows {
                for column in 0..<columns {
                    if (row + column) % 2 == 0 {
                        let rect = CGRect(
                            x: CGFloat(column) * tileSize,
                            y: CGFloat(row) * tileSize,
                            width: tileSize,
                            height: tileSize
                        )
                        context.fill(Path(rect), with: .color(.white.opacity(0.88)))
                    }
                }
            }
        }
        .background(Color(white: 0.32))
    }
}

struct CanvasBackgroundMenu: View {
    @Binding var selection: CanvasBackgroundMode

    var body: some View {
        Menu("画布背景：\(selection.title)") {
            ForEach(CanvasBackgroundMode.allCases) { mode in
                Button {
                    selection = mode
                } label: {
                    HStack {
                        Text(mode.title)
                        Spacer(minLength: 14)
                        if mode == selection {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }
    }
}
