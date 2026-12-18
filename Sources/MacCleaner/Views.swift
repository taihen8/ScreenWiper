import SwiftUI
import AppKit

enum Pane: String, CaseIterable, Identifiable {
    case monitor, junk, systemData, messengers, clutter, dev, large, duplicates, icloud, apps, uninstall, disk, startup, history, wiper
    var id: String { rawValue }
    var title: String {
        switch self {
        case .monitor: return L("Мониторинг")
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
        case .uninstall: return L("Деинсталлятор")
        case .disk: return L("Карта диска")
        case .startup: return L("Автозагрузка")
        case .wiper: return "Desktop Wiper"
        }
    }
    var icon: String {
        switch self {
        case .monitor: return "gauge.with.dots.needle.33percent"
        case .junk: return "trash"
        case .systemData: return "internaldrive"
        case .messengers: return "bubble.left.and.bubble.right"
        case .clutter: return "camera.viewfinder"
        case .dev: return "hammer"
        case .large: return "doc.on.doc"
        case .duplicates: return "square.on.square"
        case .icloud: return "icloud.and.arrow.down"
        case .history: return "clock.arrow.circlepath"
        case .apps: return "square.grid.2x2"
        case .uninstall: return "xmark.app"
        case .disk: return "chart.pie"
        case .startup: return "power"
        case .wiper: return "wand.and.rays"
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
    @AppStorage("appLanguage") private var language = AppLanguage.system.rawValue
    @AppStorage("appTheme") private var theme = AppTheme.system.rawValue

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(pane: $pane)
                .frame(width: 236)
            Rectangle().fill(Theme.hair).frame(width: 0.5)
            VStack(spacing: 0) {
                switch pane {
                case .monitor: MonitorView(check: fullCheck)
                case .junk:
                    CleanListView(model: junk, title: L("Мусор"),
                                  subtitle: L("Кэши, логи, кэши разработки, временные файлы и хвосты удалённых приложений."))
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
                case .uninstall: UninstallerView()
                case .disk: DiskView()
                case .startup:
                    CleanListView(model: startup, title: L("Автозагрузка"),
                                  subtitle: L("Фоновые агенты из ~/Library/LaunchAgents. Объекты входа — в Системных настройках → Основные."))
                case .wiper: DesktopWiperView(model: wiper)
                }
                FullDiskAccessBanner()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper)
        }
        .background(Theme.paper)
        .ignoresSafeArea()
        .tint(Theme.red)
        .id(language)   // смена языка — перерисовать весь интерфейс
        .onAppear {
            (AppTheme(rawValue: theme) ?? .system).apply()
            if fullCheck.sections.isEmpty {
                fullCheck.sections = [
                    .init(pane: .junk, model: junk), .init(pane: .systemData, model: systemData),
                    .init(pane: .messengers, model: messengers), .init(pane: .clutter, model: clutter),
                    .init(pane: .dev, model: dev), .init(pane: .duplicates, model: duplicates),
                    .init(pane: .icloud, model: icloud),
                ]
            }
        }
        .onChange(of: theme) { t in (AppTheme(rawValue: t) ?? .system).apply() }
        .onReceive(NotificationCenter.default.publisher(for: .screenWiperNavigate)) { note in
            if let raw = note.object as? String, let p = Pane(rawValue: raw) { pane = p }
        }
    }
}

struct Sidebar: View {
    @Binding var pane: Pane
    @State private var showSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Logo()
                .padding(.leading, 22)
                .padding(.top, 46)
                .padding(.bottom, 30)
            ForEach(Pane.allCases.filter { $0 != .wiper && $0 != .history }) { p in
                let on = pane == p
                Button { pane = p } label: {
                    HStack(spacing: 12) {
                        Rectangle().fill(on ? Theme.red : Color.clear).frame(width: 2, height: 18)
                        Image(systemName: p.icon)
                            .font(.system(size: 12, weight: .light))
                            .frame(width: 16)
                        Text(p.title)
                            .font(.system(size: 13, weight: on ? .medium : .regular))
                        Spacer()
                    }
                    .foregroundStyle(on ? Theme.ink : Theme.muted)
                    .padding(.vertical, 6)
                    .padding(.leading, 20)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            // Desktop Wiper — в самом низу списка, с красным акцентом
            Rectangle().fill(Theme.hair).frame(height: 0.5)
                .padding(.horizontal, 20).padding(.vertical, 10)
            let wOn = pane == .wiper
            Button { pane = .wiper } label: {
                HStack(spacing: 12) {
                    Rectangle().fill(Theme.red).frame(width: 2, height: 18).opacity(wOn ? 1 : 0.35)
                    Image(systemName: Pane.wiper.icon)
                        .font(.system(size: 12, weight: wOn ? .regular : .light))
                        .frame(width: 16)
                    Text(Pane.wiper.title)
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                }
                .foregroundStyle(Theme.red)
                .padding(.vertical, 8)
                .padding(.leading, 20)
                .background(Theme.red.opacity(wOn ? 0.12 : 0.06))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer()
            let hOn = pane == .history
            Button { pane = .history } label: {
                HStack(spacing: 12) {
                    Image(systemName: Pane.history.icon).font(.system(size: 12, weight: .light)).frame(width: 16)
                    Text(Pane.history.title).font(.system(size: 13, weight: hOn ? .medium : .regular))
                    Spacer()
                }
                .foregroundStyle(hOn ? Theme.ink : Theme.muted)
                .padding(.vertical, 7)
                .padding(.leading, 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { showSettings.toggle() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "gearshape").font(.system(size: 12, weight: .light)).frame(width: 16)
                    Text(L("Настройки")).font(.system(size: 13))
                    Spacer()
                }
                .foregroundStyle(Theme.muted)
                .padding(.vertical, 8)
                .padding(.leading, 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showSettings, arrowEdge: .trailing) { SettingsView() }
            WaveLines(count: 6, amplitude: 9, opacity: 0.7, rise: 0.3)
                .frame(height: 56)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.paper)
    }
}

struct FullDiskAccessBanner: View {
    @AppStorage("fdaBannerHidden") private var hidden = false
    var body: some View {
        if !hidden {
            HStack(spacing: 14) {
                Text(L("Для полного сканирования включи «Полный доступ к диску» для ScreenWiper."))
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button(L("Открыть настройки")) {
                    if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                        NSWorkspace.shared.open(u)
                    }
                }
                .buttonStyle(InkButton(kind: .outline))
                Button { hidden = true } label: {
                    Image(systemName: "xmark").font(.system(size: 10)).foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 12)
            .background(Theme.mist)
            .overlay(alignment: .top) { Rectangle().fill(Theme.red).frame(height: 1) }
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
                Button(model.hasScanned ? L("Пересканировать") : L("Сканировать")) { model.scan() }
                    .buttonStyle(InkButton(kind: model.hasScanned ? .outline : .primary))
                    .keyboardShortcut("r")
                    .disabled(model.isBusy)
            }

            if let extra { extra }

            if let s = model.status {
                Text(s)
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) { Rectangle().fill(Theme.red).frame(width: 2) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 12)
            }

            if model.isBusy {
                if model.isScanning {
                    ScanBusyView(text: L("Сканирую…"), detail: model.progress) { model.cancelScan() }
                } else {
                    BusyView(text: L("Работаю…"))
                }
            } else if model.items.isEmpty {
                EmptyState(text: model.hasScanned ? L("Чисто — нажми, чтобы проверить ещё раз") : L("Нажми, чтобы сканировать")) { model.scan() }
            } else {
                List {
                    ForEach(model.categories, id: \.self) { cat in
                        let idx = model.indices(in: cat)
                        Section {
                            ForEach(idx, id: \.self) { i in
                                let it = model.items[i]
                                ItemRow(item: $model.items[i]) { model.exclude(it) }
                                    .listRowSeparatorTint(Theme.hair)
                                    .listRowBackground(Theme.paper)
                            }
                        } header: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(cat).font(.system(size: 15, weight: .regular, design: .serif)).foregroundStyle(Theme.ink)
                                Text("\(idx.count) · \(formatBytes(idx.map { model.items[$0] }.totalSize))")
                                    .font(Theme.label(11)).foregroundStyle(Theme.muted)
                                Spacer()
                                Button(L("все")) { model.setAll(true, category: cat) }.buttonStyle(LinkText())
                                Button(L("ничего")) { model.setAll(false, category: cat) }.buttonStyle(LinkText())
                            }
                            .padding(.top, 14)
                            .padding(.bottom, 4)
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Theme.paper)

                let sel = model.selected
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("ВЫБРАНО · {0}", sel.count)).font(.system(size: 10, weight: .medium)).tracking(1.2).foregroundStyle(Theme.muted)
                        Text(formatBytes(sel.totalSize)).font(Theme.title(24)).foregroundStyle(Theme.ink)
                    }
                    Spacer()
                    Button(model.action == .evict ? L("Что произойдёт и оставить в iCloud…") : L("Что произойдёт и удалить…")) { showSummary = true }
                        .buttonStyle(InkButton(kind: .danger))
                        .disabled(sel.isEmpty)
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 14)
                .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
            }
        }
        .sheet(isPresented: $showSummary) { SummarySheet(model: model) }
        .sheet(item: $model.result) { r in ResultSheet(result: r) }
    }
}

struct ItemRow: View {
    @Binding var item: CleanItem
    var onExclude: (() -> Void)? = nil

    var body: some View {
        Toggle(isOn: $item.selected) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.title).font(.system(size: 13)).foregroundStyle(Theme.ink).lineLimit(1)
                    RiskBadge(risk: item.risk)
                    RecoveryBadge(recovery: item.recovery)
                    Spacer()
                    Text(formatBytes(item.size)).font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.ink)
                }
                Text(FS.prettyPath(item.url))
                    .font(Theme.label(10.5)).foregroundStyle(Theme.muted)
                    .lineLimit(1).truncationMode(.middle)
                Text(item.effect).font(Theme.label(11)).foregroundStyle(Theme.ink.opacity(0.72))
            }
            .padding(.vertical, 5)
        }
        .toggleStyle(InkCheckbox())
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
        let fill: Color = risk == .review ? Theme.red : Color.clear
        let fg: Color = risk == .review ? .white : (risk == .caution ? Theme.red : Theme.muted)
        let border: Color = risk == .safe ? Theme.hair : Theme.red
        Text(L(risk.rawValue).uppercased())
            .font(.system(size: 8.5, weight: .medium))
            .tracking(0.8)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .foregroundStyle(fg)
            .background(fill)
            .overlay(Rectangle().stroke(border, lineWidth: 0.75))
    }
}

struct SummarySheet: View {
    @ObservedObject var model: ScanModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let sel = model.selected
        let groups = Dictionary(grouping: sel, by: \.category).sorted { $0.value.totalSize > $1.value.totalSize }
        let risky = sel.filter { $0.risk != .safe }

        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                WaveLines(count: 5, amplitude: 10, opacity: 0.5, rise: 0.3)
                    .mask(LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing))
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Что произойдёт")).font(Theme.title(28)).foregroundStyle(Theme.ink)
                    Rectangle().fill(Theme.red).frame(width: 28, height: 1)
                    Text(model.action == .evict
                         ? L("Оставить только в iCloud: {0} объектов · {1}", sel.count, formatBytes(sel.totalSize))
                         : L("В Корзину: {0} объектов · {1}", sel.count, formatBytes(sel.totalSize)))
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink)
                }
                .padding(28)
            }
            .frame(height: 130)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.hair).frame(height: 0.5) }

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(groups, id: \.key) { group in
                        let items = group.value
                        let effects = Array(Set(items.map(\.effect))).sorted()
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(group.key).font(.system(size: 14, design: .serif)).foregroundStyle(Theme.ink)
                                Spacer()
                                Text("\(items.count) · \(formatBytes(items.totalSize))")
                                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.muted)
                            }
                            ForEach(effects.prefix(4), id: \.self) { e in
                                Text(e).font(Theme.label(11.5)).foregroundStyle(Theme.ink.opacity(0.7))
                            }
                            if effects.count > 4 {
                                Text(L("…и ещё {0}", effects.count - 4)).font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                            }
                        }
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) { Rectangle().fill(Theme.red.opacity(0.7)).frame(width: 1) }
                    }
                }
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 8) {
                if !risky.isEmpty {
                    Text(L("Среди выбранного {0} пунктов с пометкой «Осторожно» или «Проверь вручную».", risky.count))
                        .font(Theme.label(12)).foregroundStyle(Theme.red)
                }
                let permanent = sel.filter { $0.recovery == .gone }
                if model.action == .trash && !permanent.isEmpty {
                    Text(L("{0} пунктов ({1}) — уникальные данные: после очистки Корзины их не вернуть.", permanent.count, formatBytes(permanent.totalSize)))
                        .font(Theme.label(12)).foregroundStyle(Theme.red)
                }
                Text(model.action == .evict
                     ? L("Файлы останутся в iCloud Drive и в Finder, но перестанут занимать место на Mac. Открыл — скачались заново.")
                     : L("Место освободится после очистки Корзины. До этого всё можно вернуть в разделе «История»."))
                    .font(Theme.label(12)).foregroundStyle(Theme.muted)
                HStack {
                    Spacer()
                    Button(L("Отмена")) { dismiss() }
                        .buttonStyle(InkButton(kind: .outline))
                        .keyboardShortcut(.cancelAction)
                    Button(model.action == .evict ? L("Оставить только в iCloud") : L("Переместить в Корзину")) {
                        model.performSelected()
                        dismiss()
                    }
                    .buttonStyle(InkButton(kind: .danger))
                    .keyboardShortcut(.defaultAction)
                }
                .padding(.top, 6)
            }
            .padding(28)
            .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
        }
        .frame(width: 600, height: 540)
        .background(Theme.paper)
    }
}

// MARK: - Деинсталлятор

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
                    Rectangle().fill(Theme.red).frame(width: 22, height: 1)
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
                    EmptyState(text: L("Выбери приложение"))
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
                Rectangle().fill(on ? Theme.red : Color.clear).frame(width: 2, height: 20)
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
            DispatchQueue.main.async { apps = list; trashed = inTrash }
        }
    }
}

// MARK: - Мониторинг

struct MonitorView: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject var check: FullCheckModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            // солнце и волны
            GeometryReader { g in
                Circle()
                    .fill(Theme.red)
                    .frame(width: 150, height: 150)
                    .position(x: g.size.width - 150, y: 150)
                WaveLines(count: 12, amplitude: 22, opacity: 0.75, lineWidth: 0.9, rise: 0.35)
                    .frame(height: g.size.height * 0.55)
                    .offset(y: g.size.height * 0.45)
            }

            ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Мониторинг")).font(Theme.title(30)).foregroundStyle(Theme.ink)
                    Rectangle().fill(Theme.red).frame(width: 28, height: 1)
                }
                Meter(title: L("ПРОЦЕССОР"), big: "\(Int(monitor.cpu * 100))%", detail: "", value: monitor.cpu)
                Meter(title: L("ПАМЯТЬ"), big: "\(Int(monitor.memFraction * 100))%",
                      detail: L("{0} из {1}", formatBytes(Int64(monitor.memUsed)), formatBytes(Int64(monitor.memTotal))),
                      value: monitor.memFraction)
                Meter(title: L("ДИСК"), big: formatBytes(monitor.diskFree),
                      detail: L("свободно из {0}", formatBytes(monitor.diskTotal)),
                      value: monitor.diskFraction)
                FullCheckPanel(check: check, combined: check.combined)
            }
            .padding(.horizontal, 32)
            .padding(.top, 40)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct Meter: View {
    let title: String
    let big: String
    let detail: String
    let value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 10, weight: .medium)).tracking(1.6).foregroundStyle(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(big).font(Theme.title(38)).foregroundStyle(Theme.ink).monospacedDigit()
                Text(detail).font(Theme.label(12)).foregroundStyle(Theme.muted)
            }
            ThinBar(value: value, color: value > 0.85 ? Theme.red : Theme.ink, height: 1.5)
                .frame(width: 360)
        }
        .padding(.trailing, 18)
        .padding(.vertical, 6)
        .background(Theme.paper.opacity(0.85))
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
        Button(L("Выйти")) { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
