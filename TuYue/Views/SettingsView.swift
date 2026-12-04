import SwiftUI

struct SettingsView: View {
    @AppStorage(ZoomSettings.maxZoomPercentKey)
    private var maxZoomPercent = ZoomSettings.defaultMaxZoomPercent

    @AppStorage(ZoomSettings.pinchAnchorKey)
    private var pinchAnchor: PinchAnchorMode = ZoomSettings.defaultPinchAnchor

    @AppStorage(LargeImageSettings.modeKey)
    private var largeImageMode: LargeImageDisplayMode = LargeImageSettings.defaultMode

    @AppStorage(WindowBehaviorSettings.escapeClosesWindowKey)
    private var escapeClosesWindow = WindowBehaviorSettings.defaultEscapeClosesWindow

    @AppStorage(WindowBehaviorSettings.quitWhenWindowClosesKey)
    private var quitWhenWindowCloses = WindowBehaviorSettings.defaultQuitWhenWindowCloses

    var body: some View {
        Form {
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
                Toggle("按 Esc 关闭窗口", isOn: $escapeClosesWindow)
                Toggle("关闭窗口时退出图阅", isOn: $quitWhenWindowCloses)
            } header: {
                Text("窗口")
            } footer: {
                Text("关闭窗口时退出会同时移除 Dock 图标；⌘Q 始终退出。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 380, height: 500)
        .onAppear {
            ZoomSettings.registerDefaults()
            WindowBehaviorSettings.registerDefaults()
            LargeImageSettings.registerDefaults()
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
