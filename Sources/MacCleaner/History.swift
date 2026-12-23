import SwiftUI
import AppKit

// MARK: - История: всё, что ScreenWiper переместил в Корзину, с возможностью вернуть

struct TrashRecord: Codable, Identifiable {
    var id = UUID()
    let original: String     // где файл лежал
    let trashed: String?     // где он сейчас в Корзине
    let size: Int64
    let date: Date
    let source: String       // раздел, из которого удалили
    var restored = false
}

final class TrashHistory: ObservableObject {
    static let shared = TrashHistory()
    static let limit = 1000

    @Published private(set) var records: [TrashRecord] = []

    private static var fileURL: URL {
        let dir = FS.lib("Application Support/ScreenWiper")
        try? FS.fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }

    private init() {
        if let data = try? Data(contentsOf: Self.fileURL),
           let list = try? JSONDecoder().decode([TrashRecord].self, from: data) {
            records = list
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(records) {
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }

    func add(_ r: TrashRecord) {
        let apply = {
            self.records.insert(r, at: 0)
            if self.records.count > Self.limit { self.records.removeLast(self.records.count - Self.limit) }
            self.save()
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }

    /// Файл ещё лежит в Корзине и его можно вернуть.
    func canRestore(_ r: TrashRecord) -> Bool {
        guard !r.restored, let t = r.trashed else { return false }
        return FS.exists(URL(fileURLWithPath: t))
    }

    /// Возвращает текст ошибки или nil, если всё получилось.
    func restore(_ r: TrashRecord) -> String? {
        guard let t = r.trashed, FS.exists(URL(fileURLWithPath: t)) else {
            return L("Файла уже нет в Корзине — вероятно, Корзину очистили.")
        }
        let dest = URL(fileURLWithPath: r.original)
        if FS.exists(dest) {
            return L("На старом месте уже есть файл с таким именем: {0}. Ничего не трогаю.", FS.prettyPath(dest))
        }
        do {
            try FS.fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FS.fm.moveItem(at: URL(fileURLWithPath: t), to: dest)
        } catch {
            return L("Не удалось вернуть: {0}", error.localizedDescription)
        }
        if let i = records.firstIndex(where: { $0.id == r.id }) {
            records[i].restored = true
            save()
        }
        return nil
    }

    func forget() {
        records.removeAll()
        save()
    }
}

/// Попытка удалить защищённый путь. Сканеры такие пути не показывают, это страховка от ошибки.
struct GuardError: LocalizedError {
    let reason: String
    var errorDescription: String? { reason }
}

enum Trash {
    /// Перемещает в Корзину и записывает в Историю.
    static func move(_ url: URL, size: Int64, source: String) throws {
        if let why = Guard.reason(for: url) { throw GuardError(reason: why) }
        var result: NSURL?
        try FS.fm.trashItem(at: url, resultingItemURL: &result)
        TrashHistory.shared.add(TrashRecord(original: url.path, trashed: (result as URL?)?.path,
                                            size: size, date: Date(), source: source))
    }
}

// MARK: - Исключения: пути, которые ScreenWiper никогда не предлагает удалить или переместить

enum Exclusions {
    static let key = "excludedPaths"

    static var paths: [String] {
        get { UserDefaults.standard.stringArray(forKey: key) ?? [] }
        set { UserDefaults.standard.set(Array(Set(newValue)).sorted(), forKey: key) }
    }

    static func isExcluded(_ url: URL) -> Bool {
        let p = url.standardizedFileURL.path
        return paths.contains { p == $0 || p.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") }
    }

    static func add(_ url: URL) { paths = paths + [url.standardizedFileURL.path] }
    static func remove(_ path: String) { paths = paths.filter { $0 != path } }
}

struct ExclusionsEditor: View {
    @State private var list: [String] = Exclusions.paths

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("Никогда не трогать")).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink)
            Text(L("Эти файлы и папки не попадут ни в один список: ни на удаление, ни на перемещение."))
                .font(Theme.label(11)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if list.isEmpty {
                Text(L("Пока пусто. Добавь папку или выбери «Никогда не трогать» в меню по правому клику на файле."))
                    .font(Theme.label(11)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(list, id: \.self) { p in
                            HStack {
                                Text(FS.prettyPath(URL(fileURLWithPath: p)))
                                    .font(Theme.label(11)).foregroundStyle(Theme.ink)
                                    .lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Button { Exclusions.remove(p); list = Exclusions.paths } label: {
                                    Image(systemName: "xmark").font(.system(size: 9)).foregroundStyle(Theme.muted)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .frame(maxHeight: 120)
            }
            Button(L("Добавить…")) {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = true
                panel.allowsMultipleSelection = true
                if panel.runModal() == .OK {
                    for u in panel.urls { Exclusions.add(u) }
                    list = Exclusions.paths
                }
            }
            .buttonStyle(LinkText())
        }
        .onAppear { list = Exclusions.paths }
    }
}

// MARK: - Экран «История»

struct HistoryView: View {
    @ObservedObject private var history = TrashHistory.shared
    @State private var status: String?
    @State private var confirmForget = false

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("История"),
                         subtitle: L("Всё, что ScreenWiper отправил в Корзину. Пока Корзина не очищена, любой файл можно вернуть на прежнее место.")) {
                Button(L("Открыть Корзину")) {
                    NSWorkspace.shared.open(FS.home.appendingPathComponent(".Trash"))
                }
                .buttonStyle(InkButton(kind: .outline))
            }

            if let s = status { StatusNote(text: s) }

            if history.records.isEmpty {
                EmptyState(text: L("Пока ничего не удалялось"), icon: "clock.arrow.circlepath")
            } else {
                CardScroll {
                    GroupCard(title: L("Убрано в Корзину"), detail: L("Записей: {0}", history.records.count)) {
                        ForEach(history.records) { r in
                            RowLine()
                            HistoryRow(record: r, canRestore: history.canRestore(r)) {
                                status = history.restore(r) ?? L("Возвращено: {0}", FS.prettyPath(URL(fileURLWithPath: r.original)))
                            }
                        }
                    }
                    Button(L("Очистить историю")) { confirmForget = true }
                        .buttonStyle(LinkText())
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .confirmationDialog(L("Очистить историю?"), isPresented: $confirmForget) {
            Button(L("Очистить историю"), role: .destructive) { history.forget() }
            Button(L("Отмена"), role: .cancel) {}
        } message: {
            Text(L("Файлы в Корзине останутся, но вернуть их из ScreenWiper уже не получится — только вручную из Корзины."))
        }
    }
}

struct HistoryRow: View {
    let record: TrashRecord
    let canRestore: Bool
    let restore: () -> Void

    var body: some View {
        let url = URL(fileURLWithPath: record.original)
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(url.lastPathComponent).font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(Theme.ink).lineLimit(1)
                    Pill(text: record.source, fg: Theme.muted, bg: Theme.control)
                }
                Text(FS.prettyPath(url.deletingLastPathComponent()))
                    .font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                    .lineLimit(1).truncationMode(.middle)
                Text(record.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(appLocale)))
                    .font(Theme.label(11.5)).foregroundStyle(Theme.muted)
            }
            Spacer()
            Text(formatBytes(record.size)).font(Theme.strong(12.5)).foregroundStyle(Theme.ink).monospacedDigit()
            if record.restored {
                Text(L("Возвращено")).font(Theme.label(11.5)).foregroundStyle(Theme.muted).frame(width: 100)
            } else if canRestore {
                Button(L("Вернуть"), action: restore)
                    .buttonStyle(InkButton(kind: .outline))
                    .frame(width: 100)
            } else {
                Text(L("Корзина очищена")).font(Theme.label(11.5)).foregroundStyle(Theme.muted).frame(width: 100)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .contextMenu {
            if canRestore, let t = record.trashed {
                Button(L("Показать в Корзине")) { revealInFinder(URL(fileURLWithPath: t)) }
            }
        }
    }
}
