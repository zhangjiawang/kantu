import SwiftUI

struct KanTuCommands: Commands {
    @ObservedObject var model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .undoRedo) {
            Button("撤销编辑") { model.undoEdit() }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!model.canUndoEdits)
            Button("重做编辑") { model.redoEdit() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!model.canRedoEdits)
        }

        CommandGroup(replacing: .newItem) {
            Button("打开图片…") { model.openImagePanel() }
                .keyboardShortcut("o", modifiers: .command)
            Button("打开文件夹…") { model.openFolderPanel() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
        }

        CommandMenu("图片") {
            Button("上一张") { model.previousImage() }
                .keyboardShortcut(.leftArrow, modifiers: [])
            Button("下一张") { model.nextImage() }
                .keyboardShortcut(.rightArrow, modifiers: [])
            Button(model.isSlideshowPlaying ? "停止幻灯片" : "幻灯片播放") { model.toggleSlideshow() }
                .keyboardShortcut(.return, modifiers: [])
                .disabled(model.mode != .browse || model.images.count < 2)
            Divider()
            Button("适合窗口") { model.fitToWindow() }
                .keyboardShortcut("0", modifiers: [])
            Button("放大") { model.zoomIn() }
                .keyboardShortcut("+", modifiers: [])
            Button("缩小") { model.zoomOut() }
                .keyboardShortcut("-", modifiers: [])
            Divider()
            Button("显示/隐藏缩略图") { model.toggleFilmstrip() }
                .keyboardShortcut("t", modifiers: [])
            Button("显示/隐藏图片信息") { model.toggleInspector() }
                .keyboardShortcut("i", modifiers: [])
            Divider()
            Button("与另一张图比较…") {
                guard let item = model.currentItem else { return }
                model.startCompare(with: item)
            }
            .keyboardShortcut("v", modifiers: [.command, .option])
            .disabled(model.currentItem == nil)
            Button(model.compareLayout == .sideBySide ? "比较：卷帘叠放" : "比较：左右并排") {
                model.toggleCompareLayout()
            }
            .disabled(model.mode != .compare)
            Button("取色…") { model.sampleColor() }
                .keyboardShortcut("p", modifiers: [.command, .option])
            Divider()
            Button("顺时针旋转") { model.rotateClockwise() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.mode != .browse || model.currentItem == nil)
            Button("逆时针旋转") { model.rotateCounterClockwise() }
                .keyboardShortcut("r", modifiers: [.command, .option])
                .disabled(model.mode != .browse || model.currentItem == nil)
            Button("水平翻转") { model.flipHorizontally() }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                .disabled(model.mode != .browse || model.currentItem == nil)
            Button("垂直翻转") { model.flipVertically() }
                .keyboardShortcut("v", modifiers: [.command, .shift])
                .disabled(model.mode != .browse || model.currentItem == nil)
            Button("裁剪…") { model.beginCrop() }
                .keyboardShortcut("k", modifiers: .command)
                .disabled(model.mode != .browse || model.currentItem == nil)
            Button("重置编辑") { model.resetEdits() }
                .disabled(model.mode != .browse || !model.hasEdits)
            Menu("保存") {
                Button("PNG…") { model.saveEdited(as: .png) }
                Button("JPEG…") { model.saveEdited(as: .jpeg) }
                Button("HEIC…") { model.saveEdited(as: .heic) }
                Button("TIFF…") { model.saveEdited(as: .tiff) }
            }
            .disabled(model.mode != .browse || model.currentItem == nil)
            Divider()
            Button("复制图片") { model.copyImage(for: model.targetItem) }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(model.targetItem == nil)
            Button("复制路径") { model.copyPath(for: model.targetItem) }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(model.targetItem == nil)
            Button("在 Finder 中显示") { model.reveal(for: model.targetItem) }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(model.targetItem == nil)
            Divider()
            Button("移到废纸篓") { model.moveToTrash(for: model.targetItem) }
                .disabled(model.targetItem == nil)
            Button("撤销移入废纸篓") { model.undoLastFileOperation() }
                .disabled(!model.canUndoFileOperation)
        }

        CommandGroup(after: .windowArrangement) {
            Button("切换全屏") { model.toggleFullscreen() }
                .keyboardShortcut("f", modifiers: [.control, .command])
        }
    }
}
