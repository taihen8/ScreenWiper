import SwiftUI

// MARK: - Общая проверка: все разделы по очереди и сводка на экране «Мониторинг»

final class FullCheckModel: ObservableObject {
    struct Section: Identifiable {
        let pane: Pane
        let model: ScanModel
        var id: String { pane.rawValue }
    }

    @Published var sections: [Section] = []
    @Published var running = false
    @Published var current: Pane?
    @Published var cancelled = false
    /// Сводная корзина для кнопки «Очистить безопасное».
    let combined = ScanModel(source: L("Общая проверка"), scanner: { [] })
    private var queue: [Section] = []
    /// Проверка дошла до конца (не отменена).
    var onCompleted: (() -> Void)?

    init() {
        // После общей очистки убрать удалённое и из самих разделов.
        combined.onFinished = { [weak self] done in
            let urls = Set(done.map(\.url))
            self?.sections.forEach { $0.model.items.removeAll { urls.contains($0.url) } }
            self?.objectWillChange.send()
        }
    }

    var hasResults: Bool { sections.contains { $0.model.hasScanned } }

    func start() {
        guard !running else { return }
        cancelled = false
        running = true
        queue = sections
        next()
    }

    func cancel() {
        cancelled = true
        queue = []
        if let pane = current, let s = sections.first(where: { $0.pane == pane }) { s.model.cancelScan() }
        current = nil
        running = false
    }

    private func next() {
        guard !cancelled, !queue.isEmpty else {
            current = nil
            running = false
            objectWillChange.send()
            if !cancelled { onCompleted?() }
            return
        }
        let s = queue.removeFirst()
        current = s.pane
        s.model.scan { [weak self] in
            self?.objectWillChange.send()
            self?.next()
        }
    }

    /// Пункты, которые можно убрать одной кнопкой: отмечены, помечены «Безопасно» и восстанавливаются.
    var safeItems: [CleanItem] {
        // iCloud не удаляется, а выгружается в облако — его чистят только в своём разделе.
        sections.filter { $0.model.action == .trash }.flatMap { s in
            s.model.items.filter { $0.selected && $0.risk == .safe && $0.recovery != .gone }
        }
    }

    /// Подготовить сводную корзину для экрана «Что произойдёт».
    func prepareSafeClean() {
        combined.items = safeItems
        combined.status = nil
    }
}
