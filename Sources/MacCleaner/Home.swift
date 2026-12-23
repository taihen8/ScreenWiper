import SwiftUI

// MARK: - Главная: свободное место, одна большая кнопка и карточки разделов

struct HomeView: View {
    @ObservedObject private var disk = SystemMonitor.shared.disk
    @ObservedObject var check: FullCheckModel
    @ObservedObject private var combined: ScanModel
    @State private var showSummary = false

    init(check: FullCheckModel) {
        self._check = ObservedObject(wrappedValue: check)
        self._combined = ObservedObject(wrappedValue: check.combined)
    }

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("Главная"), subtitle: L("ScreenWiper всегда показывает, что будет, до переноса в Корзину.")) {
                LoadChips()
            }

            ScrollView {
                VStack(spacing: 14) {
                    hero
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(check.sections) { s in
                            SectionCard(section: s, isCurrent: check.current == s.pane)
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 14)
            }

            if check.hasResults && !check.running {
                safeBar
            }
        }
        .sheet(isPresented: $showSummary) { SummarySheet(model: combined) }
        .sheet(item: $combined.result) { r in ResultSheet(result: r) }
    }

    private var hero: some View {
        VStack(spacing: 14) {
            ZStack {
                RingGauge(value: disk.total == 0 ? 0 : Double(disk.free) / Double(disk.total))
                VStack(spacing: 2) {
                    Text(formatBytes(disk.free)).font(Theme.title(24)).foregroundStyle(Theme.ink).monospacedDigit()
                    Text(L("свободно")).font(Theme.label(12)).foregroundStyle(Theme.muted)
                }
            }
            .frame(width: 150, height: 150)

            Text(L("Всего на диске {0}", formatBytes(disk.total)))
                .font(Theme.label(12.5)).foregroundStyle(Theme.muted)

            if check.running {
                VStack(spacing: 8) {
                    if let p = check.current {
                        let progress = check.sections.first { $0.pane == p }?.model.progress
                        Text(L("Проверяю: {0}", p.title) + (progress.map { " · " + $0 } ?? ""))
                            .font(Theme.label(12)).foregroundStyle(Theme.muted)
                            .lineLimit(1).truncationMode(.middle)
                            .frame(maxWidth: 420)
                    }
                    ThinBar(value: progressValue).frame(width: 260)
                    Button(L("Отменить")) { check.cancel() }
                        .buttonStyle(InkButton(kind: .outline))
                }
            } else {
                Button { check.start() } label: {
                    Label(check.hasResults ? L("Проверить ещё раз") : L("Проверить Mac"), systemImage: "magnifyingglass")
                }
                .buttonStyle(InkButton(kind: .primary, large: true))
                .keyboardShortcut("r")
            }
        }
        .frame(maxWidth: .infinity)
        .card(padding: 24)
    }

    private var progressValue: Double {
        guard let p = check.current, let i = check.sections.firstIndex(where: { $0.pane == p }) else { return 0 }
        return Double(i) / Double(max(check.sections.count, 1))
    }

    private var safeBar: some View {
        let safe = check.safeItems
        return HStack(spacing: 14) {
            IconBubble(systemName: "checkmark.shield", size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Можно безопасно убрать")).font(Theme.label(12)).foregroundStyle(Theme.muted)
                Text(formatBytes(safe.totalSize)).font(Theme.title(22)).foregroundStyle(Theme.ink)
            }
            .help(L("Только отмеченное и помеченное «Безопасно»: кэши, логи, лишние копии, то, что можно скачать снова. Остальное разбери в разделах."))
            Spacer()
            Button(L("Очистить безопасное…")) {
                check.prepareSafeClean()
                showSummary = true
            }
            .buttonStyle(InkButton(kind: .danger, large: true))
            .disabled(safe.isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
        .shadow(color: .black.opacity(0.07), radius: 16, x: 0, y: -2)
        .padding(.horizontal, 28)
        .padding(.bottom, 14)
    }
}

/// Процессор и память. Отдельный вид, чтобы раз в 2 секунды обновлялся только он.
private struct LoadChips: View {
    @EnvironmentObject var monitor: SystemMonitor

    var body: some View {
        HStack(spacing: 8) {
            chip(dot: monitor.cpu > 0.85 ? Theme.danger : Theme.mint, text: L("ЦП {0}%", Int((monitor.cpu * 100).rounded())))
            chip(dot: monitor.memFraction > 0.85 ? Theme.danger : Theme.mint,
                 text: L("ОЗУ {0} / {1}", formatBytes(Int64(monitor.memUsed)), formatBytes(Int64(monitor.memTotal))))
        }
    }

    private func chip(dot: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 7, height: 7)
            Text(text).font(.system(size: 11.5, weight: .medium, design: .rounded)).foregroundStyle(Theme.ink).monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.card))
        .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 2)
    }
}

private struct SectionCard: View {
    let section: FullCheckModel.Section
    let isCurrent: Bool
    @ObservedObject private var model: ScanModel
    @State private var hover = false

    init(section: FullCheckModel.Section, isCurrent: Bool) {
        self.section = section
        self.isCurrent = isCurrent
        self._model = ObservedObject(wrappedValue: section.model)
    }

    var body: some View {
        Button { navigate(to: section.pane) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    IconBubble(systemName: section.pane.icon, tint: section.pane.tint, size: 32)
                    Text(section.pane.title).font(Theme.strong(13.5)).foregroundStyle(Theme.ink)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                Text(section.pane.blurb)
                    .font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .topLeading)
                HStack(spacing: 6) {
                    // Размер внизу, чтобы длинные названия разделов помещались целиком.
                    if model.isScanning || (isCurrent && !model.hasScanned) {
                        ProgressView().controlSize(.small)
                    } else if model.hasScanned {
                        Text(formatBytes(model.items.reliableSize))
                            .font(Theme.strong(13)).foregroundStyle(Theme.ink).monospacedDigit()
                    }
                    Spacer()
                    Group {
                        Text(L("Посмотреть")).font(.system(size: 11.5, weight: .medium, design: .rounded))
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(Theme.accent)
                }
                .frame(height: 18)
            }
            .card(padding: 16)
            .scaleEffect(hover ? 1.015 : 1)
            .animation(.easeOut(duration: 0.15), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
