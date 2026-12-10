import AppKit
import SwiftUI

struct FloatingToolbar: View {
    @ObservedObject var model: AppModel
    @State private var editorMenuActions = ToolbarMenuActionBox()
    @State private var sortMenuActions = ToolbarMenuActionBox()

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                toolbarButton("chevron.left", help: "上一张", disabled: model.images.isEmpty) { model.previousImage() }
                toolbarButton("chevron.right", help: "下一张", disabled: model.images.isEmpty) { model.nextImage() }
                toolbarButton("folder", help: "打开文件夹") { model.openFolderPanel() }
                toolbarButton("photo.badge.plus", help: "打开图片") { model.openImagePanel() }
            }

            Divider().frame(height: 26).overlay(Color.white.opacity(0.14))

            HStack(spacing: 3) {
                ForEach(ViewerMode.allCases.filter { $0 != .compare }) { mode in
                    Button {
                        model.setMode(mode)
                    } label: {
                        Label(mode.title, systemImage: mode.symbol)
                            .font(.system(size: 12, weight: model.mode == mode ? .semibold : .medium))
                            .padding(.horizontal, 12)
                            .frame(height: 34)
                            .contentShape(Rectangle())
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
                    .contentShape(Rectangle())
                    .foregroundStyle(model.mode == mode ? .white : .white.opacity(0.78))
                    .accessibilityLabel(mode.title)
                    .accessibilityAddTraits(model.mode == mode ? AccessibilityTraits.isSelected : [])
                    .toolbarHoverShine(cornerRadius: 10)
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
            } else if model.images.count > 1 {
                toolbarButton(
                    model.isSlideshowPlaying ? "pause.fill" : "play.fill",
                    help: model.isSlideshowPlaying ? "停止幻灯片" : "幻灯片播放 (Return)"
                ) {
                    model.toggleSlideshow()
                }
            }
            Divider().frame(height: 24).overlay(Color.white.opacity(0.14)).padding(.horizontal, 4)
            toolbarButton("minus.magnifyingglass", help: "缩小") { model.zoomOut() }
            Button(model.zoomText) { model.fitToWindow() }
                .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.88))
                .frame(minWidth: 62)
                .frame(height: 32)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
                .help("适合窗口")
                .accessibilityLabel("缩放比例：\(model.zoomText)")
                .accessibilityHint("单击适合窗口")
                .toolbarHoverShine(cornerRadius: 8)
            toolbarButton("plus.magnifyingglass", help: "放大") { model.zoomIn() }
            Divider().frame(height: 24).overlay(Color.white.opacity(0.14)).padding(.horizontal, 4)
            rotateButton
            flipButton
            eyedropperButton
            editorMenu
            Divider().frame(height: 24).overlay(Color.white.opacity(0.14)).padding(.horizontal, 4)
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

        Button {
            showSortMenu()
        } label: {
            HStack(spacing: 6) {
                Label("\(model.sortOrder.title)", systemImage: "arrow.up.arrow.down")
                    .font(.system(size: 11, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .opacity(0.7)
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .background(Color.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .foregroundStyle(.white.opacity(0.82))
        .help("排序")
        .accessibilityLabel("排序")
        .accessibilityHint("打开排序菜单")
        .toolbarHoverShine(cornerRadius: 9)
    }

    /// 取色按钮：单击打开系统吸管，取到的颜色显示为色块，单击可重新取色。
    private var eyedropperButton: some View {
        Button { model.sampleColor() } label: {
            ZStack {
                Image(systemName: "eyedropper")
                    .font(.system(size: 14, weight: .medium))
                if let sampled = model.sampledColor {
                    Circle()
                        .fill(Color(sampled.nsColor))
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 1))
                        .offset(x: 9, y: -9)
                }
            }
            .frame(width: 34, height: 34)
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white.opacity(0.84))
        .help(model.sampledColor.map { "取色 \($0.copyString(for: model.colorCopyFormat))（已复制），单击重新取色" } ?? "取色 (⌥⌘P)")
        .accessibilityLabel(model.sampledColor.map { "取色 \($0.copyString(for: model.colorCopyFormat))，已复制" } ?? "取色")
        .toolbarHoverShine(cornerRadius: 9)
        .contextMenu {
            ForEach(ColorCopyFormat.allCases) { format in
                Button {
                    model.setColorCopyFormat(format)
                } label: {
                    HStack {
                        Text(format.title)
                        Spacer(minLength: 12)
                        if model.colorCopyFormat == format {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }
    }

    /// 单个旋转按钮：单击顺时针，按住 ⌥ 单击逆时针，右键菜单可显式选择方向。
    private var rotateButton: some View {
        Button {
            if NSEvent.modifierFlags.contains(.option) {
                model.rotateCounterClockwise()
            } else {
                model.rotateClockwise()
            }
        } label: {
            Image(systemName: "rotate.right")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 34)
                .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white.opacity(0.84))
        .help("顺时针旋转 (⌘R)；按住 ⌥ 为逆时针 (⌥⌘R)")
        .accessibilityLabel("旋转")
        .accessibilityHint("单击顺时针旋转；按住 Option 单击逆时针旋转")
        .toolbarHoverShine(cornerRadius: 9)
        .contextMenu {
            Button("顺时针旋转 (⌘R)") { model.rotateClockwise() }
            Button("逆时针旋转 (⌥⌘R)") { model.rotateCounterClockwise() }
        }
    }

    /// 单个翻转按钮：单击水平翻转，按住 ⌥ 单击垂直翻转，右键菜单可显式选择方向。
    private var flipButton: some View {
        Button {
            if NSEvent.modifierFlags.contains(.option) {
                model.flipVertically()
            } else {
                model.flipHorizontally()
            }
        } label: {
            Image(systemName: "flip.horizontal")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 34)
                .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white.opacity(0.84))
        .help("水平翻转 (⇧⌘H)；按住 ⌥ 为垂直翻转 (⇧⌘V)")
        .accessibilityLabel("翻转")
        .accessibilityHint("单击水平翻转；按住 Option 单击垂直翻转")
        .toolbarHoverShine(cornerRadius: 9)
        .contextMenu {
            Button("水平翻转 (⇧⌘H)") { model.flipHorizontally() }
            Button("垂直翻转 (⇧⌘V)") { model.flipVertically() }
        }
    }

    private var editorMenu: some View {
        Button {
            showEditorMenu()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 14, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .opacity(0.7)
            }
            .padding(.horizontal, 6)
            .frame(height: 34)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .foregroundStyle(.white.opacity(0.84))
        .help("编辑与保存")
        .accessibilityLabel("编辑与保存")
        .accessibilityHint("打开裁剪、重置与保存菜单")
        .toolbarHoverShine(cornerRadius: 9)
    }

    private func showSortMenu() {
        let box = sortMenuActions
        box.removeAll()
        let menu = NSMenu(title: "排序")
        menu.autoenablesItems = false
        for order in ImageSortOrder.allCases {
            let item = makeMenuItem(order.title, box: box) {
                model.sortOrder = order
            }
            item.state = model.sortOrder == order ? .on : .off
            menu.addItem(item)
        }
        present(menu)
    }

    private func showEditorMenu() {
        let box = editorMenuActions
        box.removeAll()
        let menu = NSMenu(title: "编辑与保存")
        menu.autoenablesItems = false

        menu.addItem(makeMenuItem("撤销", box: box, enabled: model.canUndoEdits) { model.undoEdit() })
        menu.addItem(makeMenuItem("重做", box: box, enabled: model.canRedoEdits) { model.redoEdit() })
        menu.addItem(.separator())
        menu.addItem(makeMenuItem("裁剪…", box: box) { model.beginCrop() })
        menu.addItem(makeMenuItem("重置编辑", box: box, enabled: model.hasEdits) { model.resetEdits() })
        menu.addItem(.separator())

        let exportMenu = NSMenu(title: "保存")
        exportMenu.autoenablesItems = false
        exportMenu.addItem(makeMenuItem("PNG…", box: box) { model.saveEdited(as: .png) })
        exportMenu.addItem(makeMenuItem("JPEG…", box: box) { model.saveEdited(as: .jpeg) })
        exportMenu.addItem(makeMenuItem("HEIC…", box: box) { model.saveEdited(as: .heic) })
        exportMenu.addItem(makeMenuItem("TIFF…", box: box) { model.saveEdited(as: .tiff) })
        let exportItem = NSMenuItem(title: "保存", action: nil, keyEquivalent: "")
        exportItem.submenu = exportMenu
        menu.addItem(exportItem)

        present(menu)
    }

    private func makeMenuItem(
        _ title: String,
        box: ToolbarMenuActionBox,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(ToolbarMenuActionBox.fire(_:)), keyEquivalent: "")
        item.target = box
        item.tag = box.append(action)
        item.isEnabled = enabled
        return item
    }

    private func present(_ menu: NSMenu) {
        guard
            let window = NSApp.keyWindow ?? NSApp.mainWindow,
            let view = window.contentView
        else { return }
        let screenPoint = NSEvent.mouseLocation
        let windowPoint = window.convertPoint(fromScreen: screenPoint)
        let localPoint = view.convert(windowPoint, from: nil)
        menu.popUp(positioning: nil, at: localPoint, in: view)
    }

    @ViewBuilder
    private var compareControls: some View {
        HStack(spacing: 6) {
            toolbarButton(
                model.compareLayout == .sideBySide ? "square.on.square" : "rectangle.split.2x1",
                help: model.compareLayout == .sideBySide ? "切换为卷帘叠放" : "切换为左右并排"
            ) {
                model.toggleCompareLayout()
            }

            Divider().frame(height: 24).overlay(Color.white.opacity(0.14))

            HStack(spacing: 4) {
                compareSideControl
                toolbarButton("arrow.left.arrow.right", help: "交换 A/B") { model.swapCompareSides() }
            }

            Divider().frame(height: 24).overlay(Color.white.opacity(0.14))

            Button(isCompareActualSize ? "适合" : "1:1") { model.compareActualSize() }
                .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.88))
                .frame(minWidth: 42)
                .frame(height: 34)
                .contentShape(RoundedRectangle(cornerRadius: 9))
                .background(
                    Color.white.opacity(isCompareActualSize ? 0.16 : 0.06),
                    in: RoundedRectangle(cornerRadius: 9)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                }
                .buttonStyle(.plain)
                .help(isCompareActualSize ? "回到适合窗口" : "一个图片像素对应一个屏幕点")
                .accessibilityLabel(isCompareActualSize ? "适合窗口" : "一比一像素")
                .accessibilityHint("切换比较视图的缩放方式")
                .toolbarHoverShine(cornerRadius: 9)

            Divider().frame(height: 24).overlay(Color.white.opacity(0.14))

            Toggle("同步缩放/平移", isOn: Binding(
                get: { model.syncCompareZoom },
                set: { model.setCompareSync($0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.mini)
            .font(.system(size: 11))
            .fixedSize()
            .disabled(model.compareLayout == .split)
            .opacity(model.compareLayout == .split ? 0.45 : 1)
            .help(
                model.compareLayout == .split
                    ? "卷帘模式两张图叠在同一坐标系，必须同倍率对齐"
                    : "开启后两侧使用同一倍率，并同步缩放与平移"
            )
        }
        .fixedSize()
    }

    private var compareSideControl: some View {
        HStack(spacing: 2) {
            compareSideButton(.left, title: "A")
            compareSideButton(.right, title: "B")
        }
        .padding(2)
        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .help("选择方向键切换的一侧")
    }

    private func compareSideButton(_ side: CompareSide, title: String) -> some View {
        let isActive = model.compareActiveSide == side
        return Button {
            model.setCompareActiveSide(side)
        } label: {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(isActive ? Color.black.opacity(0.82) : Color.white.opacity(0.55))
                .frame(width: 26, height: 26)
                .background(
                    isActive ? Color(red: 0.65, green: 0.82, blue: 0.75) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(side == .left ? "A 侧：方向键切换这一侧" : "B 侧：方向键切换这一侧")
        .accessibilityLabel("\(title) 侧")
        .accessibilityAddTraits(isActive ? AccessibilityTraits.isSelected : [])
        .toolbarHoverShine(cornerRadius: 7)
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
        .accessibilityLabel(help)
        .toolbarHoverShine(cornerRadius: 9, enabled: !disabled)
    }
}

private final class ToolbarMenuActionBox: NSObject {
    private var actions: [() -> Void] = []

    @discardableResult
    func append(_ action: @escaping () -> Void) -> Int {
        actions.append(action)
        return actions.count - 1
    }

    func removeAll() {
        actions.removeAll()
    }

    @objc func fire(_ sender: NSMenuItem) {
        guard actions.indices.contains(sender.tag) else { return }
        actions[sender.tag]()
    }
}
