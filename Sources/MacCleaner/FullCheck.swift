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

struct FullCheckPanel: View {
    @ObservedObject var check: FullCheckModel
    @ObservedObject var combined: ScanModel
    @State private var showSummary = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if check.running {
                    Button(L("Отменить")) { check.cancel() }
                        .buttonStyle(InkButton(kind: .outline))
                    if let p = check.current {
                        let progress = check.sections.first { $0.pane == p }?.model.progress
                        Text(L("Проверяю: {0}", p.title) + (progress.map { " · " + $0 } ?? ""))
                            .font(Theme.label(11)).foregroundStyle(Theme.muted)
                            .lineLimit(1).truncationMode(.middle)
                    }
                } else {
                    Button(check.hasResults ? L("Проверить всё ещё раз") : L("Проверить всё")) { check.start() }
                        .buttonStyle(InkButton(kind: check.hasResults ? .outline : .primary))
                    Text(L("Мусор, системные данные, мессенджеры, загрузки, проекты, дубликаты и iCloud за один раз."))
                        .font(Theme.label(11)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if check.hasResults || check.running {
                VStack(spacing: 0) {
                    ForEach(check.sections) { s in
                        SectionRow(section: s, isCurrent: check.current == s.pane)
                    }
                }
                .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 0.5) }

                if !check.running {
                    let safe = check.safeItems
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("БЕЗОПАСНО УБРАТЬ СЕЙЧАС")).font(.system(size: 10, weight: .medium)).tracking(1.2).foregroundStyle(Theme.muted)
                            Text(formatBytes(safe.totalSize)).font(Theme.title(24)).foregroundStyle(Theme.ink)
                        }
                        Spacer()
                        Button(L("Очистить безопасное…")) {
                            check.prepareSafeClean()
                            showSummary = true
                        }
                        .buttonStyle(InkButton(kind: .danger))
                        .disabled(safe.isEmpty)
                    }
                    Text(L("Только отмеченное и помеченное «Безопасно»: кэши, логи, лишние копии, то, что можно скачать снова. Остальное разбери в разделах."))
                        .font(Theme.label(11)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(18)
        .background(Theme.paper.opacity(0.92))
        .overlay(Rectangle().stroke(Theme.hair, lineWidth: 0.75))
        .frame(maxWidth: 560, alignment: .leading)
        .sheet(isPresented: $showSummary) { SummarySheet(model: combined) }
        .sheet(item: $combined.result) { r in ResultSheet(result: r) }
    }
}

private struct SectionRow: View {
    let section: FullCheckModel.Section
    let isCurrent: Bool
    @ObservedObject private var model: ScanModel

    init(section: FullCheckModel.Section, isCurrent: Bool) {
        self.section = section
        self.isCurrent = isCurrent
        self._model = ObservedObject(wrappedValue: section.model)
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: section.pane.icon).font(.system(size: 11, weight: .light)).frame(width: 16)
                .foregroundStyle(Theme.muted)
            Text(section.pane.title).font(.system(size: 12.5)).foregroundStyle(Theme.ink)
            Spacer()
            if model.isScanning || isCurrent && !model.hasScanned {
                Text(L("сканирую…")).font(Theme.label(11)).foregroundStyle(Theme.muted)
            } else if model.hasScanned {
                Text(L("отмечено {0} из {1}", formatBytes(model.selected.totalSize), formatBytes(model.items.totalSize)))
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.ink)
            } else {
                Text("—").font(Theme.label(11)).foregroundStyle(Theme.muted)
            }
            Button(L("Открыть")) { navigate(to: section.pane) }.buttonStyle(LinkText())
        }
        .padding(.vertical, 5)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
    }
}
