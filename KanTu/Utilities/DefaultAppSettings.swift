import AppKit
import Combine
import ImageIO
import UniformTypeIdentifiers

struct DefaultAppFormat: Identifiable {
    let id: String
    let title: String
    let type: UTType
}

/// 管理“看图”作为各图片格式默认打开应用的开关。
@MainActor
final class DefaultAppManager: ObservableObject {
    /// 设置页优先展示的常用格式。
    static let featuredFormats: [DefaultAppFormat] = [
        DefaultAppFormat(id: "public.jpeg", title: "JPEG", type: .jpeg),
        DefaultAppFormat(id: "public.png", title: "PNG / APNG", type: .png),
        DefaultAppFormat(id: "public.heic", title: "HEIC", type: .heic),
        DefaultAppFormat(id: "com.compuserve.gif", title: "GIF", type: .gif),
        DefaultAppFormat(id: "public.tiff", title: "TIFF", type: .tiff),
        DefaultAppFormat(id: "org.webmproject.webp", title: "WebP", type: UTType("org.webmproject.webp") ?? .image),
        DefaultAppFormat(id: "public.avif", title: "AVIF", type: UTType("public.avif") ?? .image)
    ]

    /// 所有 ImageIO 能读取的图片格式。
    static let allFormats: [DefaultAppFormat] = makeAllFormats()

    static var otherFormats: [DefaultAppFormat] {
        let featuredIDs = Set(featuredFormats.map(\.id))
        return allFormats.filter { !featuredIDs.contains($0.id) }
    }

    @Published private(set) var isDefault: [String: Bool] = [:]
    @Published private(set) var busyFormats: Set<String> = []
    @Published private(set) var isApplyingAll = false
    @Published var errorMessage: String?

    private let previousPrefix = "KanTu.defaultPrevious."

    private var appURL: URL {
        Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL
    }

    var allAreDefault: Bool {
        !Self.allFormats.isEmpty && Self.allFormats.allSatisfy { isDefault[$0.id] == true }
    }

    func refresh() {
        var result: [String: Bool] = [:]
        for format in Self.allFormats {
            let current = NSWorkspace.shared.urlForApplication(toOpen: format.type)
            result[format.id] = current.map { sameApp($0) } ?? false
        }
        isDefault = result
    }

    func setDefault(_ enabled: Bool, for format: DefaultAppFormat) {
        guard !isApplyingAll, !busyFormats.contains(format.id) else { return }
        errorMessage = nil
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.busyFormats.insert(format.id)
            _ = await self.apply(enabled, to: format)
            self.busyFormats.remove(format.id)
            self.refresh()
        }
    }

    /// 一键将所有支持的格式设为/取消为默认打开应用。
    func setAll(_ enabled: Bool) {
        guard !isApplyingAll, busyFormats.isEmpty else { return }
        isApplyingAll = true
        errorMessage = nil

        Task { @MainActor [weak self] in
            guard let self else { return }
            var failures = 0
            for format in Self.allFormats {
                let alreadyDefault = self.isDefault[format.id] ?? false
                if alreadyDefault == enabled { continue }

                self.busyFormats.insert(format.id)
                let success = await self.apply(enabled, to: format)
                self.busyFormats.remove(format.id)
                if !success { failures += 1 }
            }
            self.refresh()
            self.isApplyingAll = false
            if failures > 0 {
                self.errorMessage = "有 \(failures) 个格式未能设置，可能被系统或其他应用占用。"
            }
        }
    }

    func clearError() {
        errorMessage = nil
    }

    @discardableResult
    private func apply(_ enabled: Bool, to format: DefaultAppFormat) async -> Bool {
        let targetURL: URL
        if enabled {
            rememberPreviousDefault(for: format)
            targetURL = appURL
        } else {
            guard let fallback = fallbackApplication(for: format) else {
                errorMessage = "没有找到可以恢复的默认图片应用，请在 Finder 中手动设置。"
                return false
            }
            targetURL = fallback
        }

        return await withCheckedContinuation { continuation in
            NSWorkspace.shared.setDefaultApplication(at: targetURL, toOpen: format.type) { [weak self] error in
                Task { @MainActor [weak self] in
                    guard let self else {
                        continuation.resume(returning: false)
                        return
                    }
                    if let error {
                        self.errorMessage = "无法设置 \(format.title) 的默认应用：\(error.localizedDescription)"
                    } else if !enabled {
                        UserDefaults.standard.removeObject(forKey: self.previousKey(for: format))
                    }
                    continuation.resume(returning: error == nil)
                }
            }
        }
    }

    private func rememberPreviousDefault(for format: DefaultAppFormat) {
        guard
            let current = NSWorkspace.shared.urlForApplication(toOpen: format.type),
            !sameApp(current)
        else { return }
        UserDefaults.standard.set(current.path, forKey: previousKey(for: format))
    }

    private func fallbackApplication(for format: DefaultAppFormat) -> URL? {
        let candidates = NSWorkspace.shared.urlsForApplications(toOpen: format.type)
            .filter { !sameApp($0) }

        if let previousPath = UserDefaults.standard.string(forKey: previousKey(for: format)) {
            let previous = URL(fileURLWithPath: previousPath)
            if candidates.contains(where: { sameApp($0, previous) }) {
                return previous
            }
        }

        if let preview = candidates.first(where: {
            $0.resolvingSymlinksInPath().lastPathComponent == "Preview.app"
        }) {
            return preview
        }

        return candidates.first
    }

    private func sameApp(_ lhs: URL, _ rhs: URL? = nil) -> Bool {
        let target = rhs ?? appURL
        return lhs.resolvingSymlinksInPath().standardizedFileURL
            == target.resolvingSymlinksInPath().standardizedFileURL
    }

    private func previousKey(for format: DefaultAppFormat) -> String {
        previousPrefix + format.id
    }

    private static func makeAllFormats() -> [DefaultAppFormat] {
        let knownTitles: [String: String] = [
            "public.jpeg": "JPEG",
            "public.png": "PNG / APNG",
            "public.heic": "HEIC",
            "com.compuserve.gif": "GIF",
            "public.tiff": "TIFF",
            "org.webmproject.webp": "WebP",
            "public.avif": "AVIF",
            "com.microsoft.bmp": "BMP",
            "com.microsoft.ico": "ICO",
            "public.jpeg-2000": "JPEG 2000",
            "com.adobe.photoshop-image": "Photoshop",
            "com.truevision.tga-image": "TGA",
            "public.pbm": "PBM",
            "public.pgm": "PGM",
            "public.ppm": "PPM"
        ]

        var seen = Set<String>()
        var result: [DefaultAppFormat] = []

        for identifier in (CGImageSourceCopyTypeIdentifiers() as? [String] ?? []) {
            guard
                let type = UTType(identifier),
                type.conforms(to: .image),
                type.identifier != UTType.image.identifier,
                seen.insert(type.identifier).inserted
            else { continue }

            let title: String
            if let known = knownTitles[type.identifier] {
                title = known
            } else {
                let description = type.localizedDescription ?? type.identifier
                if let ext = type.preferredFilenameExtension {
                    title = "\(description) (.\(ext))"
                } else {
                    title = description
                }
            }
            result.append(DefaultAppFormat(id: type.identifier, title: title, type: type))
        }

        // 即使 ImageIO 列表里没有，也保留常用格式。
        for format in featuredFormats where seen.insert(format.id).inserted {
            result.append(format)
        }

        let featuredIDs = Set(featuredFormats.map(\.id))
        result.sort {
            let lf = featuredIDs.contains($0.id)
            let rf = featuredIDs.contains($1.id)
            if lf != rf { return lf }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
        return result
    }
}
