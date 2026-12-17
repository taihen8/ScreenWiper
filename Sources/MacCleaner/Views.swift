import SwiftUI
import AppKit

enum Pane: String, CaseIterable, Identifiable {
    case monitor, junk, clutter, dev, large, apps, uninstall, disk, startup, wiper
    var id: String { rawValue }
    var title: String {
        switch self {
        case .monitor: return "Мониторинг"
        case .junk: return "Мусор"
        case .clutter: return "Скриншоты и загрузки"
        case .dev: return "Dev-проекты"
        case .large: return "Большие и старые"
        case .apps: return "Редкие приложения"
        case .uninstall: return "Деинсталлятор"
        case .disk: return "Анализ диска"
        case .startup: return "Автозагрузка"
        case .wiper: return "Desktop Wiper"
        }
    }
    var icon: String {
        switch self {
        case .monitor: return "gauge.with.dots.needle.33percent"
        case .junk: return "trash"
        case .clutter: return "camera.viewfinder"
        case .dev: return "hammer"
        case .large: return "doc.on.doc"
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
    @StateObject private var junk = ScanModel(scanner: JunkScanner.scan)
    @StateObject private var clutter = ScanModel(scanner: ClutterScanner.scan)
    @StateObject private var dev = ScanModel(scanner: DevScanner.scan)
    @StateObject private var large = ScanModel(scanner: LargeFilesScanner.scan)
    @StateObject private var startup = ScanModel(scanner: StartupScanner.scan)
    @StateObject private var wiper = DesktopWiperModel()
    @StateObject private var rareApps = RareAppsModel()

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(pane: $pane)
                .frame(width: 236)
            Rectangle().fill(Theme.hair).frame(width: 0.5)
            VStack(spacing: 0) {
                switch pane {
                case .monitor: MonitorView()
                case .junk:
                    CleanListView(model: junk, title: "Мусор",
                                  subtitle: "Кэши, логи, кэши разработки, временные файлы и хвосты удалённых приложений.")
                case .clutter:
                    CleanListView(model: clutter, title: "Скриншоты и загрузки",
                                  subtitle: "Скриншоты и записи экрана, установщики .dmg / .pkg и старые выгрузки (csv, xlsx, pdf, zip…) в Загрузках и на Рабочем столе.")
                case .dev:
                    CleanListView(model: dev, title: "Dev-проекты",
                                  subtitle: "node_modules, venv, target, .build, Pods и сборки. По умолчанию отмечены проекты, которые не трогали 30+ дней.")
                case .large:
                    CleanListView(model: large, title: "Большие и старые",
                                  subtitle: "Файлы больше 1 ГБ и загрузки старше 90 дней. Ничего не отмечено — решай сам.")
                case .apps: RareAppsView(model: rareApps)
                case .uninstall: UninstallerView()
                case .disk: DiskView()
                case .startup:
                    CleanListView(model: startup, title: "Автозагрузка",
                                  subtitle: "Фоновые агенты из ~/Library/LaunchAgents. Объекты входа — в Системных настройках → Основные.")
                case .wiper: DesktopWiperView(model: wiper)
                }
                FullDiskAccessBanner()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper)
        }
        .background(Theme.paper)
        .ignoresSafeArea()
        .preferredColorScheme(.light)
        .tint(Theme.red)
    }
}

struct Sidebar: View {
    @Binding var pane: Pane

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Logo()
                .padding(.leading, 22)
                .padding(.top, 46)
                .padding(.bottom, 30)
            ForEach(Pane.allCases.filter { $0 != .wiper }) { p in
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
                    .padding(.vertical, 8)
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
            WaveLines(count: 6, amplitude: 9, opacity: 0.7, rise: 0.3)
                .frame(height: 110)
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
                Text("Для полного сканирования включи «Полный доступ к диску» для ScreenWiper.")
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("Открыть настройки") {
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
    @State private var showSummary = false

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: title, subtitle: subtitle) {
                Button(model.hasScanned ? "Пересканировать" : "Сканировать") { model.scan() }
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
                    .overlay(alignment: .leading) { Rectangle().fill(Theme.red).frame(width: 2) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 12)
            }

            if model.isBusy {
                BusyView(text: "Сканирую…")
            } else if model.items.isEmpty {
                EmptyState(text: model.hasScanned ? "Чисто — нажми, чтобы проверить ещё раз" : "Нажми, чтобы сканировать") { model.scan() }
            } else {
                List {
                    ForEach(model.categories, id: \.self) { cat in
                        let idx = model.indices(in: cat)
                        Section {
                            ForEach(idx, id: \.self) { i in
                                ItemRow(item: $model.items[i])
                                    .listRowSeparatorTint(Theme.hair)
                                    .listRowBackground(Theme.paper)
                            }
                        } header: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(cat).font(.system(size: 15, weight: .regular, design: .serif)).foregroundStyle(Theme.ink)
                                Text("\(idx.count) · \(formatBytes(idx.map { model.items[$0] }.totalSize))")
                                    .font(Theme.label(11)).foregroundStyle(Theme.muted)
                                Spacer()
                                Button("все") { model.setAll(true, category: cat) }.buttonStyle(LinkText())
                                Button("ничего") { model.setAll(false, category: cat) }.buttonStyle(LinkText())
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
                        Text("ВЫБРАНО · \(sel.count)").font(.system(size: 10, weight: .medium)).tracking(1.2).foregroundStyle(Theme.muted)
                        Text(formatBytes(sel.totalSize)).font(Theme.title(24)).foregroundStyle(Theme.ink)
                    }
                    Spacer()
                    Button("Что произойдёт и удалить…") { showSummary = true }
                        .buttonStyle(InkButton(kind: .danger))
                        .disabled(sel.isEmpty)
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 14)
                .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
            }
        }
        .sheet(isPresented: $showSummary) { SummarySheet(model: model) }
    }
}

struct ItemRow: View {
    @Binding var item: CleanItem

    var body: some View {
        Toggle(isOn: $item.selected) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(item.title).font(.system(size: 13)).foregroundStyle(Theme.ink).lineLimit(1)
                    RiskBadge(risk: item.risk)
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
            Button("Открыть") { NSWorkspace.shared.open(item.url) }
            Button("Показать в Finder") { revealInFinder(item.url) }
        }
    }
}

struct RiskBadge: View {
    let risk: Risk
    var body: some View {
        let fill: Color = risk == .review ? Theme.red : Color.clear
        let fg: Color = risk == .review ? .white : (risk == .caution ? Theme.red : Theme.muted)
        let border: Color = risk == .safe ? Theme.hair : Theme.red
        Text(risk.rawValue.uppercased())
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
                    Text("Что произойдёт").font(Theme.title(28)).foregroundStyle(Theme.ink)
                    Rectangle().fill(Theme.red).frame(width: 28, height: 1)
                    Text("В Корзину: \(sel.count) объектов · \(formatBytes(sel.totalSize))")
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
                                Text("…и ещё \(effects.count - 4)").font(Theme.label(11.5)).foregroundStyle(Theme.muted)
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
                    Text("Среди выбранного \(risky.count) пунктов с пометкой «Осторожно» или «Проверь вручную».")
                        .font(Theme.label(12)).foregroundStyle(Theme.red)
                }
                Text("Место освободится после очистки Корзины. До этого всё можно вернуть.")
                    .font(Theme.label(12)).foregroundStyle(Theme.muted)
                HStack {
                    Spacer()
                    Button("Отмена") { dismiss() }
                        .buttonStyle(InkButton(kind: .outline))
                        .keyboardShortcut(.cancelAction)
                    Button("Переместить в Корзину") {
                        model.trashSelected()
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
        .preferredColorScheme(.light)
    }
}

// MARK: - Деинсталлятор

struct UninstallerView: View {
    @State private var apps: [AppInfo] = []
    @State private var query = ""
    @State private var selection: AppInfo?
    @StateObject private var leftovers = ScanModel(scanner: { [] })

    var filtered: [AppInfo] {
        query.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Приложения").font(Theme.title(22)).foregroundStyle(Theme.ink)
                    Rectangle().fill(Theme.red).frame(width: 22, height: 1)
                    TextField("Поиск", text: $query)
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
                        ForEach(filtered) { app in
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
                    }
                }
            }
            .frame(width: 250)
            .background(Theme.paper)

            Rectangle().fill(Theme.hair).frame(width: 0.5)

            Group {
                if let app = selection {
                    CleanListView(model: leftovers, title: app.name,
                                  subtitle: "\(app.bundleID) — приложение и все найденные хвосты в ~/Library.")
                } else {
                    EmptyState(text: "Выбери приложение")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { reloadApps() }
        .onChange(of: selection) { app in
            guard let app else { return }
            leftovers.items = []
            leftovers.status = nil
            leftovers.scanner = { AppScanner.leftovers(for: app) }
            leftovers.scan()
        }
        .onChange(of: leftovers.isBusy) { busy in
            if !busy, let app = selection, !FS.exists(app.url) { selection = nil; reloadApps() }
        }
    }

    private func reloadApps() {
        DispatchQueue.global(qos: .userInitiated).async {
            let list = AppScanner.installedApps()
            DispatchQueue.main.async { apps = list }
        }
    }
}

// MARK: - Анализ диска

struct DiskView: View {
    @StateObject private var model = DiskModel()

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Анализ диска", subtitle: FS.prettyPath(model.current)) {
                HStack(spacing: 8) {
                    Button { model.back() } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(InkButton(kind: .outline))
                        .disabled(model.path.count <= 1)
                    Button("Домой") { model.setRoot(FS.home) }
                        .buttonStyle(InkButton(kind: .outline))
                    Button("Папка…") {
                        let p = NSOpenPanel()
                        p.canChooseDirectories = true
                        p.canChooseFiles = false
                        if p.runModal() == .OK, let u = p.url { model.setRoot(u) }
                    }
                    .buttonStyle(InkButton(kind: .primary))
                }
            }

            if model.loading {
                BusyView(text: "Считаю размеры…")
            } else {
                let maxSize = max(model.entries.first?.size ?? 1, 1)
                List(model.entries) { e in
                    HStack(spacing: 12) {
                        Image(systemName: e.isDir ? "folder" : "doc")
                            .font(.system(size: 12, weight: .light))
                            .foregroundStyle(e.isDir ? Theme.ink : Theme.muted)
                            .frame(width: 16)
                        Text(e.url.lastPathComponent).font(.system(size: 13)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer()
                        ThinBar(value: Double(e.size) / Double(maxSize), color: Theme.red, height: 1.5)
                            .frame(width: 180)
                        Text(formatBytes(e.size))
                            .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.ink)
                            .frame(width: 90, alignment: .trailing)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { if e.isDir { model.open(e.url) } }
                    .contextMenu { Button("Показать в Finder") { revealInFinder(e.url) } }
                    .listRowSeparatorTint(Theme.hair)
                    .listRowBackground(Theme.paper)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)

                Text("Двойной клик — открыть папку · правый клик — показать в Finder")
                    .font(Theme.label(11)).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 32).padding(.vertical, 10)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
            }
        }
        .onAppear { if model.entries.isEmpty { model.load() } }
    }
}

// MARK: - Мониторинг

struct MonitorView: View {
    @EnvironmentObject var monitor: SystemMonitor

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

            VStack(alignment: .leading, spacing: 34) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Мониторинг").font(Theme.title(30)).foregroundStyle(Theme.ink)
                    Rectangle().fill(Theme.red).frame(width: 28, height: 1)
                }
                Meter(title: "ПРОЦЕССОР", big: "\(Int(monitor.cpu * 100))%", detail: "", value: monitor.cpu)
                Meter(title: "ПАМЯТЬ", big: "\(Int(monitor.memFraction * 100))%",
                      detail: "\(formatBytes(Int64(monitor.memUsed))) из \(formatBytes(Int64(monitor.memTotal)))",
                      value: monitor.memFraction)
                Meter(title: "ДИСК", big: formatBytes(monitor.diskFree),
                      detail: "свободно из \(formatBytes(monitor.diskTotal))",
                      value: monitor.diskFraction)
            }
            .padding(.horizontal, 32)
            .padding(.top, 40)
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

    var body: some View {
        Text("CPU: \(Int(monitor.cpu * 100))%")
        Text("RAM: \(formatBytes(Int64(monitor.memUsed))) / \(formatBytes(Int64(monitor.memTotal)))")
        Text("Диск свободно: \(formatBytes(monitor.diskFree))")
        Divider()
        Button("Открыть ScreenWiper") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "main")
        }
        Button("Выйти") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
