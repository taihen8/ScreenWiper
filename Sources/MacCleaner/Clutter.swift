import Foundation

// MARK: - Скриншоты, установщики, старые выгрузки

enum ClutterScanner {
    static let screenshotPrefixes = ["снимок экрана", "запись экрана", "знімок екрана", "запис екрана",
                                     "скриншот", "screenshot", "screen shot", "screen recording", "cleanshot",
                                     "bildschirmfoto", "bildschirmaufnahme", "captura de pantalla", "grabación de pantalla"]
    static let installerExt: Set<String> = ["dmg", "pkg", "mpkg", "iso", "xip"]
    static let exportExt: Set<String> = ["csv", "tsv", "xlsx", "xls", "numbers", "json", "xml", "pdf",
                                         "docx", "doc", "zip", "rar", "7z", "tar", "gz", "tgz", "sql", "txt"]
    static let exportKeywords = ["export", "report", "выгрузк", "отчет", "отчёт", "звіт", "вивантаж", "statistics", "stats"]

    static func scan() -> [CleanItem] {
        var out: [CleanItem] = []
        var seen = Set<String>()
        let installed = AppScanner.installedApps().map { norm($0.name) }.filter { $0.count >= 3 }

        // 1. Скриншоты и записи экрана
        ScanProgress.report(L("Скриншоты и записи экрана"))
        for f in files(in: screenshotDirs(), depth: 1) where isScreenshot(f) {
            guard seen.insert(f.path).inserted else { continue }
            let days = age(f)
            out.append(CleanItem(
                url: f, title: f.lastPathComponent, size: FS.size(of: f),
                category: L("Скриншоты и записи экрана"),
                effect: L("Снимок от {0} ({1} дн. назад). Если нужен — сохрани отдельно, иначе можно удалять.", dateString(f), days),
                risk: days > 14 ? .safe : .caution, selected: days > 14, recovery: .gone))
        }

        let dl = [FS.home.appendingPathComponent("Downloads"), FS.home.appendingPathComponent("Desktop")]

        // 2. Установщики
        ScanProgress.report(L("Установщики (.dmg / .pkg / .iso)"))
        for f in files(in: dl, depth: 1) where installerExt.contains(f.pathExtension.lowercased()) {
            guard seen.insert(f.path).inserted else { continue }
            let stem = norm(f.deletingPathExtension().lastPathComponent)
            let match = installed.first { stem.contains($0) }
            let days = age(f)
            let effect: String
            let risk: Risk
            let selected: Bool
            if let match {
                effect = L("Похоже, приложение уже установлено ({0}). Установщик больше не нужен, его всегда можно скачать заново.", match)
                risk = .safe; selected = true
            } else {
                effect = L("Установщик ({0} дн.). Соответствующее приложение не найдено в /Applications — проверь, не нужен ли он.", days)
                risk = .caution; selected = days > 14
            }
            out.append(CleanItem(url: f, title: f.lastPathComponent, size: FS.size(of: f),
                                 category: L("Установщики (.dmg / .pkg / .iso)"),
                                 effect: effect, risk: risk, selected: selected, recovery: .redownload))
        }

        // 3. Старые выгрузки и документы
        for f in files(in: dl, depth: 1) where exportExt.contains(f.pathExtension.lowercased()) {
            guard !seen.contains(f.path) else { continue }
            let name = f.lastPathComponent.lowercased()
            let keyword = exportKeywords.contains { name.contains($0) }
            let days = age(f)
            guard days > 30 || (keyword && days > 7) else { continue }
            seen.insert(f.path)
            out.append(CleanItem(
                url: f, title: f.lastPathComponent, size: FS.size(of: f),
                category: L("Старые выгрузки и документы"),
                effect: L("{0} от {1} ({2} дн.). Убедись, что нужная копия есть в облаке или в рабочей системе.", keyword ? L("Выгрузка/отчёт") : L("Файл"), dateString(f), days),
                risk: .review, selected: days > 90, recovery: .gone))
        }
        return out
    }

    // MARK: helpers

    static func screenshotDirs() -> [URL] {
        var dirs: [URL] = []
        if let loc = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") {
            dirs.append(URL(fileURLWithPath: (loc as NSString).expandingTildeInPath))
        }
        dirs += ["Desktop", "Downloads", "Pictures/Screenshots", "Documents"].map { FS.home.appendingPathComponent($0) }
        var seen = Set<String>()
        return dirs.filter { seen.insert($0.standardizedFileURL.path).inserted }
    }

    /// Файлы в папках (без скрытых и без содержимого пакетов), на глубину depth.
    static func files(in dirs: [URL], depth: Int) -> [URL] {
        var out: [URL] = []
        func walk(_ dir: URL, _ d: Int) {
            for u in FS.children(dir) where !u.lastPathComponent.hasPrefix(".") {
                let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                if v?.isDirectory == true {
                    if v?.isPackage != true, d < depth { walk(u, d + 1) }
                } else {
                    out.append(u)
                }
            }
        }
        for d in dirs { walk(d, 0) }
        return out
    }

    static func isScreenshot(_ u: URL) -> Bool {
        let n = u.lastPathComponent.lowercased()
        if screenshotPrefixes.contains(where: { n.hasPrefix($0) }) { return true }
        // macOS помечает свои скриншоты атрибутом Spotlight
        return getxattr(u.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) >= 0
    }

    static func age(_ u: URL) -> Int {
        let v = try? u.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        let d = [v?.creationDate, v?.contentModificationDate].compactMap { $0 }.max() ?? Date()
        return max(0, Int(Date().timeIntervalSince(d) / 86_400))
    }

    static let df: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd.MM.yyyy"
        return f
    }()

    static func dateString(_ u: URL) -> String {
        FS.modified(u).map { df.string(from: $0) } ?? "?"
    }

    static func norm(_ s: String) -> String {
        String(s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }
}
