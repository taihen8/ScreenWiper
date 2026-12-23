import Foundation

enum Risk: String {
    case safe = "Безопасно"
    case caution = "Осторожно"
    case review = "Проверь вручную"
}

struct CleanItem: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let title: String
    let size: Int64
    let category: String
    let effect: String
    let risk: Risk
    var selected: Bool
    /// Что будет, если удалить. По умолчанию — самое осторожное: «не вернуть».
    var recovery: Recovery = .gone
    /// Файл может делить данные на диске с другим (клон APFS): удаление может не освободить место.
    var mayShareSpace = false
    /// Мелкие спутники (например, ссылка на удаляемую версию): уходят в Корзину вместе с пунктом.
    var companions: [URL] = []
}

extension Array where Element == CleanItem {
    var totalSize: Int64 { reduce(0) { $0 + $1.size } }
    /// Место, которое точно освободится: без клонов APFS.
    var reliableSize: Int64 { reduce(0) { $0 + ($1.mayShareSpace ? 0 : $1.size) } }
    /// Размер для показа: «до 1,2 ГБ», если среди файлов есть клоны.
    var sizeText: String {
        contains(where: \.mayShareSpace) ? L("до {0}", formatBytes(totalSize)) : formatBytes(totalSize)
    }
}

func formatBytes(_ b: Int64) -> String {
    b.formatted(.byteCount(style: .file, spellsOutZero: false).locale(appLocale))
}

enum FS {
    static let fm = FileManager.default
    static var home: URL { fm.homeDirectoryForCurrentUser }

    static func lib(_ p: String) -> URL {
        home.appendingPathComponent("Library").appendingPathComponent(p)
    }

    static func children(_ url: URL) -> [URL] {
        (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [])) ?? []
    }

    static func exists(_ url: URL) -> Bool { fm.fileExists(atPath: url.path) }

    static func isDir(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    static func modified(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    /// Реальный размер на диске (allocated), рекурсивно.
    static func size(of url: URL) -> Int64 {
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return 0 }
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        if !isDirectory.boolValue {
            return Int64((try? url.resourceValues(forKeys: Set(keys)).totalFileAllocatedSize) ?? 0)
        }
        var total: Int64 = 0
        guard let en = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: [],
                                     errorHandler: { _, _ in true }) else { return 0 }
        var n = 0
        for case let f as URL in en {
            n += 1
            if n % 2000 == 0 && ScanProgress.isCancelled { break }
            if let v = try? f.resourceValues(forKeys: Set(keys)), v.isRegularFile == true {
                total += Int64(v.totalFileAllocatedSize ?? 0)
            }
        }
        return total
    }

    static func prettyPath(_ url: URL) -> String {
        url.path.replacingOccurrences(of: home.path, with: "~")
    }
}
