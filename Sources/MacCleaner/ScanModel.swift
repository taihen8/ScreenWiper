import Foundation

/// Что делать с выбранным: убрать в Корзину или (для iCloud) оставить только в облаке.
enum CleanAction { case trash, evict }

/// Итог очистки для экрана результата.
struct CleanResult: Identifiable {
    let id = UUID()
    let action: CleanAction
    let count: Int
    let size: Int64
    /// Категория → (сколько, размер), по убыванию размера.
    let byCategory: [(String, Int, Int64)]
    let failed: [String]
    /// Сколько из сделанного — уникальные данные («Не вернуть»).
    let permanentCount: Int
}

final class ScanModel: ObservableObject {
    @Published var items: [CleanItem] = []
    @Published var isBusy = false
    @Published var hasScanned = false
    @Published var status: String?
    /// Что сканируется прямо сейчас.
    @Published var progress: String?
    /// Идёт именно сканирование (его можно отменить), а не очистка.
    @Published var isScanning = false
    /// Итог последней очистки — показывается отдельным экраном.
    @Published var result: CleanResult?

    var scanner: () -> [CleanItem]
    /// Название раздела — для Истории.
    let source: String
    let action: CleanAction
    /// Не отмечать заранее то, что нельзя вернуть. Выключено в Деинсталляторе: там пользователь сам выбрал приложение.
    let deselectPermanent: Bool
    private var running: ScanProgress?
    private var completion: (() -> Void)?
    /// Вызывается после очистки со списком того, что удалось убрать (для общей проверки).
    var onFinished: (([CleanItem]) -> Void)?

    init(source: String = "", action: CleanAction = .trash, deselectPermanent: Bool = true,
         scanner: @escaping () -> [CleanItem]) {
        self.source = source
        self.action = action
        self.deselectPermanent = deselectPermanent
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

    /// completion вызывается на главном потоке, когда сканирование закончилось или его отменили.
    func scan(completion: (() -> Void)? = nil) {
        running?.cancelled = true
        finishScan()
        self.completion = completion
        isBusy = true
        isScanning = true
        status = nil
        progress = nil
        let scanner = self.scanner
        let deselect = deselectPermanent
        let token = ScanProgress { [weak self] text in
            DispatchQueue.main.async { self?.progress = text }
        }
        running = token
        DispatchQueue.global(qos: .userInitiated).async {
            let res = token.run { scanner() }
                .filter { !Exclusions.isExcluded($0.url) && !Guard.isProtected($0.url) }
                .map { item -> CleanItem in
                    var it = item
                    if deselect && it.recovery == .gone { it.selected = false }
                    return it
                }
                .sorted { $0.size > $1.size }
            DispatchQueue.main.async {
                guard self.running === token, !token.cancelled else { return }
                self.running = nil
                self.items = res
                self.progress = nil
                self.isBusy = false
                self.isScanning = false
                self.hasScanned = true
                self.finishScan()
            }
        }
    }

    /// Остановить сканирование. Найденное до отмены не показываем: список был бы неполным.
    func cancelScan() {
        running?.cancelled = true
        running = nil
        progress = nil
        isBusy = false
        isScanning = false
        status = L("Сканирование отменено.")
        finishScan()
    }

    private func finishScan() {
        let c = completion
        completion = nil
        c?()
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
            var done: [CleanItem] = []
            var failed: [String] = []
            for it in targets {
                do {
                    try FileManager.default.evictUbiquitousItem(at: it.url)
                    done.append(it)
                } catch {
                    failed.append(it.title)
                }
            }
            DispatchQueue.main.async { self.finish(done: done, failed: failed, action: .evict) }
        }
    }

    func trashSelected() {
        let targets = selected
        let source = self.source
        guard !targets.isEmpty else { return }
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async {
            var done: [CleanItem] = []
            var failed: [String] = []
            for it in targets {
                do {
                    try Trash.move(it.url, size: it.size, source: source)
                    done.append(it)
                    for c in it.companions { try? Trash.move(c, size: 0, source: source) }
                } catch let e as GuardError {
                    failed.append("\(it.title) (\(e.reason))")
                } catch {
                    failed.append(it.title)
                }
            }
            DispatchQueue.main.async { self.finish(done: done, failed: failed, action: .trash) }
        }
    }

    private func finish(done: [CleanItem], failed: [String], action: CleanAction) {
        let ids = Set(done.map(\.id))
        items.removeAll { ids.contains($0.id) }
        isBusy = false
        let groups = Dictionary(grouping: done, by: \.category)
            .map { ($0.key, $0.value.count, $0.value.totalSize) }
            .sorted { $0.2 > $1.2 }
        result = CleanResult(action: action, count: done.count, size: done.totalSize, byCategory: groups,
                             failed: failed, permanentCount: done.filter { $0.recovery == .gone }.count)
        status = nil
        onFinished?(done)
    }
}

struct DiskEntry: Identifiable {
    let id = UUID()
    let url: URL
    let size: Int64
    let isDir: Bool
    /// Содержимое папки на один уровень вглубь — для внешнего кольца карты.
    var children: [DiskEntry] = []
}

final class DiskModel: ObservableObject {
    @Published var path: [URL] = [FS.home]
    @Published var entries: [DiskEntry] = []
    @Published var loading = false
    @Published var progress: String?
    @Published var status: String?
    private var running: ScanProgress?

    var current: URL { path.last ?? FS.home }
    var total: Int64 { entries.reduce(0) { $0 + $1.size } }

    func load() {
        running?.cancelled = true
        let dir = current
        loading = true
        entries = []
        progress = nil
        let token = ScanProgress { [weak self] text in
            DispatchQueue.main.async { self?.progress = text }
        }
        running = token
        DispatchQueue.global(qos: .userInitiated).async {
            let kids = FS.children(dir)
            var res = [DiskEntry?](repeating: nil, count: kids.count)
            let lock = NSLock()
            var lastReport = Date.distantPast
            DispatchQueue.concurrentPerform(iterations: kids.count) { i in
                guard !token.cancelled else { return }
                let e = Self.measure(kids[i], token: token) { folder in
                    lock.lock()
                    let now = Date()
                    let due = now.timeIntervalSince(lastReport) > 0.1
                    if due { lastReport = now }
                    lock.unlock()
                    if due { token.report(FS.prettyPath(folder)) }
                }
                lock.lock(); res[i] = e; lock.unlock()
            }
            let sorted = res.compactMap { $0 }.sorted { $0.size > $1.size }
            DispatchQueue.main.async {
                guard self.running === token, !token.cancelled, self.current == dir else { return }
                self.running = nil
                self.entries = sorted
                self.loading = false
                self.progress = nil
            }
        }
    }

    /// Размер файла или папки за один проход, заодно размеры её прямых детей.
    static func measure(_ url: URL, token: ScanProgress, report: (URL) -> Void) -> DiskEntry {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey]
        let v = try? url.resourceValues(forKeys: keys)
        guard v?.isDirectory == true, v?.isSymbolicLink != true else {
            return DiskEntry(url: url, size: Int64(v?.totalFileAllocatedSize ?? 0), isDir: false)
        }
        guard let en = FS.fm.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [],
                                        errorHandler: { _, _ in true }) else {
            return DiskEntry(url: url, size: 0, isDir: true)
        }
        var total: Int64 = 0
        var sub: [URL: (Int64, Bool)] = [:]
        var top: URL?
        var n = 0
        for case let f as URL in en {
            n += 1
            if n % 2000 == 0 {
                if token.cancelled { break }
                report(f.deletingLastPathComponent())
            }
            let fv = try? f.resourceValues(forKeys: keys)
            if en.level == 1 {
                top = f
                sub[f] = (0, fv?.isDirectory == true && fv?.isSymbolicLink != true)
            }
            guard fv?.isRegularFile == true else { continue }
            let s = Int64(fv?.totalFileAllocatedSize ?? 0)
            total += s
            if let t = top { sub[t]?.0 += s }
        }
        let children = sub.map { DiskEntry(url: $0.key, size: $0.value.0, isDir: $0.value.1) }
            .filter { $0.size > 0 }
            .sorted { $0.size > $1.size }
        return DiskEntry(url: url, size: total, isDir: true, children: children)
    }

    func cancel() {
        running?.cancelled = true
        running = nil
        loading = false
        progress = nil
        status = L("Подсчёт отменён.")
    }

    func open(_ u: URL) { status = nil; path.append(u); load() }
    func back() { guard path.count > 1 else { return }; status = nil; path.removeLast(); load() }
    func setRoot(_ u: URL) { status = nil; path = [u]; load() }

    /// Отправить в Корзину с записью в Историю. Защищённые пути не трогаются.
    func trash(_ e: DiskEntry) {
        do {
            try Trash.move(e.url, size: e.size, source: L("Карта диска"))
            entries.removeAll { $0.id == e.id }
            status = L("В Корзину: {0} · {1}. Вернуть можно в «Истории».", e.url.lastPathComponent, formatBytes(e.size))
        } catch {
            status = L("Не удалось: {0}", error.localizedDescription)
        }
    }
}
