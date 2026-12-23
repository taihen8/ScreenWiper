import SwiftUI
import AppKit

// MARK: - «Что выросло»: размеры папок между проверками
//
// Снимок — это только пути и размеры. Он хранится на этом Mac в Application Support/ScreenWiper/growth.json.

struct GrowthSnapshot: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let sizes: [String: Int64]
    /// Папки, которые macOS не дала прочитать: их изменения не показываем.
    let unreadable: [String]
    /// Был ли «Полный доступ к диску». Снимки с разным доступом не сравниваем: разница была бы ложной.
    let fullAccess: Bool
}

struct GrowthChange: Identifiable, Equatable {
    var id: String { path }
    let path: String
    let delta: Int64
    let now: Int64
    let isNew: Bool
}

enum Growth {
    static let limit = 30
    static let minDelta: Int64 = 50_000_000

    // MARK: чистые функции, их проверяют тесты

    static func compare(_ old: GrowthSnapshot, _ new: GrowthSnapshot, minDelta: Int64 = Growth.minDelta) -> [GrowthChange] {
        let oldHidden = Set(old.unreadable), newHidden = Set(new.unreadable)
        func hidden(_ p: String, _ set: Set<String>) -> Bool {
            set.contains(p) || set.contains((p as NSString).deletingLastPathComponent)
        }
        var out: [GrowthChange] = []
        for p in Set(old.sizes.keys).union(new.sizes.keys) {
            if hidden(p, oldHidden) || hidden(p, newHidden) { continue }
            let a = old.sizes[p] ?? 0, b = new.sizes[p] ?? 0
            guard abs(b - a) >= minDelta else { continue }
            out.append(GrowthChange(path: p, delta: b - a, now: b, isNew: old.sizes[p] == nil))
        }
        return out.sorted { $0.delta == $1.delta ? $0.path < $1.path : $0.delta > $1.delta }
    }

    /// С чем сравнивать по умолчанию: последний снимок хотя бы суточной давности, иначе предыдущий.
    static func defaultBaseline(for newest: GrowthSnapshot, in all: [GrowthSnapshot]) -> GrowthSnapshot? {
        let earlier = all.filter { $0.date < newest.date && $0.fullAccess == newest.fullAccess }.sorted { $0.date > $1.date }
        return earlier.first { newest.date.timeIntervalSince($0.date) >= 86_400 } ?? earlier.first
    }

    /// Не копим снимки: из сделанных в течение часа остаётся последний, самый первый храним, всего не больше limit.
    static func prune(_ all: [GrowthSnapshot], limit: Int = Growth.limit) -> [GrowthSnapshot] {
        let s = all.sorted { $0.date < $1.date }
        var out: [GrowthSnapshot] = []
        for (i, x) in s.enumerated() {
            if i > 0, i + 1 < s.count, s[i + 1].fullAccess == x.fullAccess,
               s[i + 1].date.timeIntervalSince(x.date) < 3600 { continue }
            out.append(x)
        }
        if out.count > limit { out.removeSubrange(0..<(out.count - limit)) }
        return out
    }

    // MARK: измерение

    /// Папки ~/Library, внутри которых важны отдельные программы.
    private static let deep: Set<String> = ["Application Support", "Caches", "Containers", "Group Containers", "Developer", "Logs"]

    static func hasFullDiskAccess() -> Bool {
        let fd = open(FS.lib("Application Support/com.apple.TCC/TCC.db").path, O_RDONLY)
        guard fd >= 0 else { return false }
        close(fd)
        return true
    }

    /// Возвращает nil, если измерение отменили.
    static func measure() -> GrowthSnapshot? {
        var sizes: [String: Int64] = [:]
        var unreadable: [String] = []

        func kids(_ dir: URL) -> [URL] {
            do { return try FS.fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: []) }
            catch { unreadable.append(dir.path); return [] }
        }
        func leaf(_ u: URL) {
            guard !ScanProgress.isCancelled,
                  let v = try? u.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey]), v.isSymbolicLink != true else { return }
            ScanProgress.report(folder: u)
            if v.isDirectory == true, (try? FS.fm.contentsOfDirectory(atPath: u.path)) == nil {
                unreadable.append(u.path)
                return
            }
            sizes[u.path] = FS.size(of: u)
        }

        for u in kids(FS.home) {
            guard u.lastPathComponent == "Library" else { leaf(u); continue }
            for l in kids(u) {
                // Облачные диски не обходим: macOS могла бы начать скачивать списки файлов.
                if l.lastPathComponent == "CloudStorage" { continue }
                if deep.contains(l.lastPathComponent) { kids(l).forEach(leaf) } else { leaf(l) }
            }
        }
        kids(URL(fileURLWithPath: "/Applications")).forEach(leaf)
        if ScanProgress.isCancelled { return nil }
        return GrowthSnapshot(date: Date(), sizes: sizes, unreadable: unreadable, fullAccess: hasFullDiskAccess())
    }

    // MARK: хранение

    static var fileURL: URL { FS.lib("Application Support/ScreenWiper/growth.json") }

    static func load() -> [GrowthSnapshot] {
        guard let d = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([GrowthSnapshot].self, from: d)) ?? []
    }

    static func save(_ list: [GrowthSnapshot]) {
        try? FS.fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(list) { try? d.write(to: fileURL, options: .atomic) }
    }

    /// Понятное имя: «Telegram» вместо ru.keepcoder.Telegram.
    static func displayName(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent
        if path == FS.home.appendingPathComponent(".Trash").path { return L("Корзина") }
        if name.hasSuffix(".app") { return (name as NSString).deletingPathExtension }
        if name.contains("."), let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) {
            return app.deletingPathExtension().lastPathComponent
        }
        return name
    }
}

final class GrowthModel: ObservableObject {
    @Published private(set) var snapshots: [GrowthSnapshot] = Growth.load()
    @Published var measuring = false
    @Published var progress: String?
    /// Выбранный вручную снимок для сравнения.
    @Published var baselineID: UUID?
    private var running: ScanProgress?

    var newest: GrowthSnapshot? { snapshots.max { $0.date < $1.date } }

    /// С чем можно сравнить последний снимок, новые сверху.
    var candidates: [GrowthSnapshot] {
        guard let n = newest else { return [] }
        return snapshots.filter { $0.id != n.id && $0.fullAccess == n.fullAccess }.sorted { $0.date > $1.date }
    }

    var baseline: GrowthSnapshot? {
        guard let n = newest else { return nil }
        return candidates.first { $0.id == baselineID } ?? Growth.defaultBaseline(for: n, in: snapshots)
    }

    /// После общей проверки. Без «Полного доступа» и без первого ручного запуска не начинаем,
    /// чтобы macOS не засыпала человека запросами доступа к папкам.
    func measureAfterCheck() {
        if !snapshots.isEmpty || Growth.hasFullDiskAccess() { measure() }
    }

    func measure() {
        guard !measuring else { return }
        measuring = true
        progress = nil
        let token = ScanProgress { [weak self] t in DispatchQueue.main.async { self?.progress = t } }
        running = token
        DispatchQueue.global(qos: .utility).async {
            let snap = token.run { Growth.measure() }
            DispatchQueue.main.async {
                guard self.running === token else { return }
                self.running = nil
                self.measuring = false
                self.progress = nil
                guard let snap else { return }
                self.baselineID = nil
                self.snapshots = Growth.prune(self.snapshots + [snap])
                Growth.save(self.snapshots)
            }
        }
    }

    func cancel() {
        running?.cancelled = true
        running = nil
        measuring = false
        progress = nil
    }
}

struct GrowthView: View {
    @ObservedObject var model: GrowthModel

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("Что выросло"),
                         subtitle: L("Какие папки стали больше с прошлой проверки. Размеры запоминаются после каждой общей проверки и хранятся только на этом Mac.")) {
                Button { model.measure() } label: { Label(L("Измерить сейчас"), systemImage: "arrow.clockwise") }
                    .buttonStyle(InkButton(kind: model.snapshots.isEmpty ? .primary : .outline))
                    .disabled(model.measuring)
            }
            if model.measuring {
                ScanBusyView(text: L("Считаю размеры…"), detail: model.progress) { model.cancel() }
            } else if let n = model.newest {
                if let b = model.baseline {
                    results(old: b, new: n)
                } else {
                    EmptyState(text: L("Размеры от {0} сохранены. Сравнение появится после следующей проверки.", stamp(n.date)),
                               icon: "chart.line.uptrend.xyaxis")
                }
            } else {
                EmptyState(text: L("Запомни размеры папок сейчас, а потом увидишь, что изменилось"),
                           icon: "chart.line.uptrend.xyaxis", button: L("Измерить сейчас")) { model.measure() }
            }
        }
    }

    @ViewBuilder private func results(old: GrowthSnapshot, new: GrowthSnapshot) -> some View {
        let changes = Growth.compare(old, new)
        let grew = changes.filter { $0.delta > 0 }
        let shrank = Array(changes.filter { $0.delta < 0 }.reversed())
        HStack(spacing: 8) {
            Text(L("Сравнить с проверкой от")).font(Theme.label(12.5)).foregroundStyle(Theme.muted)
            Picker("", selection: Binding(get: { old.id }, set: { model.baselineID = $0 })) {
                ForEach(model.candidates) { s in Text(stamp(s.date)).tag(s.id) }
            }
            .labelsHidden()
            .fixedSize()
            Spacer()
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 10)
        if changes.isEmpty {
            EmptyState(text: L("Заметных изменений нет: ни одна папка не изменилась больше чем на {0}", formatBytes(Growth.minDelta)),
                       icon: "checkmark.seal")
        } else {
            ScrollView {
                VStack(spacing: 14) {
                    if !grew.isEmpty { section(L("Выросло"), grew) }
                    if !shrank.isEmpty { section(L("Уменьшилось"), shrank) }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 6)
                .padding(.bottom, 12)
            }
        }
    }

    private func section(_ title: String, _ list: [GrowthChange]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(Theme.strong(14)).foregroundStyle(Theme.ink)
                Spacer()
                Text(signed(list.reduce(0) { $0 + $1.delta })).font(Theme.label(12)).foregroundStyle(Theme.muted).monospacedDigit()
            }
            .padding(.bottom, 8)
            ForEach(list) { c in
                Rectangle().fill(Theme.hair).frame(height: 0.5)
                row(c)
            }
        }
        .card(padding: 16)
    }

    private func row(_ c: GrowthChange) -> some View {
        let url = URL(fileURLWithPath: c.path)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(Growth.displayName(c.path)).font(Theme.strong(13)).foregroundStyle(Theme.ink).lineLimit(1)
                    if c.isNew { Pill(text: L("Новое")) }
                }
                Text(FS.prettyPath(url)).font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(signed(c.delta)).font(Theme.strong(13)).foregroundStyle(c.delta > 0 ? Theme.ink : Theme.accent).monospacedDigit()
                Text(L("сейчас {0}", formatBytes(c.now))).font(Theme.label(11)).foregroundStyle(Theme.muted).monospacedDigit()
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .contextMenu {
            if FS.exists(url) { Button(L("Показать в Finder")) { revealInFinder(url) } }
        }
    }

    private func signed(_ v: Int64) -> String { (v >= 0 ? "+" : "−") + formatBytes(abs(v)) }

    private func stamp(_ d: Date) -> String {
        d.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(appLocale))
    }
}
