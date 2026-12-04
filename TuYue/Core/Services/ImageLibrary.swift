import Foundation
import UniformTypeIdentifiers

struct ImageLibrary {
    /// 在后台线程枚举目录；调用方取消 Task 时会尽快停止扫描。
    nonisolated static func images(in folder: URL) async throws -> [ImageItem] {
        let task = Task.detached(priority: .userInitiated) {
            try scan(in: folder, isCancelled: { Task.isCancelled })
        }
        return try await withTaskCancellationHandler(
            operation: { try await task.value },
            onCancel: { task.cancel() }
        )
    }

    /// 同步扫描实现，供后台任务与性能基准复用。
    nonisolated static func scan(
        in folder: URL,
        isCancelled: () -> Bool = { false }
    ) throws -> [ImageItem] {
        let urls = try FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )

        var items: [ImageItem] = []
        items.reserveCapacity(urls.count)

        for url in urls {
            if isCancelled() {
                throw CancellationError()
            }
            let values = try? url.resourceValues(
                forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
            )
            guard values?.isRegularFile == true, isSupportedImage(url) else { continue }
            items.append(
                ImageItem(
                    url: url,
                    fileSize: Int64(values?.fileSize ?? 0),
                    modifiedDate: values?.contentModificationDate
                )
            )
        }

        return items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func isSupportedImage(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image)
    }
}
