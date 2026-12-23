import SwiftUI
import AppKit

enum Pane: String, CaseIterable, Identifiable {
    case monitor, junk, systemData, messengers, clutter, dev, large, duplicates, icloud, apps, intel, uninstall, disk, growth, startup, history, wiper
    var id: String { rawValue }
    var title: String {
        switch self {
        case .monitor: return L("Главная")
        case .junk: return L("Мусор")
        case .systemData: return L("Системные данные")
        case .messengers: return L("Мессенджеры")
        case .clutter: return L("Скриншоты и загрузки")
        case .dev: return L("Dev-проекты")
        case .large: return L("Большие и старые")
        case .duplicates: return L("Дубликаты")
        case .icloud: return "iCloud Drive"
        case .history: return L("История")
        case .apps: return L("Редкие приложения")
        case .intel: return L("Приложения для Intel")
        case .uninstall: return L("Деинсталлятор")
        case .disk: return L("Карта диска")
        case .growth: return L("Что выросло")
        case .startup: return L("Автозагрузка")
        case .wiper: return "Desktop Wiper"
        }
    }
    var icon: String {
        switch self {
        case .monitor: return "house"
        case .junk: return "trash"
        case .systemData: return "internaldrive"
        case .messengers: return "bubble.left.and.bubble.right"
        case .clutter: return "camera.viewfinder"
        case .dev: return "hammer"
        case .large: return "archivebox"
        case .duplicates: return "square.on.square"
        case .icloud: return "icloud"
        case .history: return "clock.arrow.circlepath"
        case .apps: return "square.grid.2x2"
        case .intel: return "cpu"
        case .uninstall: return "xmark.app"
        case .disk: return "chart.pie"
        case .growth: return "chart.line.uptrend.xyaxis"
        case .startup: return "power"
        case .wiper: return "menubar.dock.rectangle"
        }
    }
    /// Цвет иконки в карточках и кружках.
    var tint: Color {
        switch self {
        case .junk, .dev: return Theme.accent
        case .systemData, .large: return Theme.amber
        case .messengers, .icloud: return Color(red: 0.36, green: 0.52, blue: 0.95)
        case .clutter, .duplicates: return Color(red: 0.55, green: 0.42, blue: 0.92)
        default: return Theme.accent
        }
    }
    /// Короткое объяснение для карточки на Главной.
    var blurb: String {
        switch self {
        case .junk: return L("Кэши программ, старые логи и хвосты удалённых приложений.")
        case .systemData: return L("Бэкапы iPhone, снимки Time Machine и системные кэши.")
        case .messengers: return L("Кэш и медиа из Telegram, WhatsApp, Slack и других.")
        case .clutter: return L("Скриншоты, установщики и старые выгрузки.")
        case .dev: return L("node_modules, сборки и окружения старых проектов.")
        case .duplicates: return L("Одинаковые копии файлов: одна всегда остаётся.")
        case .icloud: return L("Файлы, которые можно оставить только в облаке.")
        default: return ""
        }
    }
}

/// Группы боковой панели.
enum NavGroup: CaseIterable {
    case cleanup, apps, tidy
    var title: String {
        switch self {
        case .cleanup: return L("Очистка")
        case .apps: return L("Приложения")
        case .tidy: return L("Порядок")
        }
    }
    var panes: [Pane] {
        switch self {
        case .cleanup: return [.junk, .systemData, .messengers, .clutter, .large, .duplicates, .icloud, .dev]
        case .apps: return [.apps, .intel, .uninstall, .startup]
        case .tidy: return [.wiper, .disk, .growth]
        }
    }
}

func revealInFinder(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

// MARK: - Корневой экран

struct ContentView: View {
    @State private var pane: Pane = .monitor
    @StateObject private var junk = ScanModel(source: L("Мусор"), scanner: JunkScanner.scan)
    @StateObject private var systemData = ScanModel(source: L("Системные данные"), scanner: SystemDataScanner.scan)
    @StateObject private var systemSummary = SystemDataModel()
    @StateObject private var messengers = ScanModel(source: L("Мессенджеры"), scanner: Messengers.scan)
    @StateObject private var clutter = ScanModel(source: L("Скриншоты и загрузки"), scanner: ClutterScanner.scan)
    @StateObject private var dev = ScanModel(source: L("Dev-проекты"), scanner: DevScanner.scan)
    @StateObject private var large = ScanModel(source: L("Большие и старые"), scanner: LargeFilesScanner.scan)
    @StateObject private var duplicates = ScanModel(source: L("Дубликаты"), scanner: DuplicateScanner.scan)
    @StateObject private var icloud = ScanModel(source: "iCloud Drive", action: .evict, scanner: ICloudScanner.scan)
    @StateObject private var startup = ScanModel(source: L("Автозагрузка"), scanner: StartupScanner.scan)
    @StateObject private var wiper = DesktopWiperModel()
    @StateObject private var fullCheck = FullCheckModel()
    @StateObject private var rareApps = RareAppsModel()
    @StateObject private var intelApps = IntelAppsModel()
    @StateObject private var growth = GrowthModel()
    @State private var whatsNew: [WhatsNew.Release] = []
    @AppStorage("appLanguage") private var language = AppLanguage.system.rawValue
    @AppStorage("appTheme") private var theme = AppTheme.system.rawValue

    private var scanModels: [Pane: ScanModel] {
        [.junk: junk, .systemData: systemData, .messengers: messengers, .clutter: clutter, .dev: dev,
         .large: large, .duplicates: duplicates, .icloud: icloud, .startup: startup]
    }

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(pane: $pane, models: scanModels)
                .frame(width: 240)
            VStack(spacing: 0) {
                switch pane {
                case .monitor: HomeView(check: fullCheck)
                case .junk:
                    CleanListView(model: junk, title: L("Мусор"),
                                  subtitle: L("Кэши, логи, кэши разработки, временные файлы и хвосты удалённых приложений."),
                                  extra: AnyView(CursorDatabaseHint()))
                case .systemData:
                    CleanListView(model: systemData, title: L("Системные данные"),
                                  subtitle: L("Из чего складываются «Системные данные» в Настройках → Хранилище: бэкапы iPhone, прошивки, снимки Time Machine, кэши."),
                                  extra: AnyView(SystemDataHeader(model: systemSummary)))
                case .messengers:
                    CleanListView(model: messengers, title: L("Мессенджеры"),
                                  subtitle: L("Кэш и медиа Telegram, WhatsApp, Slack, Discord, Signal, Teams и Viber. Кэш отмечен сразу, медиа из чатов — только вручную. Закрой мессенджер перед очисткой."))
                case .clutter:
                    CleanListView(model: clutter, title: L("Скриншоты и загрузки"),
                                  subtitle: L("Скриншоты и записи экрана, установщики .dmg / .pkg и старые выгрузки (csv, xlsx, pdf, zip…) в Загрузках и на Рабочем столе."))
                case .dev:
                    CleanListView(model: dev, title: L("Dev-проекты"),
                                  subtitle: L("node_modules, venv, target, .build, Pods и сборки. По умолчанию отмечены проекты, которые не трогали 30+ дней."))
                case .large:
                    CleanListView(model: large, title: L("Большие и старые"),
                                  subtitle: L("Файлы больше 1 ГБ и загрузки старше 90 дней. Ничего не отмечено — решай сам."))
                case .duplicates:
                    CleanListView(model: duplicates, title: L("Дубликаты"),
                                  subtitle: L("Точные копии файлов (побайтно одинаковые) в Загрузках, Документах и на Рабочем столе. Один экземпляр всегда остаётся, отмечены только лишние копии."))
                case .icloud:
                    CleanListView(model: icloud, title: "iCloud Drive",
                                  subtitle: L("Файлы из iCloud Drive, которые лежат на Mac, но не открывались 60+ дней. Можно оставить их только в облаке: ничего не удаляется, файл скачается снова, когда ты его откроешь."))
                case .history: HistoryView()
                case .apps: RareAppsView(model: rareApps)
                case .intel: IntelAppsView(model: intelApps)
                case .uninstall: UninstallerView()
                case .disk: DiskView()
                case .growth: GrowthView(model: growth)
                case .startup:
                    CleanListView(model: startup, title: L("Автозагрузка"),
                                  subtitle: L("Фоновые агенты из ~/Library/LaunchAgents. Объекты входа — в Системных настройках → Основные."))
                case .wiper: DesktopWiperView(model: wiper)
                }
                UpdateBanner()
                FullDiskAccessBanner()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper)
        }
        .background(Theme.paper)
        .ignoresSafeArea()
        .tint(Theme.accent)
        .id(language)   // смена языка — перерисовать весь интерфейс
        .onAppear {
            (AppTheme(rawValue: theme) ?? .system).apply()
            if fullCheck.sections.isEmpty {
                fullCheck.sections = [
                    .init(pane: .junk, model: junk), .init(pane: .systemData, model: systemData),
                    .init(pane: .messengers, model: messengers), .init(pane: .clutter, model: clutter),
                    .init(pane: .duplicates, model: duplicates), .init(pane: .icloud, model: icloud),
                    .init(pane: .dev, model: dev),
                ]
                fullCheck.onCompleted = { growth.measureAfterCheck() }
                UpdateCheck.shared.checkAtLaunch()
            }
        }
        .onChange(of: theme) { t in (AppTheme(rawValue: t) ?? .system).apply() }
        .task {
            // Показываем, когда окно уже на экране: лист, открытый в момент запуска, macOS может не показать.
            let pending = WhatsNew.atLaunch
            guard !pending.isEmpty, !WhatsNew.shownThisLaunch else { return }
            try? await Task.sleep(nanoseconds: 700_000_000)
            if Task.isCancelled || WhatsNew.shownThisLaunch { return }   // окно пересоздали — покажет новое
            WhatsNew.shownThisLaunch = true
            whatsNew = pending
        }
        .sheet(isPresented: Binding(get: { !whatsNew.isEmpty }, set: { if !$0 { whatsNew = [] } })) {
            WhatsNewSheet(releases: whatsNew)
        }
        .onReceive(NotificationCenter.default.publisher(for: .screenWiperShowWhatsNew)) { _ in
            whatsNew = WhatsNew.forSettings
        }
        .onReceive(NotificationCenter.default.publisher(for: .screenWiperNavigate)) { note in
            if let raw = note.object as? String, let p = Pane(rawValue: raw) { pane = p }
        }
    }
}

// MARK: - Боковая панель: группы и размер найденного у каждого пункта

struct Sidebar: View {
    @Binding var pane: Pane
    let models: [Pane: ScanModel]
    @State private var showSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Logo()
                .padding(.leading, 18)
                .padding(.top, 44)
                .padding(.bottom, 18)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 1) {
                    row(.monitor)
                    ForEach(NavGroup.allCases, id: \.self) { g in
                        Text(g.title.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(Theme.muted)
                            .padding(.leading, 12)
                            .padding(.top, 10)
                            .padding(.bottom, 3)
                        ForEach(g.panes) { p in row(p) }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 14)
            }
            // Мягкий край показывает, что список можно прокрутить.
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [Theme.mist.opacity(0), Theme.mist], startPoint: .top, endPoint: .bottom)
                    .frame(height: 18).allowsHitTesting(false)
            }
            Spacer(minLength: 4)
            VStack(alignment: .leading, spacing: 1) {
                Button { ScreenWipe.shared.start() } label: {
                    label(icon: "display", title: L("Протереть экран"), on: false) { EmptyView() }
                }
                .buttonStyle(.plain)
                .help(L("Чёрный экран на всех мониторах, чтобы стереть пыль. Выход — Esc."))
                row(.history)
                Button { showSettings.toggle() } label: {
                    label(icon: "gearshape", title: L("Настройки"), on: false) { EmptyView() }
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showSettings, arrowEdge: .trailing) { SettingsView() }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 14)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.mist)
    }

    private func row(_ p: Pane) -> some View {
        let on = pane == p
        return Button { withAnimation(.easeOut(duration: 0.15)) { pane = p } } label: {
            label(icon: p.icon, title: p.title, on: on) {
                if let m = models[p] { SidebarSize(model: m) }
            }
        }
        .buttonStyle(.plain)
    }

    private func label<T: View>(icon: String, title: String, on: Bool, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: on ? .semibold : .regular))
                .frame(width: 18)
            Text(title)
                .font(.system(size: 13, weight: on ? .semibold : .regular, design: .rounded))
                .lineLimit(1)
            Spacer(minLength: 4)
            trailing()
        }
        .foregroundStyle(on ? Theme.accent : Theme.ink.opacity(0.85))
        .padding(.vertical, 4)
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? Theme.mintSoft : Color.clear))
        .contentShape(Rectangle())
    }
}

private struct SidebarSize: View {
    @ObservedObject var model: ScanModel
    var body: some View {
        if model.isScanning {
            ProgressView().controlSize(.mini)
        } else if model.hasScanned && !model.items.isEmpty {
            Text(formatBytes(model.items.reliableSize))
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Theme.muted)
                .monospacedDigit()
        }
    }
}

struct FullDiskAccessBanner: View {
    @AppStorage("fdaBannerHidden") private var hidden = false
    var body: some View {
        if !hidden {
            HStack(spacing: 12) {
                IconBubble(systemName: "lock.open", tint: Theme.amber, size: 28)
                Text(L("Для полного сканирования включи «Полный доступ к диску» для ScreenWiper."))
                    .font(Theme.label(12.5))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button(L("Открыть настройки")) {
                    if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                        NSWorkspace.shared.open(u)
                    }
                }
                .buttonStyle(InkButton(kind: .outline))
                Button { hidden = true } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
            }
            .card(padding: 12, radius: 16)
            .padding(.horizontal, 28)
            .padding(.bottom, 14)
        }
    }
}

// MARK: - Список с предпросмотром и эффектом

struct CleanListView: View {
    @ObservedObject var model: ScanModel
    let title: String
    let subtitle: String
    /// Дополнительный блок под заголовком (например, сводка «Системных данных»).
    var extra: AnyView? = nil
    @State private var showSummary = false

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: title, subtitle: subtitle) {
                Button { model.scan() } label: {
                    Label(model.hasScanned ? L("Пересканировать") : L("Сканировать"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(InkButton(kind: model.hasScanned ? .outline : .primary))
                .keyboardShortcut("r")
                .disabled(model.isBusy)
            }

            if let extra { extra }

            if let s = model.status {
                HStack(spacing: 10) {
                    Image(systemName: "info.circle").foregroundStyle(Theme.accent)
                    Text(s)
                        .font(Theme.label(12.5))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.mintSoft))
                .padding(.horizontal, 28)
                .padding(.bottom, 10)
            }

            if model.isBusy {
                if model.isScanning {
                    ScanBusyView(text: L("Сканирую…"), detail: model.progress) { model.cancelScan() }
                } else {
                    BusyView(text: L("Работаю…"))
                }
            } else if model.items.isEmpty {
                EmptyState(text: model.hasScanned ? L("Чисто — нажми, чтобы проверить ещё раз") : L("Нажми, чтобы сканировать"),
                           icon: model.hasScanned ? "checkmark.seal" : "magnifyingglass",
                           button: model.hasScanned ? L("Пересканировать") : L("Сканировать")) { model.scan() }
            } else {
                ScrollView {
                    LazyVStack(spacing: 14) {
                        ForEach(model.categories, id: \.self) { cat in
                            categoryCard(cat)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 6)
                    .padding(.bottom, 12)
                }

                let sel = model.selected
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("ВЫБРАНО · {0}", sel.count))
                            .font(.system(size: 10, weight: .bold, design: .rounded)).tracking(0.8).foregroundStyle(Theme.muted)
                        Text(sel.sizeText).font(Theme.title(22)).foregroundStyle(Theme.ink)
                    }
                    Spacer()
                    Button(model.action == .evict ? L("Что произойдёт и оставить в iCloud…") : L("Что произойдёт и удалить…")) { showSummary = true }
                        .buttonStyle(InkButton(kind: model.action == .evict ? .primary : .danger, large: true))
                        .disabled(sel.isEmpty)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
                .shadow(color: .black.opacity(0.07), radius: 16, x: 0, y: -2)
                .padding(.horizontal, 28)
                .padding(.bottom, 14)
            }
        }
        .sheet(isPresented: $showSummary) { SummarySheet(model: model) }
        .sheet(item: $model.result) { r in ResultSheet(result: r) }
    }

    private func categoryCard(_ cat: String) -> some View {
        let idx = model.indices(in: cat)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(cat).font(Theme.strong(14)).foregroundStyle(Theme.ink)
                Spacer()
                Button(L("все")) { model.setAll(true, category: cat) }.buttonStyle(LinkText())
                Button(L("ничего")) { model.setAll(false, category: cat) }.buttonStyle(LinkText())
                Text("\(idx.count) · \(idx.map { model.items[$0] }.sizeText)")
                    .font(Theme.label(12)).foregroundStyle(Theme.muted).monospacedDigit()
                    .padding(.leading, 6)
            }
            .padding(.bottom, 8)
            ForEach(idx, id: \.self) { i in
                let it = model.items[i]
                Rectangle().fill(Theme.hair).frame(height: 0.5)
                ItemRow(item: $model.items[i]) { model.exclude(it) }
            }
        }
        .card(padding: 16)
    }
}

struct ItemRow: View {
    @Binding var item: CleanItem
    var onExclude: (() -> Void)? = nil
    @State private var hover = false

    var body: some View {
        Toggle(isOn: $item.selected) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title).font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(Theme.ink).lineLimit(1)
                    Text(hover ? FS.prettyPath(item.url) : item.effect)
                        .font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 8)
                RecoveryBadge(recovery: item.recovery)
                RiskBadge(risk: item.risk)
                Text([item].sizeText)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink)
                    .monospacedDigit()
                    .frame(minWidth: 86, alignment: .trailing)
            }
            .padding(.vertical, 8)
        }
        .toggleStyle(InkCheckbox())
        .onHover { hover = $0 }
        .help(FS.prettyPath(item.url) + "\n" + item.effect)
        .contextMenu {
            Button(L("Открыть")) { NSWorkspace.shared.open(item.url) }
            Button(L("Показать в Finder")) { revealInFinder(item.url) }
            if let onExclude {
                Divider()
                Button(L("Никогда не трогать")) { onExclude() }
            }
        }
    }
}

struct RiskBadge: View {
    let risk: Risk
    var body: some View {
        switch risk {
        case .safe: Pill(text: L(risk.rawValue))
        case .caution: Pill(text: L(risk.rawValue), fg: Theme.amber, bg: Theme.amberSoft)
        case .review: Pill(text: L(risk.rawValue), fg: Theme.danger, bg: Theme.dangerSoft)
        }
    }
}

// MARK: - «Что произойдёт» перед удалением

struct SummarySheet: View {
    @ObservedObject var model: ScanModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let sel = model.selected
        let groups = Dictionary(grouping: sel, by: \.category).sorted { $0.value.totalSize > $1.value.totalSize }
        let risky = sel.filter { $0.risk != .safe }
        let permanent = sel.filter { $0.recovery == .gone }

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L("Что произойдёт")).font(Theme.title(24)).foregroundStyle(Theme.ink)
                    Text(model.action == .evict
                         ? L("Оставить только в iCloud: {0} объектов · {1}", sel.count, formatBytes(sel.totalSize))
                         : L("В Корзину: {0} объектов · {1}", sel.count, sel.sizeText))
                        .font(Theme.label(13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.muted)
                        .frame(width: 28, height: 28).background(Circle().fill(Theme.mist))
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(groups.enumerated()), id: \.element.key) { n, group in
                        let items = group.value
                        let effects = Array(Set(items.map(\.effect))).sorted()
                        if n > 0 { Rectangle().fill(Theme.hair).frame(height: 0.5) }
                        HStack(alignment: .top, spacing: 12) {
                            IconBubble(systemName: items.contains { $0.risk != .safe } ? "exclamationmark" : "arrow.triangle.2.circlepath",
                                       tint: items.contains { $0.risk != .safe } ? Theme.amber : Theme.accent, size: 26)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(group.key).font(Theme.strong(13)).foregroundStyle(Theme.ink)
                                ForEach(effects.prefix(3), id: \.self) { e in
                                    Text(e).font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if effects.count > 3 {
                                    Text(L("…и ещё {0}", effects.count - 3)).font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                                }
                            }
                            Spacer()
                            Text(items.sizeText)
                                .font(Theme.strong(12.5)).foregroundStyle(Theme.ink).monospacedDigit()
                        }
                        .padding(12)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.mist))
            }

            if !risky.isEmpty || (model.action == .trash && !permanent.isEmpty) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.amber)
                    VStack(alignment: .leading, spacing: 4) {
                        if !risky.isEmpty {
                            Text(L("Среди выбранного {0} пунктов с пометкой «Осторожно» или «Проверь вручную».", risky.count))
                        }
                        if model.action == .trash && !permanent.isEmpty {
                            Text(L("{0} пунктов ({1}) — уникальные данные: после очистки Корзины их не вернуть.", permanent.count, formatBytes(permanent.totalSize)))
                        }
                    }
                    .font(Theme.label(12)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.amberSoft))
            }

            HStack(spacing: 8) {
                Image(systemName: "checkmark.shield").foregroundStyle(Theme.accent)
                Text(model.action == .evict
                     ? L("Файлы останутся в iCloud Drive и в Finder, но перестанут занимать место на Mac. Открыл — скачались заново.")
                     : L("Место освободится после очистки Корзины. До этого всё можно вернуть в разделе «История»."))
                    .font(Theme.label(12)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button(L("Отмена")) { dismiss() }
                    .buttonStyle(InkButton(kind: .outline))
                    .keyboardShortcut(.cancelAction)
                Button {
                    model.performSelected()
                    dismiss()
                } label: {
                    Label(model.action == .evict ? L("Оставить только в iCloud") : L("Переместить в Корзину"),
                          systemImage: model.action == .evict ? "icloud.and.arrow.up" : "trash")
                }
                .buttonStyle(InkButton(kind: model.action == .evict ? .primary : .danger))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(width: 580, height: 540)
        .background(Theme.card)
    }
}

struct UninstallerView: View {
    @State private var apps: [AppInfo] = []
    @State private var trashed: [AppInfo] = []
    @State private var query = ""
    @State private var selection: AppInfo?
    @StateObject private var leftovers = ScanModel(source: L("Деинсталлятор"), deselectPermanent: false, scanner: { [] })

    var filtered: [AppInfo] {
        query.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Приложения")).font(Theme.title(22)).foregroundStyle(Theme.ink)
                    
                    TextField(L("Поиск"), text: $query)
                        .textFieldStyle(.plain)
                        .font(Theme.label(13))
                        .padding(.vertical, 6)
                        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
                        .padding(.top, 8)
                }
                .padding(.horizontal, 20)
                .padding(.top, 40)
                .padding(.bottom, 10)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !trashed.isEmpty && query.isEmpty {
                            Text(L("УЖЕ В КОРЗИНЕ, ОСТАЛИСЬ ХВОСТЫ"))
                                .font(.system(size: 9.5, weight: .medium)).tracking(1)
                                .foregroundStyle(Theme.red)
                                .padding(.leading, 14).padding(.top, 6).padding(.bottom, 4)
                            ForEach(trashed) { app in appRow(app) }
                            Rectangle().fill(Theme.hair).frame(height: 0.5)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                        }
                        ForEach(filtered) { app in appRow(app) }
                    }
                }
            }
            .frame(width: 250)
            .background(Theme.paper)

            Rectangle().fill(Theme.hair).frame(width: 0.5)

            Group {
                if let app = selection {
                    CleanListView(model: leftovers, title: app.name,
                                  subtitle: isTrashed(app)
                                    ? L("{0} — приложение уже в Корзине. Здесь только его хвосты в ~/Library.", app.bundleID)
                                    : L("{0} — приложение и все найденные хвосты в ~/Library.", app.bundleID))
                } else {
                    EmptyState(text: L("Выбери приложение"), icon: "xmark.app")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { reloadApps() }
        .onChange(of: selection) { app in
            guard let app else { return }
            leftovers.items = []
            leftovers.status = nil
            let inTrash = isTrashed(app)
            leftovers.scanner = { AppScanner.leftovers(for: app, includeApp: !inTrash) }
            leftovers.scan()
        }
        .onChange(of: leftovers.isBusy) { busy in if !busy { dropFinishedApp() } }
        // Экран результата показываем до конца, а уже потом убираем удалённое приложение из списка.
        .onChange(of: leftovers.result == nil) { closed in if closed { dropFinishedApp() } }
    }

    private func dropFinishedApp() {
        guard !leftovers.isBusy, leftovers.result == nil, let app = selection, leftovers.hasScanned else { return }
        if !FS.exists(app.url) || (isTrashed(app) && leftovers.items.isEmpty) { selection = nil; reloadApps() }
    }

    @ViewBuilder private func appRow(_ app: AppInfo) -> some View {
        let on = selection == app
        Button { selection = app } label: {
            HStack(spacing: 10) {
                Capsule().fill(on ? Theme.accent : Color.clear).frame(width: 3, height: 20)
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                    .resizable().frame(width: 20, height: 20)
                Text(app.name).font(.system(size: 12.5, weight: on ? .medium : .regular))
                    .foregroundStyle(on ? Theme.ink : Theme.ink.opacity(0.75))
                    .lineLimit(1)
                Spacer()
            }
            .padding(.vertical, 5)
            .padding(.leading, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func isTrashed(_ app: AppInfo) -> Bool { app.url.path.contains("/.Trash/") }

    private func reloadApps() {
        DispatchQueue.global(qos: .userInitiated).async {
            let list = AppScanner.installedApps()
            let inTrash = AppScanner.trashedApps()
            DispatchQueue.main.async {
                apps = list
                trashed = inTrash
                // Переход из «Приложений для Intel»: сразу открыть нужное приложение.
                if let path = UninstallRequest.pending {
                    UninstallRequest.pending = nil
                    if let app = list.first(where: { $0.url.path == path }) { selection = app }
                }
            }
        }
    }
}




struct MenuBarView: View {
    @EnvironmentObject var monitor: SystemMonitor
    @Environment(\.openWindow) private var openWindow
    @AppStorage("appLanguage") private var language = AppLanguage.system.rawValue

    var body: some View {
        Text("CPU: \(Int(monitor.cpu * 100))%")
        Text("RAM: \(formatBytes(Int64(monitor.memUsed))) / \(formatBytes(Int64(monitor.memTotal)))")
        Text(L("Диск свободно: {0}", formatBytes(monitor.diskFree)))
        Divider()
        Button(L("Открыть ScreenWiper")) {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "main")
        }
        Button(L("Протереть экран")) { ScreenWipe.shared.start() }
        Button(L("Выйти")) { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
