import SwiftUI
import AppKit
import Darwin

// MARK: - Следы ИИ-агентов: старые версии CLI, отладочные логи, старые переписки Claude Code, Codex и Cursor
//
// Настройки, ключи и память агентов сюда не попадают: их закрывает Guard (Safety.swift).

enum AIAgentScanner {
    static let sessionAgeDays = 30
    static let minSession: Int64 = 5_000_000

    /// CLI, который хранит рядом несколько своих версий.
    struct Tool {
        let name: String
        let releases: URL
        /// Ссылки, которые ведут на используемую версию.
        let links: [URL]
    }

    static func tools(home h: URL) -> [Tool] {
        func bins(_ name: String) -> [URL] {
            [h.appendingPathComponent(".local/bin/" + name),
             URL(fileURLWithPath: "/opt/homebrew/bin/" + name),
             URL(fileURLWithPath: "/usr/local/bin/" + name)]
        }
        let codex = h.appendingPathComponent(".codex/packages/standalone")
        return [
            Tool(name: "Claude Code", releases: h.appendingPathComponent(".local/share/claude/versions"), links: bins("claude")),
            Tool(name: "Codex", releases: codex.appendingPathComponent("releases"),
                 links: [codex.appendingPathComponent("current")] + bins("codex")),
            Tool(name: "Cursor Agent", releases: h.appendingPathComponent(".local/share/cursor-agent/versions"),
                 links: bins("cursor-agent") + bins("agent")),
        ]
    }

    /// Какие версии точно заменены новыми: не используются и старше используемой.
    /// Если понять, какая версия рабочая, не удалось — пустой список. Чистая функция, её проверяют тесты.
    static func superseded(_ entries: [(path: String, modified: Date)], live: [String]) -> [String] {
        func isLive(_ p: String) -> Bool { live.contains { $0 == p || $0.hasPrefix(p + "/") } }
        guard let newestLive = entries.filter({ isLive($0.path) }).map(\.modified).max() else { return [] }
        return entries.filter { !isLive($0.path) && $0.modified < newestLive }.map(\.path)
    }

    /// Установленные версии целиком. Claude Code хранит новые в versions/bundles/<версия>/claude.app,
    /// а в versions/<версия> лежит ссылка внутрь: такая ссылка — не версия, а спутник своей папки.
    static func installed(in releases: URL) -> (units: [URL], links: [String: [URL]]) {
        let root = releases.resolvingSymlinksInPath()
        let bundles = root.appendingPathComponent("bundles")
        func visible(_ dir: URL) -> [URL] { FS.children(dir).filter { !$0.lastPathComponent.hasPrefix(".") } }
        func isLink(_ u: URL) -> Bool { (try? u.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true }

        let top = visible(root).filter { $0.lastPathComponent != "bundles" }
        let units = (top + visible(bundles)).filter { !isLink($0) }
            .map { $0.resolvingSymlinksInPath() }   // тот же вид пути, что у рабочей версии и ссылок
        var links: [String: [URL]] = [:]
        for l in top where isLink(l) {
            let target = l.resolvingSymlinksInPath().path
            if let u = units.first(where: { target == $0.path || target.hasPrefix($0.path + "/") }) {
                links[u.path, default: []].append(l)
            }
        }
        return (units, links)
    }

    /// Папка месяца Codex (2026/10) достаточно старая: закончилась хотя бы один полный месяц назад.
    static func isOldMonth(year: Int, month: Int, nowYear: Int, nowMonth: Int) -> Bool {
        (nowYear * 12 + nowMonth) - (year * 12 + month) >= 2
    }

    /// Пути исполняемых файлов всех видимых процессов: запущенную версию не предлагаем.
    static func runningPaths() -> [String] {
        let capacity = Int(proc_listallpids(nil, 0)) + 64
        guard capacity > 64 else { return [] }
        var pids = [pid_t](repeating: 0, count: capacity)
        let n = Int(proc_listallpids(&pids, Int32(capacity * MemoryLayout<pid_t>.size)))
        var out: [String] = []
        var buf = [CChar](repeating: 0, count: 4096)
        for pid in pids.prefix(max(0, min(n, capacity))) where pid > 0 {
            if proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 {
                out.append(URL(fileURLWithPath: String(cString: buf)).resolvingSymlinksInPath().path)
            }
        }
        return out
    }

    static func scan() -> [CleanItem] {
        let h = FS.home
        let category = L("Следы ИИ-агентов")
        var out: [CleanItem] = []

        func add(_ url: URL, _ title: String, _ effect: String, _ risk: Risk, _ selected: Bool,
                 _ recovery: Recovery, min: Int64 = 1_000_000) {
            guard !ScanProgress.isCancelled, FS.exists(url) else { return }
            ScanProgress.report(folder: url)
            let s = FS.size(of: url)
            guard s >= min else { return }
            out.append(CleanItem(url: url, title: title, size: s, category: category, effect: effect,
                                 risk: risk, selected: selected, recovery: recovery))
        }

        let running = runningPaths()

        // 1. Старые версии CLI
        for tool in tools(home: h) {
            let (units, links) = installed(in: tool.releases)
            let entries = units.compactMap { u -> (path: String, modified: Date)? in
                guard let d = FS.modified(u) else { return nil }
                return (u.path, d)
            }
            guard entries.count > 1 else { continue }
            let live = tool.links.filter { FS.exists($0) }.map { $0.resolvingSymlinksInPath().path } + running
            for p in superseded(entries, live: live) {
                let u = URL(fileURLWithPath: p)
                add(u, "\(tool.name) · \(u.lastPathComponent)",
                    L("Старая версия {0}. Сейчас используется более новая, эту ничто не запускает.", tool.name),
                    .safe, true, .redownload)
                if out.last?.url == u { out[out.count - 1].companions = links[p] ?? [] }
            }
        }

        // 2. Отладочные логи
        let claudeOn = running.contains { $0.contains("/claude/versions/") || $0.hasSuffix("/claude") }
        let codexOn = running.contains { $0.contains("/.codex/") || $0.hasSuffix("/codex") }
        for (name, path, on) in [("Claude Code", ".claude/debug", claudeOn), ("Codex", ".codex/log", codexOn)] {
            add(h.appendingPathComponent(path), L("{0} · отладочные логи", name),
                on ? L("Сейчас {0} запущен — закрой его перед очисткой. Это журналы его работы.", name)
                   : L("Журналы работы {0}. Нужны только для разбора сбоев, создаются заново.", name),
                on ? .caution : .safe, !on, .rebuilds)
        }

        // 3. Старые переписки: только показываем, никогда не отмечаем
        let chat = L("Старая переписка с агентом. Продолжить её после удаления не получится.")
        let cutoff = Date().addingTimeInterval(-Double(sessionAgeDays) * 86_400)
        for project in FS.children(h.appendingPathComponent(".claude/projects")) where FS.isDir(project) {
            for f in FS.children(project) where f.pathExtension == "jsonl" {
                guard let d = FS.modified(f), d < cutoff else { continue }
                add(f, "Claude Code · \(projectName(project.lastPathComponent)) · \(RareApps.dateString(d))",
                    chat, .review, false, .gone, min: minSession)
            }
        }
        let now = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: Date())
        for y in FS.children(h.appendingPathComponent(".codex/sessions")) {
            guard let year = Int(y.lastPathComponent) else { continue }
            for m in FS.children(y) {
                guard let month = Int(m.lastPathComponent), (1...12).contains(month),
                      isOldMonth(year: year, month: month, nowYear: now.year ?? 0, nowMonth: now.month ?? 0) else { continue }
                add(m, "Codex · \(y.lastPathComponent)-\(m.lastPathComponent)", chat, .review, false, .gone)
            }
        }
        add(h.appendingPathComponent(".claude/file-history"), L("{0} · история правок файлов", "Claude Code"),
            L("Снимки файлов для команды /rewind. Без них нельзя откатить правки в старых сессиях."),
            .review, false, .gone)

        // 4. Старая копия базы Cursor. Саму базу не предлагаем: в ней чаты и вход в аккаунт.
        if FS.exists(CursorDatabase.main) {
            let on = NSWorkspace.shared.runningApplications.contains { $0.localizedName == "Cursor" }
            add(CursorDatabase.backup, L("Cursor · старая копия базы чатов"),
                L("Запасная копия базы Cursor. Основная база с чатами остаётся на месте.")
                    + (on ? L(" Сейчас Cursor запущен — закрой его перед очисткой.") : ""),
                .caution, false, .gone)
        }
        return out
    }

    /// «-Users-me-code-shop» → «shop»
    static func projectName(_ folder: String) -> String {
        folder.split(separator: "-").last.map(String.init) ?? folder
    }
}

enum CursorDatabase {
    static var main: URL { FS.lib("Application Support/Cursor/User/globalStorage/state.vscdb") }
    static var backup: URL { FS.lib("Application Support/Cursor/User/globalStorage/state.vscdb.backup") }
}

/// Подсказка в «Мусоре»: большую базу Cursor уменьшает сам Cursor, а не чистильщик.
struct CursorDatabaseHint: View {
    @State private var size: Int64 = 0

    var body: some View {
        Group {
            if size >= 1_000_000_000 {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "info.circle").foregroundStyle(Theme.accent)
                    Text(L("База чатов Cursor занимает {0}. ScreenWiper её не трогает. Уменьшить её без потери чатов можно в самом Cursor: ⇧⌘P → GC Agent KV Blobs.", formatBytes(size)))
                        .font(Theme.label(12.5)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.mintSoft))
                .padding(.horizontal, 28)
                .padding(.bottom, 10)
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .onAppear { size = FS.size(of: CursorDatabase.main) }
    }
}
