import SwiftUI

struct ImageContextMenu: View {
    @ObservedObject var model: AppModel
    let item: ImageItem

    var body: some View {
        Button("复制图片") {
            model.copyImage(for: item)
        }
        Button("复制路径") {
            model.copyPath(for: item)
        }
        Button("在 Finder 中显示") {
            model.reveal(for: item)
        }
        Button("与另一张图比较…") {
            model.startCompare(with: item)
        }

        if model.images.contains(where: { $0.id == item.id }) {
            Divider()

            Button("移到废纸篓", role: .destructive) {
                model.moveToTrash(for: item)
            }
        }
        if model.canUndoFileOperation {
            Button("撤销移入废纸篓") {
                model.undoLastFileOperation()
            }
        }
    }
}
