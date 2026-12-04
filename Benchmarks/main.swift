import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Darwin

func architectureName() -> String {
    #if arch(arm64)
    return "arm64"
    #elseif arch(x86_64)
    return "x86_64"
    #else
    return "unknown"
    #endif
}

// MARK: - 基准环境

let root = FileManager.default.temporaryDirectory
    .appendingPathComponent("TuYueBenchmarks-\(UUID().uuidString)", isDirectory: true)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: root) }

func elapsedMs(_ body: () throws -> Void) rethrows -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    try body()
    let end = DispatchTime.now().uptimeNanoseconds
    return Double(end - start) / 1_000_000
}

func residentMemoryMB() -> Double {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
        }
    }
    guard result == KERN_SUCCESS else { return 0 }
    return Double(info.resident_size) / (1024 * 1024)
}

func makeTestImage(width: Int, height: Int) -> CGImage {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("无法创建 \(width)x\(height) 的位图上下文")
    }

    let colors = [
        CGColor(red: 0.05, green: 0.20, blue: 0.32, alpha: 1),
        CGColor(red: 0.55, green: 0.72, blue: 0.55, alpha: 1),
        CGColor(red: 0.95, green: 0.72, blue: 0.38, alpha: 1)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 0.55, 1]) {
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: 0),
            end: CGPoint(x: width, y: height),
            options: []
        )
    }

    // 加入一些高频细节，避免压缩后全是平滑渐变、低估解码成本。
    for index in 0..<256 {
        let size = CGFloat(20 + (index * 37) % 180)
        let x = CGFloat((index * 733) % max(width, 1))
        let y = CGFloat((index * 977) % max(height, 1))
        context.setFillColor(
            CGColor(
                red: CGFloat((index * 13) % 255) / 255,
                green: CGFloat((index * 29) % 255) / 255,
                blue: CGFloat((index * 47) % 255) / 255,
                alpha: 0.35
            )
        )
        context.fillEllipse(in: CGRect(x: x, y: y, width: size, height: size))
    }

    guard let image = context.makeImage() else {
        fatalError("无法生成测试图片")
    }
    return image
}

func writeImage(_ image: CGImage, to url: URL, type: UTType, quality: Double) throws {
    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        type.identifier as CFString,
        1,
        nil
    ) else {
        throw NSError(domain: "Benchmarks", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法创建图片目标 \(url.path)"])
    }
    CGImageDestinationAddImage(
        destination,
        image,
        [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
    )
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "Benchmarks", code: 2, userInfo: [NSLocalizedDescriptionKey: "无法写入图片 \(url.path)"])
    }
}

// MARK: - 准备素材

let setupStart = DispatchTime.now().uptimeNanoseconds
let image24URL = root.appendingPathComponent("photo-24mp.jpg")
let image50URL = root.appendingPathComponent("photo-50mp.jpg")
let image80URL = root.appendingPathComponent("photo-80mp.jpg")
let scanFolder = root.appendingPathComponent("scan-folder", isDirectory: true)
try FileManager.default.createDirectory(at: scanFolder, withIntermediateDirectories: true)

try writeImage(makeTestImage(width: 6000, height: 4000), to: image24URL, type: .jpeg, quality: 0.9)
try writeImage(makeTestImage(width: 8688, height: 5792), to: image50URL, type: .jpeg, quality: 0.88)
try writeImage(makeTestImage(width: 10000, height: 8000), to: image80URL, type: .jpeg, quality: 0.86)

// 只用于目录枚举，不需要真实图片内容。
for index in 0..<500 {
    let name = String(format: "scan-%04d.jpg", index)
    FileManager.default.createFile(
        atPath: scanFolder.appendingPathComponent(name).path,
        contents: Data("benchmark".utf8)
    )
}
let setupMs = Double(DispatchTime.now().uptimeNanoseconds - setupStart) / 1_000_000

// MARK: - 基准

func format(_ milliseconds: Double) -> String {
    milliseconds < 1 ? String(format: "%.2f ms", milliseconds) : String(format: "%.1f ms", milliseconds)
}

func row(_ name: String, _ milliseconds: Double, _ note: String = "") {
    let padded = name.padding(toLength: 38, withPad: " ", startingAt: 0)
    let time = format(milliseconds).padding(toLength: 12, withPad: " ", startingAt: 0)
    print("\(padded)\(time)\(note)")
}

print("图阅 0.8 性能基准")
print("macOS \(ProcessInfo.processInfo.operatingSystemVersionString) · \(architectureName())")
print("素材生成 \(format(setupMs))（6000×4000 / 8688×5792 / 10000×8000 JPEG，500 个文件）")
print(String(repeating: "─", count: 72))
print("场景".padding(toLength: 38, withPad: " ", startingAt: 0) + "耗时".padding(toLength: 12, withPad: " ", startingAt: 0) + "备注")

// 预热 ImageIO，避免把框架首次初始化计入第一个解码样本。
_ = ImageDecoder.thumbnail(at: image24URL, maxPixelSize: 64)
_ = ImageDecoder.preview(at: image24URL, maxPixelSize: 3072)
ImageDecoder.clearCaches()

func bitmapMB(_ image: CGImage?) -> Double {
    guard let image else { return 0 }
    return Double(image.bytesPerRow * image.height) / (1024 * 1024)
}

let baselineMemoryMB = residentMemoryMB()
var peakMemoryMB = baselineMemoryMB
func notePeak() {
    peakMemoryMB = max(peakMemoryMB, residentMemoryMB())
}

var scanResultCount = 0
let scanMs = try elapsedMs {
    scanResultCount = try ImageLibrary.scan(in: scanFolder).count
}
row("目录枚举（500 张）", scanMs, "\(scanResultCount) 项")

var cancelChecks = 0
var cancellationWorked = false
do {
    _ = try ImageLibrary.scan(in: scanFolder, isCancelled: {
        cancelChecks += 1
        return cancelChecks > 10
    })
} catch is CancellationError {
    cancellationWorked = true
}
row("目录枚举取消响应", 0, cancellationWorked ? "第 \(cancelChecks) 项前停止" : "未响应取消")
notePeak()

ImageDecoder.clearCaches()
var preview24: CGImage?
let previewColdMs = elapsedMs {
    preview24 = ImageDecoder.preview(at: image24URL, maxPixelSize: 3072)
}
row("24MP 预览解码（3072px，冷）", previewColdMs, preview24 == nil ? "失败" : "位图 \(String(format: "%.1f", bitmapMB(preview24))) MB")
notePeak()

let previewWarmMs = elapsedMs {
    _ = ImageDecoder.preview(at: image24URL, maxPixelSize: 3072)
}
row("24MP 预览解码（缓存命中）", previewWarmMs, previewColdMs > 0 ? String(format: "%.0fx", previewColdMs / max(previewWarmMs, 0.001)) : "")

ImageDecoder.clearCaches()
var thumb24: CGImage?
let thumbColdMs = elapsedMs {
    thumb24 = ImageDecoder.thumbnail(at: image24URL, maxPixelSize: 360)
}
row("缩略图解码（360px，冷）", thumbColdMs, "位图 \(String(format: "%.1f", bitmapMB(thumb24))) MB")
let thumbWarmMs = elapsedMs {
    _ = ImageDecoder.thumbnail(at: image24URL, maxPixelSize: 360)
}
row("缩略图解码（缓存命中）", thumbWarmMs, thumbColdMs > 0 ? String(format: "%.0fx", thumbColdMs / max(thumbWarmMs, 0.001)) : "")

ImageDecoder.clearCaches()
var preview50: CGImage?
let preview50Ms = elapsedMs {
    preview50 = ImageDecoder.preview(at: image50URL, maxPixelSize: 3072)
}
row("50MP 预览解码（3072px，冷）", preview50Ms, "位图 \(String(format: "%.1f", bitmapMB(preview50))) MB")
notePeak()

ImageDecoder.clearCaches()
var full24: CGImage?
let full24Ms = elapsedMs {
    full24 = ImageDecoder.fullImage(at: image24URL)
}
row("24MP 原图解码（冷）", full24Ms, "位图 \(String(format: "%.1f", bitmapMB(full24))) MB")
notePeak()

ImageDecoder.clearCaches()
var full50: CGImage?
let full50Ms = elapsedMs {
    full50 = ImageDecoder.fullImage(at: image50URL)
}
row("50MP 原图解码（冷）", full50Ms, "位图 \(String(format: "%.1f", bitmapMB(full50))) MB")
notePeak()

ImageDecoder.clearCaches()
var full80: CGImage?
let full80Ms = elapsedMs {
    full80 = ImageDecoder.fullImage(at: image80URL)
}
row("80MP 原图解码（内存预算内）", full80Ms, "位图 \(String(format: "%.1f", bitmapMB(full80))) MB · 长边 \(full80?.width ?? 0)")
notePeak()

print(String(repeating: "─", count: 72))
print(String(format: "进程常驻内存：起始 %.0f MB · 峰值 %.0f MB · 结束 %.0f MB",
             baselineMemoryMB, peakMemoryMB, residentMemoryMB()))
