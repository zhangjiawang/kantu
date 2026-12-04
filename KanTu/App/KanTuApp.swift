import SwiftUI

@main
struct KanTuApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        Window("看图", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 860, minHeight: 560)
                .background(WindowConfigurator())
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        .commands {
            KanTuCommands(model: model)
        }

        Settings {
            SettingsView()
        }
    }
}
