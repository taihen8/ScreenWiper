import SwiftUI
import AppKit

// MARK: - Системные данные: из чего они складываются и что можно безопасно убрать

extension Notification.Name {
    /// Перейти в другой раздел. object — Pane.rawValue.
    static let screenWiperNavigate = Notification.Name("ScreenWiper.navigate")
}

func navigate(to pane: Pane) {
    NotificationCenter.default.post(name: .screenWiperNavigate, object: pane.rawValue)
}

/// То, что удаляется через Корзину: бэкапы iPhone, прошивки, вложения Почты.
enum SystemDataScanner {
    static var backupRoot: URL { FS.lib("Application Support/MobileSync/Backup") }

    struct Backup {
        let url: URL
        let device: String
        let deviceKey: String
        let date: Date?
        let encrypted: Bool
    }

    static func backups() -> [Backup] {
        FS.children(backupRoot).filter { FS.isDir($0) }.map { dir in
            let info = NSDictionary(contentsOf: dir.appendingPathComponent("Info.plist"))
            let manifest = NSDictionary(contentsOf: dir.appendingPathComponent("Manifest.plist"))
            let name = (info?["Device Name"] as? String)
                ?? (info?["Display Name"] as? String)
                ?? (info?["Product Name"] as? String)
                ?? dir.lastPathComponent
            let key = (info?["Target Identifier"] as? String)
                ?? (info?["Unique Identifier"] as? String)
                ?? String(dir.lastPathComponent.split(separator: "-").first ?? Substring(dir.lastPathComponent))
            let date = (info?["Last Backup Date"] as? Date) ?? FS.modified(dir)
            let encrypted = (manifest?["IsEncrypted"] as? Bool) ?? false
            return Backup(url: dir, device: name, deviceKey: key.lowercased(), date: date, encrypted: encrypted)
        }
    }

    static func scan() -> [CleanItem] {
        var out: [CleanItem] = []
        let df = DateFormatter()
        df.locale = appLocale
        df.dateStyle = .medium
        df.timeStyle = .none
        let category = L("Бэкапы iPhone и iPad")

        // 1. Бэкапы: по одному пункту, самый свежий у каждого устройства помечен отдельно
        ScanProgress.report(L("Бэкапы iPhone и iPad"))
        let all = backups()
        let latest: [String: Date] = Dictionary(grouping: all, by: \.deviceKey)
            .compactMapValues { $0.compactMap(\.date).max() }
        for b in all {
            if ScanProgress.isCancelled { return out }
            let size = FS.size(of: b.url)
            guard size > 0 else { continue }
            let when = b.date.map { df.string(from: $0) } ?? "?"
            let isLatest = b.date == nil || b.date == latest[b.deviceKey]
            var effect = isLatest
                ? L("Последний бэкап этого устройства. Удаляй, только если устройство продано или у него есть копия в iCloud.")
                : L("Старый бэкап: у этого устройства есть более новый от {0}.", latest[b.deviceKey].map { df.string(from: $0) } ?? "?")
            if b.encrypted { effect += L(" Зашифрован: в нём сохранены пароли и данные «Здоровья».") }
            out.append(CleanItem(url: b.url, title: "\(b.device) · \(when)", size: size, category: category,
                                 effect: effect, risk: isLatest ? .review : .caution, selected: false, recovery: .gone))
        }

        // 2. Скачанные прошивки iPhone/iPad — Finder скачает снова, если понадобится
        for kind in ["iPhone", "iPad", "iPod"] {
            let u = FS.lib("iTunes/\(kind) Software Updates")
            guard FS.exists(u) else { continue }
            let size = FS.size(of: u)
            guard size > 10_000_000 else { continue }
            out.append(CleanItem(url: u, title: L("Прошивки {0}", kind), size: size, category: L("Обновления iOS"),
                                 effect: L("Скачанные файлы обновлений для восстановления устройства. Finder скачает их снова, если понадобится."),
                                 risk: .safe, selected: true, recovery: .redownload))
        }

        // 3. Вложения, которые Почта сохранила при открытии
        let mail = FS.lib("Containers/com.apple.mail/Data/Library/Mail Downloads")
        if FS.exists(mail) {
            ScanProgress.report(L("Вложения Почты"))
            let size = FS.size(of: mail)
            if size > 10_000_000 {
                out.append(CleanItem(url: mail, title: "Mail Downloads", size: size, category: L("Вложения Почты"),
                                     effect: L("Копии вложений, которые ты открывал в Почте. Сами письма и вложения на сервере не трогаются."),
                                     risk: .safe, selected: true, recovery: .redownload))
            }
        }
        return out
    }
}

// MARK: - Сводка: что показываем, но не удаляем сами

struct SystemDataSummary {
    var snapshots: [String] = []
    var swapUsed: Int64 = 0
    var caches: Int64 = 0
    var logs: Int64 = 0
    var simulators: Int64 = 0
    var docker: Int64 = 0
}

final class SystemDataModel: ObservableObject {
    @Published var summary: SystemDataSummary?
    @Published var loading = false
    @Published var message: String?

    func load() {
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            var s = SystemDataSummary()
            s.snapshots = Self.localSnapshots()
            s.swapUsed = Self.swapUsed()
            s.caches = FS.size(of: FS.lib("Caches"))
            s.logs = FS.size(of: FS.lib("Logs"))
            s.simulators = FS.size(of: FS.lib("Developer/CoreSimulator/Devices"))
            s.docker = FS.size(of: FS.lib("Containers/com.docker.docker/Data/vms"))
            DispatchQueue.main.async {
                self.summary = s
                self.loading = false
            }
        }
    }

    /// Локальные снимки Time Machine на системном диске.
    static func localSnapshots() -> [String] {
        let out = run("/usr/bin/tmutil", ["listlocalsnapshots", "/"]) ?? ""
        return out.split(separator: "\n").map(String.init).filter { $0.contains("com.apple.TimeMachine") }
    }

    static func swapUsed() -> Int64 {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return 0 }
        return Int64(usage.xsu_used)
    }

    static func run(_ tool: String, _ args: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8)
    }

    /// Удаляет локальные снимки Time Machine. Нужен пароль администратора — macOS спросит его сама.
    func deleteSnapshots() {
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let src = "do shell script \"/usr/bin/tmutil deletelocalsnapshots /\" with administrator privileges"
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
            let left = Self.localSnapshots()
            DispatchQueue.main.async {
                if let err, (err[NSAppleScript.errorNumber] as? Int) == -128 {
                    self.message = L("Отменено — снимки не тронуты.")
                } else if err != nil && !left.isEmpty {
                    self.message = L("Не удалось удалить снимки: {0}", (err?[NSAppleScript.errorMessage] as? String) ?? "?")
                } else {
                    self.message = L("Локальные снимки Time Machine удалены. Резервные копии на внешнем диске не затронуты.")
                }
                self.load()
            }
        }
    }
}

/// Блок над списком в разделе «Системные данные».
struct SystemDataHeader: View {
    @ObservedObject var model: SystemDataModel
    @State private var confirmSnapshots = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("macOS относит к «Системным данным» всё, что не попало в другие категории. Здесь то, что можно найти и безопасно убрать. Сумма будет меньше, чем в Настройках: файл подкачки, служебные тома APFS и кэши самой системы macOS не даёт ни посчитать, ни удалить, она управляет ими сама."))
                .font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            if let s = model.summary {
                VStack(spacing: 0) {
                    row(L("Локальные снимки Time Machine"),
                        value: s.snapshots.isEmpty ? L("нет") : L("{0} шт.", s.snapshots.count),
                        note: L("macOS делает их каждый час и сама удаляет, когда не хватает места. Размер система не сообщает."),
                        recovery: .rebuilds) {
                        if !s.snapshots.isEmpty {
                            Button(L("Удалить снимки…")) { confirmSnapshots = true }.buttonStyle(LinkText())
                        }
                    }
                    row(L("Кэши и логи"), value: formatBytes(s.caches + s.logs),
                        note: L("Безопасная часть уже в разделе «Мусор»."), recovery: .rebuilds) {
                        Button(L("Открыть «Мусор»")) { navigate(to: .junk) }.buttonStyle(LinkText())
                    }
                    if s.swapUsed > 0 {
                        row(L("Файл подкачки"), value: formatBytes(s.swapUsed),
                            note: L("Память, вынесенная на диск. Освободится после перезагрузки, удалять вручную нельзя."),
                            recovery: .rebuilds) { EmptyView() }
                    }
                    if s.simulators > 100_000_000 {
                        row(L("Симуляторы Xcode"), value: formatBytes(s.simulators),
                            note: L("Удаляй ненужные в Xcode → Settings → Components или командой xcrun simctl delete unavailable."),
                            recovery: .redownload) {
                            Button(L("Показать")) { revealInFinder(FS.lib("Developer/CoreSimulator/Devices")) }.buttonStyle(LinkText())
                        }
                    }
                    if s.docker > 100_000_000 {
                        row("Docker", value: formatBytes(s.docker),
                            note: L("Образы и контейнеры Docker. Чисти в самом Docker (Troubleshoot → Clean / Purge data) или командой docker system prune."),
                            recovery: .redownload) { EmptyView() }
                    }
                }
                .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
            } else {
                Text(model.loading ? L("Считаю…") : "").font(Theme.label(11)).foregroundStyle(Theme.muted)
            }

            if let m = model.message {
                Text(m).font(Theme.label(12.5)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 16)
        .padding(.horizontal, 28)
        .padding(.bottom, 12)
        .onAppear { if model.summary == nil { model.load() } }
        .confirmationDialog(L("Удалить локальные снимки Time Machine?"), isPresented: $confirmSnapshots) {
            Button(L("Удалить снимки"), role: .destructive) { model.deleteSnapshots() }
            Button(L("Отмена"), role: .cancel) {}
        } message: {
            Text(L("Снимки нужны, чтобы вернуть файл без внешнего диска. Резервные копии на внешнем диске не пострадают, а новые снимки macOS начнёт делать снова. Понадобится пароль администратора."))
        }
    }

    @ViewBuilder
    private func row<Action: View>(_ title: String, value: String, note: String, recovery: Recovery,
                                   @ViewBuilder action: () -> Action) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(title).font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(Theme.ink)
                    RecoveryBadge(recovery: recovery)
                }
                Text(note).font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            action()
            Text(value).font(Theme.strong(12.5)).foregroundStyle(Theme.ink).monospacedDigit()
                .frame(width: 90, alignment: .trailing)
        }
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
    }
}
