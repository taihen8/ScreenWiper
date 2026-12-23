import Foundation

// MARK: - Жёсткая защита: что ScreenWiper не отправит в Корзину никогда, из любого раздела
//
// Это последний рубеж поверх пометок риска и пользовательских исключений.
// Проверка стоит и в сканировании (такие пункты не показываются), и в Trash.move (на случай ошибки в сканере).

enum Guard {
    /// Пути, которые нельзя удалить целиком (но их содержимое — можно, например отдельный кэш в ~/Library/Caches).
    static func protectedRoots(home: String) -> [String] {
        ["/", "/Applications", "/Library", "/System", "/Users", "/Volumes", "/private", "/usr", "/bin", "/sbin",
         "/opt", "/cores", "/etc", "/var", "/tmp",
         home,
         home + "/Applications", home + "/Desktop", home + "/Documents", home + "/Downloads",
         home + "/Movies", home + "/Music", home + "/Pictures", home + "/Public", home + "/Sites",
         home + "/Library", home + "/Library/Application Support", home + "/Library/Caches",
         home + "/Library/Containers", home + "/Library/Group Containers", home + "/Library/Logs",
         home + "/Library/Preferences", home + "/Library/LaunchAgents", home + "/Library/Developer",
         home + "/Library/Mobile Documents", home + "/.Trash", home + "/.cache", home + "/.config", home + "/.local",
         home + "/.local/share", home + "/.claude", home + "/.claude/projects", home + "/.codex", home + "/.codex/sessions",
         home + "/.cursor"]
    }

    /// Облачные папки: удаление отсюда удаляет файл и в облаке.
    static func cloudTrees(home: String) -> [String] {
        [home + "/Library/CloudStorage", home + "/Dropbox", home + "/Google Drive", home + "/My Drive",
         home + "/Box", home + "/Box Sync", home + "/pCloud Drive", home + "/Yandex.Disk.localized",
         home + "/Yandex.Disk"]
    }

    /// Папки, внутри которых ScreenWiper не трогает вообще ничего.
    static func protectedTrees(home: String) -> [String] {
        [
            // система
            "/System", "/usr", "/bin", "/sbin", "/Library/Printers", "/Library/Extensions",
            "/Library/Keychains", "/Library/Apple",
            // личные данные и ключи
            home + "/Library/Keychains", home + "/Library/Mail", home + "/Library/Messages",
            home + "/Library/Printers", home + "/Library/Photos", home + "/Library/Calendars",
            home + "/Library/Contacts", home + "/Library/Notes", home + "/Library/Accounts",
            home + "/Music/Music", home + "/Music/iTunes", home + "/Music/GarageBand",
            home + "/Music/Logic", home + "/Music/Audio Music Apps",
            // настройки, ключи и память ИИ-агентов
            home + "/.claude.json", home + "/.claude/settings.json", home + "/.claude/settings.local.json",
            home + "/.claude/.credentials.json", home + "/.claude/CLAUDE.md", home + "/.claude/memory",
            home + "/.codex/auth.json", home + "/.codex/config.toml", home + "/.codex/AGENTS.md", home + "/.codex/memories",
            home + "/.ssh", home + "/.gnupg", home + "/.aws", home + "/.kube",
        ]
    }

    /// Имена папок в домашней папке, которые создают облачные клиенты (OneDrive - Company, Proton Drive - name…).
    static let cloudPrefixes = ["onedrive", "proton drive", "protondrive", "dropbox", "google drive", "icloud drive", "mega", "sync"]

    /// Пакеты-библиотеки, которые нельзя трогать ни целиком, ни изнутри.
    static let libraryExtensions: Set<String> = ["photoslibrary", "musiclibrary", "tvlibrary", "aplibrary",
                                                  "migratedphotolibrary", "photolibrary", "fcpbundle", "logicx", "band"]

    /// Возвращает причину, по которой путь трогать нельзя, или nil, если можно.
    /// Чистая функция: принимает уже нормализованный путь — её проверяют тесты.
    static func reason(for rawPath: String, home: String) -> String? {
        let path = normalize(rawPath)
        let home = normalize(home)
        if path.isEmpty || !path.hasPrefix("/") { return L("Непонятный путь") }

        if protectedRoots(home: home).contains(path) {
            return L("Это системная или личная папка целиком")
        }
        let cloud = L("Облачная папка: удаление отсюда удалит файл и в облаке")
        for tree in cloudTrees(home: home) where path == tree || path.hasPrefix(tree + "/") {
            return cloud
        }
        for tree in protectedTrees(home: home) where path == tree || path.hasPrefix(tree + "/") {
            return L("Защищённая папка: системные или личные данные")
        }

        // Папка проекта Claude Code целиком (внутри может быть память) и сама память. Отдельные переписки — можно.
        let projects = home + "/.claude/projects/"
        if path.hasPrefix(projects) {
            let parts = path.dropFirst(projects.count).split(separator: "/")
            if parts.count == 1 || parts.contains("memory") { return L("Защищённая папка: системные или личные данные") }
        }

        // Облачные клиенты прямо в домашней папке: ~/OneDrive - Company, ~/Proton Drive - name…
        if path.hasPrefix(home + "/") {
            let rel = String(path.dropFirst(home.count + 1))
            let top = (rel.split(separator: "/").first.map(String.init) ?? "").lowercased()
            if cloudPrefixes.contains(where: { top == $0 || top.hasPrefix($0 + " ") || top.hasPrefix($0 + "-") }) {
                return cloud
            }
        }

        // Медиатеки Фото, Музыки и проекты Final Cut / Logic — целиком и изнутри
        for comp in path.split(separator: "/") {
            let ext = (String(comp) as NSString).pathExtension.lowercased()
            if libraryExtensions.contains(ext) { return L("Медиатека или проект: внутри неё ничего не трогаем") }
        }

        // Драйверы принтеров и сканеров
        if path.lowercased().contains("/printers/") || path.lowercased().hasSuffix("/printers") {
            return L("Драйверы принтеров и сканеров")
        }
        return nil
    }

    /// Можно ли трогать файл: учитывает и сам путь, и путь после раскрытия символических ссылок.
    static func reason(for url: URL) -> String? {
        let home = FS.home.path
        if let r = reason(for: url.standardizedFileURL.path, home: home) { return r }
        // Ссылка в разрешённом месте может вести в защищённое. Удаление ссылки безопасно, но
        // разрешаем только если сама ссылка — объект удаления, а не путь через неё.
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath()
        let real = parent.appendingPathComponent(url.lastPathComponent).standardizedFileURL.path
        return reason(for: real, home: home)
    }

    static func isProtected(_ url: URL) -> Bool { reason(for: url) != nil }

    /// Убирает лишние «/» на конце и «/private» у /var и /tmp, чтобы сравнение было честным.
    static func normalize(_ p: String) -> String {
        var s = (p as NSString).standardizingPath
        while s.count > 1 && s.hasSuffix("/") { s.removeLast() }
        return s
    }
}

// MARK: - Что будет, если удалить

enum Recovery: String {
    /// Пересоздастся само: кэши, логи, промежуточные файлы.
    case rebuilds
    /// Можно скачать или собрать снова: пакеты, модели, установщики, медиа из облака.
    case redownload
    /// Удаляется лишняя копия, другая остаётся на месте.
    case copyKept
    /// После очистки Корзины не вернуть.
    case gone

    var title: String {
        switch self {
        case .rebuilds: return L("Ничего не теряется")
        case .redownload: return L("Можно скачать снова")
        case .copyKept: return L("Копия останется")
        case .gone: return L("Не вернуть")
        }
    }

    var hint: String {
        switch self {
        case .rebuilds: return L("Кэш, журнал или ненужный хвост. Если понадобится, приложение или macOS создаст это заново.")
        case .redownload: return L("Обычно скачивается или собирается заново, но на это уйдёт время и трафик.")
        case .copyKept: return L("Удаляется только лишняя копия. Такой же файл остаётся в другом месте.")
        case .gone: return L("Это уникальные данные. Пока Корзина не очищена, их можно вернуть в «Истории», потом — нет.")
        }
    }
}

// MARK: - Прогресс и отмена сканирования
//
// Сканеры работают синхронно на фоновом потоке. ScanModel кладёт в словарь потока объект прогресса,
// а сканеры через ScanProgress.report / ScanProgress.isCancelled сообщают, что сейчас смотрят, и узнают об отмене.

final class ScanProgress {
    private static let key = "ScreenWiper.scanProgress"
    private let lock = NSLock()
    private var _cancelled = false
    private var lastReport = Date.distantPast
    private let onReport: (String) -> Void

    init(onReport: @escaping (String) -> Void) { self.onReport = onReport }

    var cancelled: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _cancelled }
        set { lock.lock(); _cancelled = newValue; lock.unlock() }
    }

    /// Запускает работу с этим объектом прогресса на текущем потоке.
    func run<T>(_ work: () -> T) -> T {
        Thread.current.threadDictionary[Self.key] = self
        defer { Thread.current.threadDictionary.removeObject(forKey: Self.key) }
        return work()
    }

    /// Сообщить о прогрессе напрямую (для работы на нескольких потоках, где словарь потока не виден).
    func report(_ text: String) { onReport(text) }

    static var current: ScanProgress? { Thread.current.threadDictionary[key] as? ScanProgress }

    /// Пользователь нажал «Отменить».
    static var isCancelled: Bool { current?.cancelled ?? false }

    /// Что сейчас сканируется. Обновляет экран не чаще 10 раз в секунду.
    static func report(_ text: String) {
        guard let p = current else { return }
        let now = Date()
        guard now.timeIntervalSince(p.lastReport) > 0.1 else { return }
        p.lastReport = now
        p.onReport(text)
    }

    /// Папка, которую сейчас смотрим, в коротком виде.
    static func report(folder url: URL) { report(FS.prettyPath(url)) }
}
