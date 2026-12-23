import Foundation
import AppKit

// MARK: - Мусор: кэши, логи, dev-кэши, temp, хвосты удалённых приложений

enum JunkScanner {
    static let browserMarkers = ["com.google.chrome", "google", "firefox", "mozilla", "com.apple.safari",
                                 "brave", "opera", "com.microsoft.edgemac", "company.thebrowser",
                                 "vivaldi", "yandex"]

    static func scan() -> [CleanItem] {
        var out: [CleanItem] = []

        func add(_ url: URL, _ title: String, _ category: String, _ effect: String,
                 _ risk: Risk, _ selected: Bool, min: Int64 = 1_000_000, _ recovery: Recovery = .rebuilds) {
            guard !ScanProgress.isCancelled, FS.exists(url) else { return }
            ScanProgress.report(folder: url)
            let s = FS.size(of: url)
            guard s >= min else { return }
            out.append(CleanItem(url: url, title: title, size: s, category: category,
                                 effect: effect, risk: risk, selected: selected, recovery: recovery))
        }

        // 1. Кэши приложений и браузеров (мессенджеры — в своём разделе)
        let messengerCaches = Messengers.cacheFolderNames
        for dir in FS.children(FS.lib("Caches")) where !messengerCaches.contains(dir.lastPathComponent.lowercased()) {
            let name = dir.lastPathComponent
            let lower = name.lowercased()
            if browserMarkers.contains(where: { lower.contains($0) }) {
                add(dir, name, L("Кэши браузеров"),
                    L("Сайты при первом открытии загрузятся чуть дольше. Логины, cookies и история НЕ удаляются."),
                    .safe, true)
            } else if lower.hasPrefix("com.apple.") {
                add(dir, name, L("Системные кэши Apple"),
                    L("macOS пересоздаст кэш. Часть папок защищена системой — их удаление может не пройти."),
                    .caution, false)
            } else {
                add(dir, name, L("Кэши приложений"),
                    L("Приложение пересоздаст кэш. Первый запуск может быть медленнее, данные не теряются."),
                    .safe, true)
            }
        }

        // 2. Логи
        for dir in FS.children(FS.lib("Logs")) {
            add(dir, dir.lastPathComponent, L("Логи"),
                L("Старые журналы работы приложений. Нужны только для разбора сбоев."),
                .safe, true, min: 100_000, .rebuilds)
        }

        // 3. Разработка
        let h = FS.home
        add(h.appendingPathComponent("Library/Developer/Xcode/DerivedData"), "Xcode DerivedData", L("Разработка"),
            L("Промежуточные файлы сборки. Следующая сборка проектов в Xcode будет дольше."), .safe, true)
        add(h.appendingPathComponent("Library/Developer/Xcode/iOS DeviceSupport"), "iOS DeviceSupport", L("Разработка"),
            L("Символы отладки iPhone. Скачаются заново при подключении устройства."), .safe, true, .redownload)
        add(h.appendingPathComponent("Library/Developer/CoreSimulator/Caches"), L("Кэш симуляторов"), L("Разработка"),
            L("Кэш iOS-симуляторов, пересоздаётся автоматически."), .safe, true)
        add(h.appendingPathComponent("Library/Developer/Xcode/Archives"), "Xcode Archives", L("Разработка"),
            L("Архивы сборок для App Store. Без них не получится разобрать старые крэш-репорты."), .review, false, .gone)
        add(h.appendingPathComponent(".npm/_cacache"), "npm cache", L("Разработка"),
            L("Кэш npm. Пакеты скачаются заново при следующей установке."), .safe, true, .redownload)
        add(h.appendingPathComponent(".gradle/caches"), "Gradle caches", L("Разработка"),
            L("Кэш Gradle. Зависимости скачаются заново при сборке."), .safe, true, .redownload)
        add(FS.lib("pnpm/store"), "pnpm store", L("Разработка"),
            L("Общее хранилище пакетов pnpm. Пакеты скачаются заново при следующей установке."), .safe, true, .redownload)
        add(h.appendingPathComponent(".yarn/berry/cache"), "Yarn cache", L("Разработка"),
            L("Кэш Yarn. Пакеты скачаются заново при следующей установке."), .safe, true, .redownload)

        // 3а. ИИ: локальные модели — большие, но скачивать их долго, поэтому ничего не отмечено
        let ai = L("ИИ-модели и редакторы кода")
        let modelEffect = L("Скачанные локальные модели ИИ. Если ими пользуешься, придётся скачать заново — это может занять часы.")
        add(h.appendingPathComponent(".ollama/models"), L("Модели Ollama"), ai, modelEffect, .review, false, .redownload)
        add(h.appendingPathComponent(".lmstudio/models"), L("Модели LM Studio"), ai, modelEffect, .review, false, .redownload)
        add(h.appendingPathComponent(".cache/lm-studio/models"), L("Модели LM Studio"), ai, modelEffect, .review, false, .redownload)
        add(h.appendingPathComponent(".cache/huggingface"), L("Кэш Hugging Face"), ai, modelEffect, .review, false, .redownload)
        add(FS.lib("Application Support/DiffusionBee"), "DiffusionBee", ai, modelEffect, .review, false, .redownload)

        // 3б. Кэши редакторов кода и ИИ-приложений на Electron
        let editors = ["Code", "Cursor", "Windsurf", "Claude", "ChatGPT", "Notion"]
        let cacheDirs = ["Cache", "CachedData", "Code Cache", "GPUCache", "CachedExtensionVSIXs",
                         "Service Worker/CacheStorage", "DawnCache", "DawnGraphiteCache", "DawnWebGPUCache"]
        let runningNames = Set(NSWorkspace.shared.runningApplications.compactMap { $0.localizedName?.lowercased() })
        for app in editors {
            let base = FS.lib("Application Support").appendingPathComponent(app)
            guard FS.exists(base) else { continue }
            let display = app == "Code" ? "VS Code" : app
            let running = runningNames.contains(app.lowercased()) || (app == "Code" && runningNames.contains("visual studio code"))
            for c in cacheDirs {
                add(base.appendingPathComponent(c), "\(display) · \(c)", ai,
                    running
                        ? L("Кэш приложения {0}, пересоздаётся сам. Сейчас {0} запущено — закрой его перед очисткой.", display)
                        : L("Кэш приложения {0}, пересоздаётся сам. Настройки, чаты и расширения не затрагиваются.", display),
                    running ? .caution : .safe, !running)
            }
        }

        // 3в. Старые версии, логи и переписки ИИ-агентов
        out += AIAgentScanner.scan()

        for dir in FS.children(h.appendingPathComponent(".cache")) where !["huggingface", "lm-studio"].contains(dir.lastPathComponent) {
            add(dir, "~/.cache/" + dir.lastPathComponent, L("Разработка"),
                L("Кэш CLI-утилиты. Внимание: здесь могут лежать скачанные модели ИИ (huggingface и т.п.) — придётся качать заново."),
                .caution, false, .redownload)
        }

        // 4. Резервные копии iOS — в разделе «Системные данные», по одной на устройство

        // 5. Временные файлы старше 3 дней
        let cutoff = Date().addingTimeInterval(-3 * 86_400)
        for f in FS.children(FS.fm.temporaryDirectory) {
            if let d = FS.modified(f), d < cutoff {
                add(f, f.lastPathComponent, L("Временные файлы"),
                    L("Временные файлы старше 3 дней. Обычно не нужны, но запущенная программа может их использовать."),
                    .caution, false, min: 1_000_000, .gone)
            }
        }

        // 6. Хвосты удалённых приложений (контейнеры без установленного приложения)
        let installed = AppScanner.installedApps().map { $0.bundleID.lowercased() }
        for dir in FS.children(FS.lib("Containers")) {
            let id = dir.lastPathComponent.lowercased()
            if id.hasPrefix("com.apple.") { continue }
            if installed.contains(where: { id == $0 || id.hasPrefix($0 + ".") }) { continue }
            add(dir, dir.lastPathComponent, L("Хвосты удалённых приложений"),
                L("Данные приложения, которого нет в /Applications. Если оно стоит в другом месте или ты его переустановишь — данные пропадут."),
                .review, false, .gone)
        }

        return out
    }
}

// MARK: - Dev purge: node_modules, venv, target, .build, Pods…

enum DevScanner {
    static let skipTop: Set<String> = ["Library", "Applications", "Movies", "Music", "Pictures"]

    static func scan() -> [CleanItem] {
        var out: [CleanItem] = []
        walk(FS.home, depth: 0, out: &out)
        return out
    }

    private static func walk(_ dir: URL, depth: Int, out: inout [CleanItem]) {
        guard depth <= 7 else { return }
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
        let kids = (try? FS.fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: [])) ?? []
        let siblings = Set(kids.map(\.lastPathComponent))
        if ScanProgress.isCancelled { return }
        ScanProgress.report(folder: dir)
        for k in kids {
            guard let v = try? k.resourceValues(forKeys: Set(keys)),
                  v.isDirectory == true, v.isSymbolicLink != true, v.isPackage != true else { continue }
            let n = k.lastPathComponent
            if depth == 0 && skipTop.contains(n) { continue }
            if let restore = artifact(name: n, dir: k, siblings: siblings) {
                let s = FS.size(of: k)
                if s >= 5_000_000 { out.append(make(k, restore: restore, size: s, siblings: siblings)) }
                continue
            }
            if n.hasPrefix(".") { continue }
            walk(k, depth: depth + 1, out: &out)
        }
    }

    /// Возвращает команду восстановления, если папка — артефакт сборки/зависимостей.
    private static func artifact(name: String, dir: URL, siblings: Set<String>) -> String? {
        switch name {
        case "node_modules" where siblings.contains("package.json"): return "npm install"
        case "venv", ".venv", "env":
            return FS.exists(dir.appendingPathComponent("pyvenv.cfg")) ? "python -m venv + pip install -r requirements.txt" : nil
        case "target" where siblings.contains("Cargo.toml"): return "cargo build"
        case ".build" where siblings.contains("Package.swift"): return "swift build"
        case "Pods" where siblings.contains("Podfile"): return "pod install"
        case ".next" where siblings.contains("package.json"): return "npm run build"
        case "dist" where siblings.contains("package.json"),
             "build" where siblings.contains("package.json"): return "npm run build"
        case "build" where siblings.contains("build.gradle") || siblings.contains("build.gradle.kts"): return "gradle build"
        default: return nil
        }
    }

    private static func make(_ dir: URL, restore: String, size: Int64, siblings: Set<String>) -> CleanItem {
        let project = dir.deletingLastPathComponent()
        // «Последняя активность» — самый свежий файл в корне проекта (кроме артефактов)
        let dates = FS.children(project)
            .filter { $0.lastPathComponent != dir.lastPathComponent }
            .compactMap { FS.modified($0) }
        let last = dates.max() ?? Date()
        let days = Int(Date().timeIntervalSince(last) / 86_400)
        return CleanItem(
            url: dir,
            title: "\(project.lastPathComponent)/\(dir.lastPathComponent)",
            size: size,
            category: L("Артефакты проектов"),
            effect: L("Проект не трогали {0} дн. Удалятся зависимости/сборка, код не затрагивается. Восстановить: {1}.", days, restore),
            risk: .safe,
            selected: days > 30,
            recovery: .redownload)
    }
}

// MARK: - Большие и старые файлы

enum LargeFilesScanner {
    static func scan() -> [CleanItem] {
        var out: [CleanItem] = []
        var seen = Set<String>()

        let downloads = FS.home.appendingPathComponent("Downloads")
        let cutoff = Date().addingTimeInterval(-90 * 86_400)
        for f in FS.children(downloads) where !f.lastPathComponent.hasPrefix(".") {
            guard let d = FS.modified(f), d < cutoff else { continue }
            let s = FS.size(of: f)
            guard s > 0 else { continue }
            seen.insert(f.path)
            out.append(CleanItem(url: f, title: f.lastPathComponent, size: s,
                                 category: L("Старые загрузки (90+ дней)"),
                                 effect: L("Файл уйдёт в Корзину. Проверь, что это не единственная копия документа."),
                                 risk: .review, selected: false, recovery: .gone))
        }

        let keys: [URLResourceKey] = [.fileSizeKey, .isRegularFileKey]
        let libPath = FS.home.appendingPathComponent("Library").path
        guard let en = FS.fm.enumerator(at: FS.home, includingPropertiesForKeys: keys,
                                        options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                        errorHandler: { _, _ in true }) else { return out }
        var n = 0
        for case let f as URL in en {
            n += 1
            if n % 500 == 0 {
                if ScanProgress.isCancelled { break }
                ScanProgress.report(folder: f.deletingLastPathComponent())
            }
            if f.path == libPath { en.skipDescendants(); continue }
            guard let v = try? f.resourceValues(forKeys: Set(keys)), v.isRegularFile == true,
                  let size = v.fileSize, size >= 1_000_000_000, !seen.contains(f.path) else { continue }
            out.append(CleanItem(url: f, title: f.lastPathComponent, size: Int64(size),
                                 category: L("Большие файлы (> 1 ГБ)"),
                                 effect: L("Крупный файл ({0}). Удаляй, только если он точно не нужен.", FS.prettyPath(f.deletingLastPathComponent())),
                                 risk: .review, selected: false, recovery: .gone))
        }
        return out
    }
}

// MARK: - Автозагрузка (~/Library/LaunchAgents)

enum StartupScanner {
    static func scan() -> [CleanItem] {
        FS.children(FS.lib("LaunchAgents")).filter { $0.pathExtension == "plist" }.map { u in
            let dict = NSDictionary(contentsOf: u)
            let prog = (dict?["Program"] as? String)
                ?? (dict?["ProgramArguments"] as? [String])?.first
                ?? "?"
            let atLogin = (dict?["RunAtLoad"] as? Bool) ?? false
            let missing = prog != "?" && prog.hasPrefix("/") && !FS.exists(URL(fileURLWithPath: prog))
            let effect = missing
                ? L("Программа {0} не найдена — это хвост удалённого приложения. Удаление безопасно.", prog)
                : L("Запускает {0}{1}. После удаления и перезагрузки служба перестанет стартовать. Само приложение останется; некоторые программы создают агент заново.", prog, atLogin ? L(" при входе в систему") : "")
            return CleanItem(url: u, title: u.deletingPathExtension().lastPathComponent,
                             size: FS.size(of: u),
                             category: missing ? L("Битые агенты автозагрузки") : L("Агенты автозагрузки"),
                             effect: effect, risk: missing ? .safe : .caution, selected: missing,
                             recovery: missing ? .rebuilds : .gone)
        }
    }
}
