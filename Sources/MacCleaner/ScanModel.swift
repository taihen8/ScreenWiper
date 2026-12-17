import Foundation

/// Что делать с выбранным: убрать в Корзину или (для iCloud) оставить только в облаке.
enum CleanAction { case trash, evict }

final class ScanModel: ObservableObject {
    @Published var items: [CleanItem] = []
    @Published var isBusy = false
    @Published var hasScanned = false
    @Published var status: String?

    var scanner: () -> [CleanItem]
    /// Название раздела — для Истории.
    let source: String
    let action: CleanAction

    init(source: String = "", action: CleanAction = .trash, scanner: @escaping () -> [CleanItem]) {
        self.source = source
        self.action = action
        self.scanner = scanner
    }

    var selected: [CleanItem] { items.filter(\.selected) }

    /// Категории, отсортированные по суммарному размеру.
    var categories: [String] {
        Dictionary(grouping: items, by: \.category)
            .sorted { $0.value.totalSize > $1.value.totalSize }
            .map(\.key)
    }

    func indices(in category: String) -> [Int] {
        items.indices.filter { items[$0].category == category }
    }

    func setAll(_ on: Bool, category: String? = nil) {
        for i in items.indices where category == nil || items[i].category == category {
            items[i].selected = on
        }
    }

    func scan() {
        isBusy = true
        status = nil
        let scanner = self.scanner
        DispatchQueue.global(qos: .userInitiated).async {
            let res = scanner()
                .filter { !Exclusions.isExcluded($0.url) }
                .sorted { $0.size > $1.size }
            DispatchQueue.main.async {
                self.items = res
                self.isBusy = false
                self.hasScanned = true
            }
        }
    }

    /// Исключить из всех списков навсегда (до удаления из Настроек).
    func exclude(_ item: CleanItem) {
        Exclusions.add(item.url)
        items.removeAll { $0.id == item.id }
    }

    func performSelected() {
        switch action {
        case .trash: trashSelected()
        case .evict: evictSelected()
        }
    }

    /// iCloud: убрать локальную копию, файл остаётся в облаке.
    func evictSelected() {
        let targets = selected
        guard !targets.isEmpty else { return }
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async {
            var done = Set<UUID>()
            var freed: Int64 = 0
            var failed: [String] = []
            for it in targets {
                do {
                    try FileManager.default.evictUbiquitousItem(at: it.url)
                    done.insert(it.id)
                    freed += it.size
                } catch {
                    failed.append(it.title)
                }
            }
            DispatchQueue.main.async {
                self.items.removeAll { done.contains($0.id) }
                self.isBusy = false
                var msg = L("Оставлено только в iCloud: {0} шт., освобождается {1}. Файлы на месте и скачаются, когда ты их откроешь.", done.count, formatBytes(freed))
                if !failed.isEmpty {
                    msg += L("\nНе удалось ({0}): {1}", failed.count, failed.prefix(5).joined(separator: ", "))
                        + (failed.count > 5 ? "…" : "")
                }
                self.status = msg
            }
        }
    }

    func trashSelected() {
        let targets = selected
        let source = self.source
        guard !targets.isEmpty else { return }
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async {
            var done = Set<UUID>()
            var freed: Int64 = 0
            var failed: [String] = []
            for it in targets {
                do {
                    try Trash.move(it.url, size: it.size, source: source)
                    done.insert(it.id)
                    freed += it.size
                } catch {
                    failed.append(it.title)
                }
            }
            DispatchQueue.main.async {
                self.items.removeAll { done.contains($0.id) }
                self.isBusy = false
                var msg = L("В Корзину перемещено: {0} шт., {1}. Очисти Корзину, чтобы освободить место.", done.count, formatBytes(freed))
                if !failed.isEmpty {
                    msg += L("\nНе удалось ({0}): {1}", failed.count, failed.prefix(5).joined(separator: ", "))
                        + (failed.count > 5 ? "…" : "")
                        + L(". Обычно нужен «Полный доступ к диску» или файл занят/защищён системой.")
                }
                self.status = msg
            }
        }
    }
}

struct DiskEntry: Identifiable {
    let id = UUID()
    let url: URL
    let size: Int64
    let isDir: Bool
}

final class DiskModel: ObservableObject {
    @Published var path: [URL] = [FS.home]
    @Published var entries: [DiskEntry] = []
    @Published var loading = false

    var current: URL { path.last ?? FS.home }

    func load() {
        let dir = current
        loading = true
        entries = []
        DispatchQueue.global(qos: .userInitiated).async {
            let kids = FS.children(dir)
            var res = [DiskEntry?](repeating: nil, count: kids.count)
            let lock = NSLock()
            DispatchQueue.concurrentPerform(iterations: kids.count) { i in
                let u = kids[i]
                let e = DiskEntry(url: u, size: FS.size(of: u), isDir: FS.isDir(u))
                lock.lock(); res[i] = e; lock.unlock()
            }
            let sorted = res.compactMap { $0 }.sorted { $0.size > $1.size }
            DispatchQueue.main.async {
                guard self.current == dir else { return }
                self.entries = sorted
                self.loading = false
            }
        }
    }

    func open(_ u: URL) { path.append(u); load() }
    func back() { guard path.count > 1 else { return }; path.removeLast(); load() }
    func setRoot(_ u: URL) { path = [u]; load() }
}
