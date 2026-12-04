import SwiftUI

struct FloatingToolbar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                toolbarButton("chevron.left", help: "上一张", disabled: model.images.isEmpty) { model.previousImage() }
                toolbarButton("folder", help: "打开文件夹") { model.openFolderPanel() }
                toolbarButton("plus.rectangle.on.folder", help: "打开图片") { model.openImagePanel() }
            }

            Divider().frame(height: 26).overlay(Color.white.opacity(0.14))

            HStack(spacing: 3) {
                ForEach(ViewerMode.allCases) { mode in
                    Button {
                        model.setMode(mode)
                    } label: {
                        Label(mode.title, systemImage: mode.symbol)
                            .font(.system(size: 12, weight: model.mode == mode ? .semibold : .medium))
                            .padding(.horizontal, 12)
                            .frame(height: 34)
                            .background {
                                if model.mode == mode {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color.white.opacity(0.16))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                                        }
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(model.mode == mode ? .white : .white.opacity(0.78))
                }
            }
            .padding(3)
            .background(Color.black.opacity(0.19), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

            if model.mode == .browse {
                browseControls
            } else if model.mode == .grid {
                gridControls
            } else {
                compareControls
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .floatingGlass(cornerRadius: 19)
        .fixedSize(horizontal: true, vertical: false)
        .onHover { model.setToolbarHover($0) }
        .accessibilityElement(children: .contain)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            model.reportToolbarWidth(width)
        }
    }

    @ViewBuilder
    private var browseControls: some View {
        HStack(spacing: 2) {
            toolbarButton("rectangle.bottomthird.inset.filled", help: "显示缩略图", active: model.showFilmstrip) { model.toggleFilmstrip() }
            toolbarButton("info.circle", help: "图片信息", active: model.showInspector) { model.toggleInspector() }
            if model.animationInfo != nil {
                toolbarButton(
                    model.isAnimationPlaying ? "pause.fill" : "play.fill",
                    help: model.isAnimationPlaying ? "暂停动图" : "播放动图"
                ) {
                    model.toggleAnimationPlayback()
                }
            }
            Divider().frame(height: 24).overlay(Color.white.opacity(0.14)).padding(.horizontal, 4)
            toolbarButton("minus.magnifyingglass", help: "缩小") { model.zoomOut() }
            Button(model.zoomText) { model.fitToWindow() }
                .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.88))
                .frame(minWidth: 62)
                .frame(height: 32)
                .buttonStyle(.plain)
                .help("适合窗口")
            toolbarButton("plus.magnifyingglass", help: "放大") { model.zoomIn() }
            Divider().frame(height: 24).overlay(Color.white.opacity(0.14)).padding(.horizontal, 4)
            toolbarButton("rotate.left", help: "逆时针旋转 (⌥⌘R)") { model.rotateCounterClockwise() }
            toolbarButton("rotate.right", help: "顺时针旋转 (⌘R)") { model.rotateClockwise() }
            toolbarButton("flip.horizontal", help: "水平翻转 (⇧⌘H)") { model.flipHorizontally() }
            Button { model.flipVertically() } label: {
                Image(systemName: "flip.horizontal")
                    .rotationEffect(.degrees(90))
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 34, height: 34)
                    .contentShape(RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.white.opacity(0.84))
            .help("垂直翻转 (⇧⌘V)")
            editorMenu
            toolbarButton("arrow.up.left.and.arrow.down.right", help: "全屏") { model.toggleFullscreen() }
        }
    }

    @ViewBuilder
    private var gridControls: some View {
        Text("\(model.filteredImages.count) 张")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.62))
            .padding(.horizontal, 4)

        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.52))
            TextField("搜索当前文件夹", text: $model.searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .frame(width: 148)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(Color.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.12), lineWidth: 1) }

        Menu {
            ForEach(ImageSortOrder.allCases) { order in
                Button(order.title) { model.sortOrder = order }
            }
        } label: {
            Label("\(model.sortOrder.title)", systemImage: "arrow.up.arrow.down")
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Color.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var editorMenu: some View {
        Menu {
            Button("顺时针旋转") { model.rotateClockwise() }
            Button("逆时针旋转") { model.rotateCounterClockwise() }
            Divider()
            Button("水平翻转") { model.flipHorizontally() }
            Button("垂直翻转") { model.flipVertically() }
            Divider()
            Button("裁剪…") { model.beginCrop() }
            Button("重置编辑") { model.resetEdits() }
                .disabled(!model.hasEdits)
            Divider()
            Menu("导出") {
                Button("PNG…") { model.saveEdited(as: .png) }
                Button("JPEG…") { model.saveEdited(as: .jpeg) }
                Button("HEIC…") { model.saveEdited(as: .heic) }
                Button("TIFF…") { model.saveEdited(as: .tiff) }
            }
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 34)
                .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .menuStyle(.borderlessButton)
        .foregroundStyle(.white.opacity(0.84))
        .help("编辑与导出")
    }

    @ViewBuilder
    private var compareControls: some View {
        HStack(spacing: 5) {
            Text("←/→ 切换")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.62))
            Picker("切换侧", selection: compareSideBinding) {
                Text("A").tag(CompareSide.left)
                Text("B").tag(CompareSide.right)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.mini)
            .frame(width: 72)
        }
        .fixedSize()

        Button(isCompareActualSize ? "适合" : "1:1") { model.compareActualSize() }
            .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
            .foregroundStyle(.white.opacity(0.88))
            .frame(minWidth: 40)
            .frame(height: 32)
            .background(
                isCompareActualSize ? Color.white.opacity(0.16) : Color.clear,
                in: RoundedRectangle(cornerRadius: 9)
            )
            .buttonStyle(.plain)
            .help(isCompareActualSize ? "回到适合窗口" : "一个图片像素对应一个屏幕点")

        toolbarButton("arrow.left.arrow.right", help: "交换 A/B") { model.swapCompareSides() }

        Toggle("同步缩放/平移", isOn: Binding(
            get: { model.syncCompareZoom },
            set: { model.setCompareSync($0) }
        ))
        .toggleStyle(.switch)
        .controlSize(.mini)
        .font(.system(size: 11))
        .fixedSize()
        .help("开启后两侧使用同一倍率，并同步缩放与平移")
    }

    private var compareSideBinding: Binding<CompareSide> {
        Binding(
            get: { model.compareActiveSide },
            set: { model.setCompareActiveSide($0) }
        )
    }

    private var isCompareActualSize: Bool {
        let zoom: CGFloat
        if model.syncCompareZoom {
            zoom = model.compareZoomScale
        } else if model.compareActiveSide == .left {
            zoom = model.compareLeftZoomScale
        } else {
            zoom = model.compareRightZoomScale
        }
        return abs(zoom * model.compareBaseScale - 1) < 0.02
    }

    private func toolbarButton(
        _ symbol: String,
        help: String,
        active: Bool = false,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 34)
                .contentShape(RoundedRectangle(cornerRadius: 9))
                .background(active ? Color.white.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? Color.white : Color.white.opacity(0.84))
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
        .help(help)
    }
}
