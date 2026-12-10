import SwiftUI

enum CanvasBackgroundMode: String, CaseIterable, Identifiable {
    case dark
    case light
    case checkerboard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: return "深色"
        case .light: return "浅色"
        case .checkerboard: return "棋盘格"
        }
    }
}

enum CanvasBackgroundSettings {
    static let key = "KanTu.canvasBackground"
    static let defaultValue: CanvasBackgroundMode = .dark

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [key: defaultValue.rawValue])
    }
}

struct SettingsView: View {
    @StateObject private var defaultApps = DefaultAppManager()

    @AppStorage(CanvasBackgroundSettings.key)
    private var canvasBackground: CanvasBackgroundMode = CanvasBackgroundSettings.defaultValue

    @AppStorage(ColorCopySettings.key)
    private var colorCopyFormat: ColorCopyFormat = ColorCopySettings.defaultValue

    @AppStorage(ZoomSettings.maxZoomPercentKey)
    private var maxZoomPercent = ZoomSettings.defaultMaxZoomPercent

    @AppStorage(ZoomSettings.pinchAnchorKey)
    private var pinchAnchor: PinchAnchorMode = ZoomSettings.defaultPinchAnchor

    @AppStorage(LargeImageSettings.modeKey)
    private var largeImageMode: LargeImageDisplayMode = LargeImageSettings.defaultMode

    @AppStorage(SlideshowSettings.intervalKey)
    private var slideshowInterval = SlideshowSettings.defaultInterval

    @AppStorage(WindowBehaviorSettings.escapeClosesWindowKey)
    private var escapeClosesWindow = WindowBehaviorSettings.defaultEscapeClosesWindow

    @AppStorage(WindowBehaviorSettings.quitWhenWindowClosesKey)
    private var quitWhenWindowCloses = WindowBehaviorSettings.defaultQuitWhenWindowCloses

    var body: some View {
        Form {
            Section {
                Picker("画布背景", selection: $canvasBackground) {
                    ForEach(CanvasBackgroundMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("画布")
            } footer: {
                Text("浏览和比较模式的透明区域显示方式；也可以在图片上右键快速切换。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("复制格式", selection: $colorCopyFormat) {
                    ForEach(ColorCopyFormat.allCases) { format in
                        Text(format.title).tag(format)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("取色")
            } footer: {
                Text("也可以右键工具栏取色按钮切换。切换后会把最近一次取色按新格式复制到剪贴板。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("不限制最大缩放", isOn: unlimitedBinding)

                Picker("捏合缩放锚点", selection: $pinchAnchor) {
                    ForEach(PinchAnchorMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if maxZoomPercent > 0 {
                    HStack {
                        Text("最大缩放")
                        Spacer()
                        TextField("", value: $maxZoomPercent, format: .number)
                            .frame(width: 58)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                        Text("%")
                            .foregroundStyle(.secondary)
                        Stepper("", value: $maxZoomPercent, in: 100...10000, step: 100)
                            .labelsHidden()
                    }
                }
            } header: {
                Text("缩放")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        maxZoomPercent > 0
                            ? "浏览和比较模式最高放大到 \(maxZoomPercent)%。"
                            : "不限制放大上限；缩放只改变显示比例，不会增加图片的内存占用。"
                    )
                    Text("锚点设置只影响浏览模式；比较模式始终跟随鼠标指针。")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Text("播放间隔")
                    Spacer()
                    TextField("", value: $slideshowInterval, format: .number)
                        .frame(width: 58)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                    Text("秒")
                        .foregroundStyle(.secondary)
                    Stepper("", value: $slideshowInterval, in: SlideshowSettings.minimumInterval...SlideshowSettings.maximumInterval, step: 0.5)
                        .labelsHidden()
                }
            } header: {
                Text("幻灯片")
            } footer: {
                Text("在浏览模式按 Return 开始或停止幻灯片，播放到末张后循环。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("超大图显示", selection: $largeImageMode) {
                    ForEach(LargeImageDisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("大图")
            } footer: {
                Text("整图优先：滚动稳定清晰，内存占用较高；局部高清：只解码可见区域，滑动时逐步加载。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Button("全部设为默认") {
                        defaultApps.setAll(true)
                    }
                    .disabled(defaultApps.isApplyingAll || !defaultApps.busyFormats.isEmpty || defaultApps.allAreDefault)

                    Button("恢复全部默认应用") {
                        defaultApps.setAll(false)
                    }
                    .disabled(defaultApps.isApplyingAll || !defaultApps.busyFormats.isEmpty)

                    if defaultApps.isApplyingAll {
                        ProgressView()
                            .controlSize(.small)
                    }
                }

                ForEach(DefaultAppManager.featuredFormats) { format in
                    defaultFormatRow(format)
                }

                DisclosureGroup("更多格式（ImageIO 支持）") {
                    ForEach(DefaultAppManager.otherFormats) { format in
                        defaultFormatRow(format)
                    }
                }
            } header: {
                Text("默认打开格式")
            } footer: {
                Text("列表包含 ImageIO 能读取的全部图片格式，常用格式在顶部。macOS 可能显示系统确认；关闭时会恢复此前默认应用或系统可用的预览应用。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("按 Esc 关闭窗口", isOn: $escapeClosesWindow)
                Toggle("关闭窗口时退出看图", isOn: $quitWhenWindowCloses)
            } header: {
                Text("窗口")
            } footer: {
                Text("关闭窗口时退出会同时移除 Dock 图标；⌘Q 始终退出。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 380, height: 580)
        .onAppear {
            ZoomSettings.registerDefaults()
            WindowBehaviorSettings.registerDefaults()
            LargeImageSettings.registerDefaults()
            CanvasBackgroundSettings.registerDefaults()
            ColorCopySettings.registerDefaults()
            defaultApps.refresh()
        }
        .alert("无法设置默认应用", isPresented: Binding(
            get: { defaultApps.errorMessage != nil },
            set: { if !$0 { defaultApps.clearError() } }
        )) {
            Button("好") { defaultApps.clearError() }
        } message: {
            Text(defaultApps.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func defaultFormatRow(_ format: DefaultAppFormat) -> some View {
        HStack {
            Toggle(format.title, isOn: Binding(
                get: { defaultApps.isDefault[format.id] ?? false },
                set: { defaultApps.setDefault($0, for: format) }
            ))
            .disabled(defaultApps.isApplyingAll || defaultApps.busyFormats.contains(format.id))

            if defaultApps.busyFormats.contains(format.id) {
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    private var unlimitedBinding: Binding<Bool> {
        Binding(
            get: { maxZoomPercent <= 0 },
            set: { unlimited in
                maxZoomPercent = unlimited ? 0 : ZoomSettings.defaultMaxZoomPercent
            }
        )
    }
}
