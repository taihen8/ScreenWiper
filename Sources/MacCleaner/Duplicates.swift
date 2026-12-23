import Foundation
import CryptoKit

// MARK: - Точные дубликаты (побайтно одинаковые файлы)

enum DuplicateScanner {
    static let minSize: Int64 = 1_000_000
    static var roots: [URL] {
        ["Downloads", "Documents", "Desktop"].map { FS.home.appendingPathComponent($0) }
    }

    static func scan() -> [CleanItem] {
        // 1. Все обычные файлы ≥ 1 МБ, уже лежащие на диске (файлы только в iCloud не трогаем — чтение их скачало бы).
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .creationDateKey,
                                         .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey, .isSymbolicLinkKey]
        var bySize: [Int64: [URL]] = [:]
        var seen = Set<String>()
        for root in roots {
            guard let en = FS.fm.enumerator(at: root, includingPropertiesForKeys: Array(keys),
                                            options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                            errorHandler: { _, _ in true }) else { continue }
            var n = 0
            for case let f as URL in en {
                n += 1
                if n % 500 == 0 {
                    if ScanProgress.isCancelled { return [] }
                    ScanProgress.report(folder: f.deletingLastPathComponent())
                }
                guard let v = try? f.resourceValues(forKeys: keys), v.isRegularFile == true,
                      v.isSymbolicLink != true, let size = v.fileSize, Int64(size) >= minSize else { continue }
                if v.isUbiquitousItem == true && v.ubiquitousItemDownloadingStatus != .current { continue }
                if Exclusions.isExcluded(f) { continue }
                let real = f.resolvingSymlinksInPath().path
                guard seen.insert(real).inserted else { continue }
                bySize[Int64(size), default: []].append(f)
            }
        }

        // 2. Одинаковый размер → сравниваем хэш начала файла, потом всего файла.
        var out: [CleanItem] = []
        for (size, files) in bySize where files.count > 1 {
            if ScanProgress.isCancelled { return [] }
            ScanProgress.report(L("Сравниваю содержимое: {0}", files[0].lastPathComponent))
            let byHead = Dictionary(grouping: files) { hash($0, limit: 64 * 1024) ?? UUID().uuidString }
            for (_, sameHead) in byHead where sameHead.count > 1 {
                let byFull = Dictionary(grouping: sameHead) { hash($0, limit: nil) ?? UUID().uuidString }
                for (_, group) in byFull where group.count > 1 {
                    let sorted = group.sorted(by: keepFirst)
                    let original = sorted[0]
                    for copy in sorted.dropFirst() {
                        let shares = (try? copy.resourceValues(forKeys: [.mayShareFileContentKey]).mayShareFileContent) == true
                        out.append(CleanItem(
                            url: copy, title: copy.lastPathComponent, size: size,
                            category: L("Копии: {0}", original.lastPathComponent),
                            effect: L("Побайтно совпадает с {0}. Оригинал остаётся на месте.", FS.prettyPath(original))
                                + (shares ? L(" Копия может делить данные с другим файлом на диске, тогда место почти не освободится.") : ""),
                            risk: .safe, selected: !shares, recovery: .copyKept, mayShareSpace: shares))
                    }
                }
            }
        }
        return out
    }

    /// Какой экземпляр оставить: без «копия»/«(1)» в имени, затем самый старый, затем с коротким путём.
    static func keepFirst(_ a: URL, _ b: URL) -> Bool {
        let ca = looksLikeCopy(a), cb = looksLikeCopy(b)
        if ca != cb { return !ca }
        let da = created(a), db = created(b)
        if da != db { return da < db }
        return a.path.count < b.path.count
    }

    static func looksLikeCopy(_ u: URL) -> Bool {
        let n = u.deletingPathExtension().lastPathComponent.lowercased()
        if n.range(of: #"\(\d+\)$"#, options: .regularExpression) != nil { return true }
        return ["copy", "копия", "копія", "kopie", "copia"].contains { n.contains($0) }
    }

    static func created(_ u: URL) -> Date {
        (try? u.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantFuture
    }

    static func hash(_ u: URL, limit: Int?) -> String? {
        guard let h = try? FileHandle(forReadingFrom: u) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        var read = 0
        while true {
            let chunk = 1 << 20
            let want = limit.map { min(chunk, $0 - read) } ?? chunk
            if want <= 0 { break }
            guard let data = try? h.read(upToCount: want), !data.isEmpty else { break }
            hasher.update(data: data)
            read += data.count
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - iCloud Drive: оставить давно не открытые файлы только в облаке

enum ICloudScanner {
    static let days = 60
    static let minSize: Int64 = 5_000_000

    static func scan() -> [CleanItem] {
        let root = FS.lib("Mobile Documents")
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isPackageKey, .isDirectoryKey, .isUbiquitousItemKey,
                                         .ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsUploadedKey,
                                         .ubiquitousItemHasUnresolvedConflictsKey, .ubiquitousItemIsUploadingKey,
                                         .contentAccessDateKey, .contentModificationDateKey]
        guard let en = FS.fm.enumerator(at: root, includingPropertiesForKeys: Array(keys),
                                        options: [.skipsHiddenFiles], errorHandler: { _, _ in true }) else { return [] }
        var out: [CleanItem] = []
        var n = 0
        for case let f as URL in en {
            n += 1
            if n % 300 == 0 {
                if ScanProgress.isCancelled { break }
                ScanProgress.report(folder: f.deletingLastPathComponent())
            }
            guard let v = try? f.resourceValues(forKeys: keys) else { continue }
            let isPackage = v.isPackage == true
            if v.isDirectory == true && !isPackage { continue }
            if isPackage { en.skipDescendants() }
            guard isPackage || v.isRegularFile == true, v.isUbiquitousItem == true,
                  v.ubiquitousItemDownloadingStatus == .current,
                  v.ubiquitousItemIsUploaded == true, v.ubiquitousItemIsUploading != true,
                  v.ubiquitousItemHasUnresolvedConflicts != true else { continue }
            let last = max(v.contentAccessDate ?? .distantPast, v.contentModificationDate ?? .distantPast)
            guard last < cutoff else { continue }
            let size = FS.size(of: f)
            guard size >= minSize else { continue }
            let ago = Int(Date().timeIntervalSince(last) / 86_400)
            out.append(CleanItem(
                url: f, title: f.lastPathComponent, size: size,
                category: category(for: f, root: root),
                effect: L("Не открывался {0} дн. Файл останется в iCloud и в Finder (со значком облака), а на Mac место освободится.", ago),
                risk: .safe, selected: true, recovery: .redownload))
        }
        return out
    }

    /// iCloud Drive / Рабочий стол / Документы / папки приложений.
    static func category(for f: URL, root: URL) -> String {
        let rel = f.path.replacingOccurrences(of: root.path + "/", with: "")
        let parts = rel.split(separator: "/").map(String.init)
        guard let top = parts.first else { return "iCloud Drive" }
        if top == "com~apple~CloudDocs" {
            if parts.count > 2, parts[1] == "Desktop" { return L("iCloud: Рабочий стол") }
            if parts.count > 2, parts[1] == "Documents" { return L("iCloud: Документы") }
            return "iCloud Drive"
        }
        // iCloud~md~obsidian → obsidian
        let app = top.split(separator: "~").last.map(String.init) ?? top
        return "iCloud: \(app)"
    }
}
