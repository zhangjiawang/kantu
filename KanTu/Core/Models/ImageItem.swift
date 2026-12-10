import Foundation

struct ImageItem: Identifiable, Hashable {
    let url: URL
    let fileSize: Int64
    let modifiedDate: Date?

    var id: String { url.standardizedFileURL.path }
    var name: String { url.lastPathComponent }
    var fileExtension: String { url.pathExtension.uppercased() }
    var fileSizeText: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    init(url: URL) {
        self.url = url
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        self.fileSize = Int64(values?.fileSize ?? 0)
        self.modifiedDate = values?.contentModificationDate
    }

    /// 供目录枚举复用已经读取到的资源值，避免重复 stat。
    init(url: URL, fileSize: Int64, modifiedDate: Date?) {
        self.url = url
        self.fileSize = fileSize
        self.modifiedDate = modifiedDate
    }

    static func == (lhs: ImageItem, rhs: ImageItem) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

enum ViewerMode: String, CaseIterable, Identifiable {
    case browse
    case grid
    case compare

    var id: String { rawValue }
    var title: String {
        switch self {
        case .browse: return "浏览"
        case .grid: return "网格"
        case .compare: return "比较"
        }
    }
    var symbol: String {
        switch self {
        case .browse: return "photo"
        case .grid: return "square.grid.2x2"
        case .compare: return "rectangle.split.2x1"
        }
    }
}

enum CompareSide: String, Identifiable {
    case left
    case right

    var id: String { rawValue }
}

enum CompareLayout: String, CaseIterable, Identifiable {
    case sideBySide
    case split

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sideBySide: return "左右并排"
        case .split: return "卷帘叠放"
        }
    }
}

enum ImageSortOrder: String, CaseIterable, Identifiable {
    case name
    case fileSize
    case modified

    var id: String { rawValue }
    var title: String {
        switch self {
        case .name: return "名称"
        case .fileSize: return "文件大小"
        case .modified: return "修改时间"
        }
    }
}
