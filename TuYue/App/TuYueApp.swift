import SwiftUI

@main
struct TuYueApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        Window("图阅", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 860, minHeight: 560)
                .background(WindowConfigurator())
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        .commands {
            TuYueCommands(model: model)
        }

        Settings {
            SettingsView()
        }
    }
}
