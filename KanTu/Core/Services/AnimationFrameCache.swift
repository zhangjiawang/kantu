import Foundation
import CoreGraphics
import QuartzCore

/// 动图帧的 2~3 槽环形缓存（MainActor）。
///
/// 只保留当前帧与未来帧，不保留历史帧；总字节尽量不超过 20MiB。
/// 帧以 `CGImage` 引用计数共享，画布仍持有当前帧时不会重复计算内存。
@MainActor
final class AnimationFrameCache {
    enum Mode {
        case ring
        case allFrames
    }

    private(set) var frameCount = 0
    private(set) var slotCount = AnimationFrameBudget.minimumSlots
    private(set) var mode: Mode = .ring
    private(set) var currentIndex = 0
    private(set) var totalBytes = 0
    private(set) var failedIndices: Set<Int> = []

    private var frames: [Int: CGImage] = [:]
    private var bytesByIndex: [Int: Int] = [:]

    func configure(frameCount: Int, slotCount: Int, mode: Mode = .ring) {
        self.frameCount = max(frameCount, 1)
        self.mode = mode
        self.slotCount = mode == .allFrames
            ? self.frameCount
            : max(1, min(slotCount, self.frameCount))
        currentIndex = 0
        clear()
    }

    func frame(at index: Int) -> CGImage? {
        frames[index]
    }

    func store(_ image: CGImage, at index: Int) {
        guard frameCount > 0 else { return }
        let normalized = index % frameCount
        let bytes = image.bytesPerRow * image.height

        if let existing = bytesByIndex[normalized] {
            totalBytes -= existing
        }
        frames[normalized] = image
        bytesByIndex[normalized] = bytes
        totalBytes += bytes
        failedIndices.remove(normalized)

        if mode == .allFrames {
            // 实际帧大小可能和估算不同；超出 16MiB 后退回环形模式。
            if totalBytes > AnimationFrameBudget.allFrameBudgetBytes {
                mode = .ring
                slotCount = max(2, min(3, AnimationFrameBudget.ringBudgetBytes / max(bytes, 1)))
                evictOutsideWindow()
                enforceBudget()
            }
            return
        }

        // 刚解出的帧可能因异步解码期间时间轴前进而落到窗口外，
        // 这里仍保留它，由下一次 setCurrent / 预算淘汰清理。
        evictOutsideWindow(keeping: normalized)
        enforceBudget()
    }

    func markFailed(_ index: Int) {
        failedIndices.insert(index % max(frameCount, 1))
    }

    func setCurrent(_ index: Int) {
        guard frameCount > 0 else { return }
        currentIndex = index % frameCount
        if mode == .ring {
            evictOutsideWindow()
        }
    }

    /// 环形模式返回当前帧 + 未来帧；全帧模式返回尚未解码的所有帧。
    func missingWindowIndices() -> [Int] {
        guard frameCount > 0 else { return [] }
        let count = mode == .allFrames ? frameCount : slotCount
        var result: [Int] = []
        for offset in 0..<count {
            let index = (currentIndex + offset) % frameCount
            if frames[index] == nil, !failedIndices.contains(index) {
                result.append(index)
            }
        }
        return result
    }

    func windowIndices() -> [Int] {
        guard frameCount > 0 else { return [] }
        if mode == .allFrames {
            return Array(0..<frameCount)
        }
        return (0..<slotCount).map { (currentIndex + $0) % frameCount }
    }

    /// 内存压力时保留当前帧、清空其余缓存。
    func clearFuture() {
        for index in frames.keys where index != currentIndex {
            if let bytes = bytesByIndex.removeValue(forKey: index) {
                totalBytes -= bytes
            }
            frames.removeValue(forKey: index)
        }
    }

    func clear() {
        frames.removeAll()
        bytesByIndex.removeAll()
        failedIndices.removeAll()
        totalBytes = 0
    }

    var cachedIndices: [Int] {
        frames.keys.sorted()
    }

    private func evictOutsideWindow(keeping kept: Int? = nil) {
        guard frameCount > 0 else { return }
        let keep = Set(windowIndices())
        for index in frames.keys where !keep.contains(index) && index != kept {
            if let bytes = bytesByIndex.removeValue(forKey: index) {
                totalBytes -= bytes
            }
            frames.removeValue(forKey: index)
        }
    }

    private func enforceBudget() {
        guard totalBytes > AnimationFrameBudget.ringBudgetBytes else { return }
        // 先淘汰离当前帧最远的未来帧，当前帧最后才动。
        let ordered = frames.keys.sorted {
            windowOffset(of: $0) > windowOffset(of: $1)
        }
        for index in ordered where index != currentIndex {
            guard totalBytes > AnimationFrameBudget.ringBudgetBytes else { break }
            if let bytes = bytesByIndex.removeValue(forKey: index) {
                totalBytes -= bytes
            }
            frames.removeValue(forKey: index)
        }
    }

    /// 帧相对当前帧的环形前进距离；窗口外的帧距离更大，优先淘汰。
    private func windowOffset(of index: Int) -> Int {
        guard frameCount > 0 else { return 0 }
        return (index - currentIndex + frameCount) % frameCount
    }
}

/// 动图播放时间轴：按每帧时长推进，落后时直接跳到应显示的帧。
/// 与 AppKit/Quartz 解耦，便于单测。
struct AnimationTimeline {
    let durations: [TimeInterval]
    let loopCount: Int

    private(set) var index: Int
    private(set) var deadline: CFTimeInterval
    private(set) var completedLoops = 0
    private(set) var isFinished = false

    init(durations: [TimeInterval], loopCount: Int, startIndex: Int = 0, startTime: CFTimeInterval) {
        let safeDurations = durations.isEmpty ? [0.1] : durations
        self.durations = safeDurations
        self.loopCount = max(0, loopCount)
        self.index = startIndex % safeDurations.count
        self.deadline = startTime + safeDurations[self.index]
    }

    /// 若到达下一帧的时间点则推进；返回应显示的新下标。
    /// 落后多帧时一次跳到当前时刻对应的帧，不补播。
    mutating func advance(to now: CFTimeInterval) -> Int? {
        guard !isFinished, isDue(now) else { return nil }

        var changed = false
        var hops = 0
        while isDue(now), !isFinished {
            if index == durations.count - 1 {
                completedLoops += 1
                if loopCount > 0, completedLoops >= loopCount {
                    isFinished = true
                    break
                }
            }
            index = (index + 1) % durations.count
            deadline += durations[index]
            changed = true
            hops += 1
            // 防御异常时间跳跃，避免长时间卡在循环里。
            if hops > 10_000 {
                deadline = now + durations[index]
                break
            }
        }
        return changed && !isFinished ? index : nil
    }

    /// 暂停恢复后从当前帧重新计时，不追补暂停期间的时间。
    mutating func restart(at time: CFTimeInterval) {
        deadline = time + durations[index]
    }

    /// 用 1ns 容差比较，避免时长累加的浮点误差把一帧推迟。
    private func isDue(_ now: CFTimeInterval) -> Bool {
        now + 1e-9 >= deadline
    }
}
