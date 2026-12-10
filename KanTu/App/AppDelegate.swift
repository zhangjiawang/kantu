import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        WindowBehaviorSettings.registerDefaults()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyDown(event) ?? event
        }
        installCloseMenuHandler()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.installCloseMenuHandler()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            AppModel.shared.restoreLastOpenedItemIfNeeded()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        AppModel.shared.stopSecurityScopes()
    }

    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        guard
            let window = event.window,
            window.title == "看图",
            !event.isARepeat,
            window.attachedSheet == nil,
            NSApp.modalWindow == nil,
            !AppModel.shared.isPresentingConfirmation
        else { return event }

        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])

        if event.keyCode == 53, modifiers.isEmpty {
            // 裁剪层内 Esc 先确认是否放弃裁剪。
            if AppModel.shared.isCropping {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    AppModel.shared.requestCancelCrop()
                }
                return nil
            }

            // 全屏时 Esc 先退出全屏，不受“Esc 关闭窗口”设置影响。
            if window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
                return nil
            }

            guard WindowBehaviorSettings.escapeClosesWindow else { return event }
            // 网格搜索框有内容时仍要让 Esc 关闭窗口；其他模式保留文本输入保护。
            if AppModel.shared.mode != .grid, isEditingText(window) {
                return event
            }
            DispatchQueue.main.async { [weak self] in
                self?.closeMainWindow(window)
            }
            return nil
        }

        return event
    }

    private func isEditingText(_ window: NSWindow) -> Bool {
        window.firstResponder is NSTextView || window.firstResponder is NSTextField
    }

    private func closeMainWindow(_ window: NSWindow) {
        let model = AppModel.shared
        if model.hasUnsavedWork {
            guard model.confirmCloseWindow() else { return }
            model.discardEditsForClose()
        }

        if WindowBehaviorSettings.quitWhenWindowCloses {
            NSApp.terminate(nil)
        } else {
            window.close()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first else { return }
        AppModel.shared.open(url: url)
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        guard let filename = filenames.first else {
            sender.reply(toOpenOrPrint: .failure)
            return
        }
        AppModel.shared.open(url: URL(fileURLWithPath: filename))
        sender.reply(toOpenOrPrint: .success)
    }

    private func installCloseMenuHandler() {
        guard let mainMenu = NSApp.mainMenu else { return }
        replaceCloseItems(in: mainMenu)
    }

    private func replaceCloseItems(in menu: NSMenu) {
        for item in menu.items {
            if item.action == #selector(NSWindow.performClose(_:)) {
                item.target = self
                item.action = #selector(closeWindowFromMenu(_:))
            }
            if let submenu = item.submenu {
                replaceCloseItems(in: submenu)
            }
        }
    }

    @objc func closeWindowFromMenu(_ sender: Any?) {
        guard let window = NSApp.keyWindow else { return }
        if window.title == "看图" {
            closeMainWindow(window)
        } else {
            window.performClose(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return WindowBehaviorSettings.quitWhenWindowCloses
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard AppModel.shared.hasUnsavedWork else { return .terminateNow }

        let alert = NSAlert()
        if AppModel.shared.isCropping {
            alert.messageText = "当前裁剪尚未应用"
            alert.informativeText = "退出看图会丢失当前裁剪。"
        } else {
            alert.messageText = "当前图片有未保存的编辑"
            alert.informativeText = "退出看图会丢失旋转、翻转或裁剪的修改。"
        }
        alert.alertStyle = .warning
        alert.addButton(withTitle: "放弃修改并退出")
        alert.addButton(withTitle: "取消")
        alert.buttons[0].hasDestructiveAction = true
        alert.buttons[1].keyEquivalent = "\u{1b}"
        AppModel.shared.isPresentingConfirmation = true
        defer { AppModel.shared.isPresentingConfirmation = false }
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }
}
