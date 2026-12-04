import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import CryptoKit

/// 网格/缩略图条使用的磁盘缓存。
///
/// 键由 URL + 修改时间 + 目标尺寸组成；文件以 PNG 原子写入，超过容量后按
/// 修改时间从旧到新清理。
actor ThumbnailDiskCache {
    static let shared = ThumbnailDiskCache()

    private let directory: URL
    private let maxBytes: Int
    private var writesSinceTrim = 0
    private let fileManager = FileManager.default

    init(directory: URL? = nil, maxBytes: Int = 512 * 1024 * 1024) {
        if let directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let bundleID = Bundle.main.bundleIdentifier ?? "com.jiawang.kantu"
            self.directory = base
                .appendingPathComponent(bundleID, isDirectory: true)
                .appendingPathComponent("Thumbnails", isDirectory: true)
        }
        self.maxBytes = maxBytes
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    func image(for key: String) -> CGImage? {
        let url = fileURL(for: key)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    func store(_ image: CGImage, for key: String) {
        guard let data = Self.pngData(for: image) else { return }
        store(data, for: key)
    }

    /// PNG 编码放到调用方线程，避免串行阻塞缓存 actor 的读写。
    func store(_ data: Data, for key: String) {
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: fileURL(for: key), options: .atomic)

        writesSinceTrim += 1
        if writesSinceTrim >= 32 {
            writesSinceTrim = 0
            trim()
        }
    }

    /// 按修改时间清理旧缩略图，保留约 90% 的容量。
    func trim() {
        let resourceKeys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: resourceKeys,
            options: [.skipsHiddenFiles]
        ) else { return }

        var entries: [(url: URL, size: Int, date: Date)] = urls.compactMap { url in
            guard
                let values = try? url.resourceValues(forKeys: Set(resourceKeys)),
                let size = values.fileSize
            else { return nil }
            return (url, size, values.contentModificationDate ?? .distantPast)
        }
        var total = entries.reduce(0) { $0 + $1.size }
        guard total > maxBytes else { return }

        entries.sort { $0.date < $1.date }
        for entry in entries {
            guard total > maxBytes * 9 / 10 else { break }
            if (try? fileManager.removeItem(at: entry.url)) != nil {
                total -= entry.size
            }
        }
    }

    func removeAll() {
        try? fileManager.removeItem(at: directory)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func cachedFileCount() -> Int {
        (try? fileManager.contentsOfDirectory(atPath: directory.path).count) ?? 0
    }

    private func fileURL(for key: String) -> URL {
        let digest = SHA256.hash(data: Data(key.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return directory.appendingPathComponent("\(digest).png")
    }

    nonisolated static func pngData(for image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
