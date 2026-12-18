import SwiftUI
import AppKit
import CoreServices

// MARK: - Редкие приложения: раскладка по папкам и кандидаты на удаление

struct RareApp: Identifiable {
    let id = UUID()
    let url: URL
    let name: String
    let lastUsed: Date?       // nil — ни разу не открывалось
    let reference: Date       // lastUsed или дата установки
    let folder: String        // куда положить: Games, Productivity…
    var selected: Bool

    var days: Int { max(0, Int(Date().timeIntervalSince(reference) / 86_400)) }
    var stale: Bool { days >= RareApps.deleteAfterDays }

    var usedText: String {
        if let lastUsed {
            return L("открывалось {0} · {1} дн. назад", RareApps.dateString(lastUsed), days)
        }
        return L("ни разу не открывалось · установлено {0} дн. назад", days)
    }
}

struct AppMove: Codable {
    let from: String
    let to: String
}

struct AppUndoLog: Codable {
    let moves: [AppMove]
    let createdFolders: [String]
}

enum RareApps {
    static let moveAfterDays = 30
    static let deleteAfterDays = 182

    static let folderOrder = ["Games", "Productivity", "Developer", "Design", "Media", "Social",
                              "Finance", "Education", "Utilities", "Other"]

    static func folder(category: String?) -> String {
        guard let c = category?.lowercased() else { return "Other" }
        if c.contains("games") { return "Games" }
        if c.contains("developer-tools") { return "Developer" }
        if c.contains("graphics-design") || c.contains("photography") { return "Design" }
        if c.contains("productivity") || c.contains("business") { return "Productivity" }
        if c.contains("music") || c.contains("video") || c.contains("entertainment") { return "Media" }
        if c.contains("social-networking") { return "Social" }
        if c.contains("finance") { return "Finance" }
        if c.contains("education") || c.contains("reference") { return "Education" }
        if c.contains("utilities") { return "Utilities" }
        return "Other"
    }

    static func dateString(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = appLocale
        f.dateStyle = .medium
        return f.string(from: d)
    }

    static func md(_ url: URL, _ attr: String) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, attr as CFString) as? Date
    }

    static var roots: [URL] {
        [URL(fileURLWithPath: "/Applications"), FS.home.appendingPathComponent("Applications")]
    }

    /// Приложения, которые не открывались больше месяца. Запущенные и системные не берём.
    static func scan() -> [RareApp] {
        let now = Date()
        let rootPaths = Set(roots.map { $0.standardizedFileURL.path })
        var out: [RareApp] = []
        for app in AppScanner.installedApps() where !Exclusions.isExcluded(app.url) {
            if !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty { continue }
            let used = md(app.url, "kMDItemLastUsedDate")
            let added = md(app.url, "kMDItemDateAdded") ?? FS.modified(app.url) ?? now
            let ref = used ?? added
            let days = Int(now.timeIntervalSince(ref) / 86_400)
            guard days >= moveAfterDays else { continue }

            let category = Bundle(url: app.url)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
            let parent = app.url.deletingLastPathComponent().standardizedFileURL.path
            // Уже лежит в подпапке — значит, его уже разложили (или так задумано). Не двигаем.
            let topLevel = rootPaths.contains(parent)
            out.append(RareApp(url: app.url, name: app.name, lastUsed: used, reference: ref,
                               folder: topLevel ? folder(category: category) : "",
                               selected: topLevel))
        }
        return out.sorted { $0.reference < $1.reference }
    }

    // MARK: перемещение (с запросом пароля администратора, если обычных прав не хватает)

    static func appleScriptString(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    /// Переносит пары from→to. Что не удалось обычным способом — одним заходом через пароль администратора.
    static func move(_ pairs: [(URL, URL)]) -> (done: [AppMove], failed: [String]) {
        var done: [AppMove] = []
        var needAdmin: [(URL, URL)] = []
        for (from, to) in pairs {
            do {
                try FS.fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FS.fm.moveItem(at: from, to: to)
                done.append(AppMove(from: from.path, to: to.path))
            } catch {
                needAdmin.append((from, to))
            }
        }
        guard !needAdmin.isEmpty else { return (done, []) }

        let cmds = needAdmin.map { (from, to) in
            "mkdir -p \" & (quoted form of \(appleScriptString(to.deletingLastPathComponent().path))) & \" && mv -n \" & (quoted form of \(appleScriptString(from.path))) & \" \" & (quoted form of \(appleScriptString(to.path))) & \""
        }
        let src = "do shell script \"" + cmds.joined(separator: " ; ") + "\" with administrator privileges"
        var failed: [String] = []
        let run = {
            var err: NSDictionary?
            _ = NSAppleScript(source: src)?.executeAndReturnError(&err)
        }
        if Thread.isMainThread { run() } else { DispatchQueue.main.sync(execute: run) }
        for (from, to) in needAdmin {
            if FS.exists(to) && !FS.exists(from) {
                done.append(AppMove(from: from.path, to: to.path))
            } else {
                failed.append(from.lastPathComponent)
            }
        }
        return (done, failed)
    }

    static var undoURL: URL { FS.lib("Application Support/ScreenWiper/apps-undo.json") }

    static func loadUndo() -> AppUndoLog? {
        guard let d = try? Data(contentsOf: undoURL) else { return nil }
        return try? JSONDecoder().decode(AppUndoLog.self, from: d)
    }

    static func saveUndo(_ log: AppUndoLog?) {
        guard let log else { try? FS.fm.removeItem(at: undoURL); return }
        try? FS.fm.createDirectory(at: undoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(log) { try? d.write(to: undoURL) }
    }
}

final class RareAppsModel: ObservableObject {
    @Published var apps: [RareApp] = []
    @Published var isBusy = false
    @Published var hasScanned = false
    @Published var status: String?
    @Published var undo: AppUndoLog? = RareApps.loadUndo()

    var movable: [Int] { apps.indices.filter { !apps[$0].folder.isEmpty } }
    var toMove: [RareApp] { apps.filter { !$0.folder.isEmpty && $0.selected } }
    var stale: [RareApp] { apps.filter(\.stale) }

    var folders: [String] {
        let used = Set(apps.filter { !$0.folder.isEmpty }.map(\.folder))
        return RareApps.folderOrder.filter { used.contains($0) }
    }

    func indices(in folder: String) -> [Int] { apps.indices.filter { apps[$0].folder == folder } }

    func scan() {
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let res = RareApps.scan()
            DispatchQueue.main.async {
                self.apps = res
                self.isBusy = false
                self.hasScanned = true
            }
        }
    }

    func sort() {
        let targets = toMove
        guard !targets.isEmpty else { return }
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async {
            var created: [String] = []
            var pairs: [(URL, URL)] = []
            var reserved = Set<String>()
            for a in targets {
                let dir = a.url.deletingLastPathComponent().appendingPathComponent(a.folder)
                if !FS.exists(dir) && !created.contains(dir.path) { created.append(dir.path) }
                var dst = dir.appendingPathComponent(a.url.lastPathComponent)
                var i = 2
                while FS.exists(dst) || reserved.contains(dst.path) {
                    dst = dir.appendingPathComponent("\(a.name) \(i).app"); i += 1
                }
                reserved.insert(dst.path)
                pairs.append((a.url, dst))
            }
            let res = RareApps.move(pairs)
            let prev = RareApps.loadUndo()
            if !res.done.isEmpty {
                RareApps.saveUndo(AppUndoLog(moves: (prev?.moves ?? []) + res.done,
                                             createdFolders: (prev?.createdFolders ?? []) + created))
            }
            DispatchQueue.main.async {
                self.undo = RareApps.loadUndo()
                self.isBusy = false
                var msg = L("Разложено приложений: {0}. Папки — в «Программах». Если что-то не так — «Вернуть как было».", res.done.count)
                if !res.failed.isEmpty {
                    msg += L("\nНе удалось ({0}): {1}", res.failed.count, res.failed.prefix(5).joined(separator: ", "))
                        + (res.failed.count > 5 ? "…" : "") + L(". Обычно это значит, что пароль администратора не был введён.")
                }
                self.status = msg
                self.scan()
            }
        }
    }

    func revert() {
        guard let log = undo else { return }
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let pairs = log.moves.reversed().compactMap { m -> (URL, URL)? in
                let to = URL(fileURLWithPath: m.to), from = URL(fileURLWithPath: m.from)
                return FS.exists(to) && !FS.exists(from) ? (to, from) : nil
            }
            let res = RareApps.move(pairs)
            for p in log.createdFolders {
                let rest = ((try? FS.fm.contentsOfDirectory(atPath: p)) ?? []).filter { $0 != ".DS_Store" && $0 != ".localized" }
                if rest.isEmpty { try? FS.fm.removeItem(atPath: p) }
            }
            if res.failed.isEmpty { RareApps.saveUndo(nil) }
            DispatchQueue.main.async {
                self.undo = RareApps.loadUndo()
                self.isBusy = false
                var msg = L("Возвращено на место: {0}.", res.done.count)
                if !res.failed.isEmpty { msg += L(" Не получилось: {0}.", res.failed.prefix(5).joined(separator: ", ")) }
                self.status = msg
                self.scan()
            }
        }
    }

    func trash(_ app: RareApp) {
        do {
            try Trash.move(app.url, size: FS.size(of: app.url), source: L("Редкие приложения"))
            apps.removeAll { $0.id == app.id }
            status = L("{0} перемещено в Корзину. Хвосты в ~/Library можно убрать в «Деинсталляторе».", app.name)
        } catch {
            // Приложение принадлежит системе (часто из App Store) — пусть удалит Finder, он спросит пароль.
            let src = "tell application \"Finder\" to delete (POSIX file \(RareApps.appleScriptString(app.url.path)) as alias)"
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
            if !FS.exists(app.url) {
                apps.removeAll { $0.id == app.id }
                status = L("{0} перемещено в Корзину.", app.name)
            } else {
                status = L("Не удалось удалить {0}. Попробуй через «Деинсталлятор» или перетащи в Корзину вручную.", app.name)
            }
        }
    }
}

// MARK: - Экран

struct RareAppsView: View {
    @ObservedObject var model: RareAppsModel
    @State private var confirmSort = false
    @State private var toDelete: RareApp?

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("Редкие приложения"),
                         subtitle: L("Приложения, которые не открывались больше месяца, раскладываются по папкам в «Программах» (Games, Productivity…) — только после твоего подтверждения, недостающие папки создаются. Те, что не открывались больше 6 месяцев, предлагаю удалить.")) {
                Button(model.hasScanned ? L("Обновить") : L("Найти")) { model.scan() }
                    .buttonStyle(InkButton(kind: model.hasScanned ? .outline : .primary))
                    .keyboardShortcut("r")
                    .disabled(model.isBusy)
            }

            if let s = model.status {
                Text(s)
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) { Capsule().fill(Theme.accent).frame(width: 3) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 12)
            }

            if model.isBusy {
                BusyView(text: L("Смотрю, что давно не открывалось…"))
            } else if !model.hasScanned {
                EmptyState(text: L("Нажми — покажу план, ничего не двигая"), icon: "square.grid.2x2", button: L("Найти")) { model.scan() }
            } else if model.apps.isEmpty {
                EmptyState(text: L("Все приложения открывались за последний месяц"), icon: "checkmark.seal", button: L("Обновить")) { model.scan() }
            } else {
                List {
                    let stale = model.stale
                    if !stale.isEmpty {
                        Section {
                            ForEach(stale) { a in
                                HStack(spacing: 12) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: a.url.path))
                                        .resizable().frame(width: 20, height: 20)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(a.name).font(.system(size: 13)).foregroundStyle(Theme.ink)
                                        Text(a.usedText).font(Theme.label(11)).foregroundStyle(Theme.muted)
                                    }
                                    Spacer()
                                    Button(L("Удалить…")) { toDelete = a }
                                        .buttonStyle(InkButton(kind: .danger))
                                }
                                .padding(.vertical, 3)
                                .listRowSeparatorTint(Theme.hair)
                                .listRowBackground(Theme.paper)
                                .contextMenu { Button(L("Показать в Finder")) { revealInFinder(a.url) } }
                            }
                        } header: {
                            sectionHeader(L("Не открывались больше 6 месяцев — удалить?"), stale.count)
                        }
                    }

                    ForEach(model.folders, id: \.self) { folder in
                        let idx = model.indices(in: folder)
                        Section {
                            ForEach(idx, id: \.self) { i in
                                Toggle(isOn: $model.apps[i].selected) {
                                    HStack(spacing: 10) {
                                        Image(nsImage: NSWorkspace.shared.icon(forFile: model.apps[i].url.path))
                                            .resizable().frame(width: 18, height: 18)
                                        Text(model.apps[i].name).font(.system(size: 13)).foregroundStyle(Theme.ink)
                                        Spacer()
                                        Text(model.apps[i].usedText).font(Theme.label(11)).foregroundStyle(Theme.muted)
                                    }
                                    .padding(.vertical, 2)
                                }
                                .toggleStyle(InkCheckbox())
                                .listRowSeparatorTint(Theme.hair)
                                .listRowBackground(Theme.paper)
                            }
                        } header: {
                            sectionHeader(L("Программы / {0}", folder), idx.count)
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Theme.paper)
            }

            let moving = model.toMove
            HStack(alignment: .center, spacing: 12) {
                if model.hasScanned {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("ПЕРЕМЕСТИТСЯ · {0} ПАПОК", Set(moving.map(\.folder)).count))
                            .font(.system(size: 10, weight: .medium)).tracking(1.2).foregroundStyle(Theme.muted)
                        Text(L("{0} приложений", moving.count)).font(Theme.title(24)).foregroundStyle(Theme.ink)
                    }
                }
                Spacer()
                if model.undo != nil {
                    Button(L("Вернуть как было")) { model.revert() }
                        .buttonStyle(InkButton(kind: .outline))
                        .disabled(model.isBusy)
                }
                Button(L("Разложить по папкам…")) { confirmSort = true }
                    .buttonStyle(InkButton(kind: .primary))
                    .disabled(model.isBusy || moving.isEmpty)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 14)
            .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
        }
        .confirmationDialog(L("Разложить {0} приложений по папкам в «Программах»?", model.toMove.count),
                            isPresented: $confirmSort) {
            Button(L("Разложить")) { model.sort() }
            Button(L("Отмена"), role: .cancel) {}
        } message: {
            Text(L("Недостающие папки будут созданы. Для приложений из App Store macOS может спросить пароль администратора. Ярлыки в Dock могут потребовать обновления. Отменить — «Вернуть как было»."))
        }
        .confirmationDialog(L("Удалить {0}?", toDelete?.name ?? ""),
                            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
            Button(L("Переместить в Корзину"), role: .destructive) {
                if let a = toDelete { model.trash(a) }
                toDelete = nil
            }
            Button(L("Отмена"), role: .cancel) { toDelete = nil }
        } message: {
            Text(L("{0}. Приложение уйдёт в Корзину, его можно будет вернуть. Данные и настройки в ~/Library останутся — их можно убрать в «Деинсталляторе».", toDelete?.usedText ?? ""))
        }
    }

    private func sectionHeader(_ title: String, _ count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(.system(size: 15, weight: .regular, design: .serif)).foregroundStyle(Theme.ink)
            Text("\(count)").font(Theme.label(11)).foregroundStyle(Theme.muted)
        }
        .padding(.top, 14)
        .padding(.bottom, 4)
    }
}
