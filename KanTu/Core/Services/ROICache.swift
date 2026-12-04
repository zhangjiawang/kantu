import Foundation
import CoreGraphics

/// 最近浏览过的 ROI 局部图缓存。按成本淘汰，滑回旧区域可直接命中。
@MainActor
final class ROICache {
    struct Entry {
        let id: UUID
        let image: CGImage
        let rect: CGRect
        let cost: Int
    }

    private var currentItemID: String?
    private var entries: [Entry] = []
    private var totalCost = 0
    private let maxCost: Int
    private let maxCount: Int

    init(maxCost: Int = 192 * 1024 * 1024, maxCount: Int = 12) {
        self.maxCost = maxCost
        self.maxCount = maxCount
    }

    var entryCount: Int { entries.count }
    var cachedCost: Int { totalCost }

    func entry(for itemID: String, containing visibleRect: CGRect) -> Entry? {
        guard itemID == currentItemID else { return nil }
        let probe = visibleRect.insetBy(dx: -0.002, dy: -0.002)
        guard let index = entries.lastIndex(where: { $0.rect.contains(probe) }) else {
            return nil
        }
        // 命中后移到 LRU 末尾。
        let recent = entries.remove(at: index)
        entries.append(recent)
        return recent
    }

    func insert(_ image: CGImage, rect: CGRect, for itemID: String) {
        if currentItemID != itemID {
            currentItemID = itemID
            entries.removeAll()
            totalCost = 0
        }

        let cost = image.bytesPerRow * image.height
        guard cost > 0, cost <= maxCost else { return }

        // 同一区域只保留最新一份。
        if let index = entries.firstIndex(where: { $0.rect == rect }) {
            totalCost -= entries.remove(at: index).cost
        }

        entries.append(Entry(id: UUID(), image: image, rect: rect, cost: cost))
        totalCost += cost
        evictIfNeeded()
    }

    func removeAll() {
        entries.removeAll()
        totalCost = 0
        currentItemID = nil
    }

    private func evictIfNeeded() {
        while (totalCost > maxCost || entries.count > maxCount), !entries.isEmpty {
            let evicted = entries.removeFirst()
            totalCost -= evicted.cost
        }
    }
}
