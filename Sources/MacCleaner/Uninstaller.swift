import Foundation
import AppKit

struct AppInfo: Identifiable, Hashable {
    var id: String { url.path }
    let url: URL
    let name: String
    let bundleID: String
}

enum AppScanner {
    static func installedApps() -> [AppInfo] {
        var out: [AppInfo] = []
        for root in [URL(fileURLWithPath: "/Applications"), FS.home.appendingPathComponent("Applications")] {
            collect(root, depth: 0, out: &out)
        }
        return out
            .filter { !$0.bundleID.hasPrefix("com.apple.") }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func collect(_ dir: URL, depth: Int, out: inout [AppInfo]) {
        for u in FS.children(dir) {
            if u.pathExtension == "app" {
                if let id = Bundle(url: u)?.bundleIdentifier {
                    out.append(AppInfo(url: u, name: u.deletingPathExtension().lastPathComponent, bundleID: id))
                }
            } else if depth < 1, FS.isDir(u) {
                collect(u, depth: depth + 1, out: &out)
            }
        }
    }

    static let locations: [(String, String, Risk)] = [
        ("Application Support", "Данные приложения (аккаунты, проекты, базы). При переустановке начнёшь с нуля.", .caution),
        ("Containers", "Песочница приложения со всеми его данными.", .caution),
        ("Group Containers", "Общие данные приложения и его расширений.", .caution),
        ("Caches", "Кэш — удаление безопасно.", .safe),
        ("Preferences", "Файл настроек приложения.", .safe),
        ("Logs", "Логи приложения.", .safe),
        ("Saved Application State", "Сохранённое состояние окон.", .safe),
        ("HTTPStorages", "Cookies и сетевое хранилище приложения.", .safe),
        ("WebKit", "Веб-данные внутри приложения.", .safe),
        ("LaunchAgents", "Фоновая служба / автозапуск приложения.", .safe),
    ]

    static func leftovers(for app: AppInfo) -> [CleanItem] {
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty
        var out = [CleanItem(
            url: app.url, title: app.name + ".app", size: FS.size(of: app.url), category: "Приложение",
            effect: "Приложение будет удалено. Купленные приложения и приложения из App Store можно скачать снова."
                + (running ? " Сейчас оно запущено — закрой его перед удалением." : ""),
            risk: .safe, selected: true)]

        let id = app.bundleID.lowercased()
        let name = app.name.lowercased()
        for (loc, effect, risk) in locations {
            for u in FS.children(FS.lib(loc)) {
                let n = u.lastPathComponent.lowercased()
                let stem = (n as NSString).deletingPathExtension
                guard n.contains(id) || stem == name else { continue }
                out.append(CleanItem(url: u, title: u.lastPathComponent, size: FS.size(of: u),
                                     category: "Хвосты: \(loc)", effect: effect, risk: risk, selected: true))
            }
        }
        return out
    }
}
