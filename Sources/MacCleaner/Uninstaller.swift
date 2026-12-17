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

    static var locations: [(String, String, Risk)] { [
        ("Application Support", L("Данные приложения (аккаунты, проекты, базы). При переустановке начнёшь с нуля."), .caution),
        ("Containers", L("Песочница приложения со всеми его данными."), .caution),
        ("Group Containers", L("Общие данные приложения и его расширений."), .caution),
        ("Caches", L("Кэш — удаление безопасно."), .safe),
        ("Preferences", L("Файл настроек приложения."), .safe),
        ("Logs", L("Логи приложения."), .safe),
        ("Saved Application State", L("Сохранённое состояние окон."), .safe),
        ("HTTPStorages", L("Cookies и сетевое хранилище приложения."), .safe),
        ("WebKit", L("Веб-данные внутри приложения."), .safe),
        ("LaunchAgents", L("Фоновая служба / автозапуск приложения."), .safe),
    ] }

    /// Приложения, которые уже перетащили в Корзину, а их хвосты остались в ~/Library.
    static func trashedApps() -> [AppInfo] {
        let installed = Set(installedApps().map { $0.bundleID.lowercased() })
        let trash = FS.home.appendingPathComponent(".Trash")
        var out: [AppInfo] = []
        for u in FS.children(trash) where u.pathExtension == "app" {
            guard let id = Bundle(url: u)?.bundleIdentifier, !id.hasPrefix("com.apple."),
                  !installed.contains(id.lowercased()) else { continue }
            let app = AppInfo(url: u, name: u.deletingPathExtension().lastPathComponent, bundleID: id)
            if !leftovers(for: app, includeApp: false).isEmpty { out.append(app) }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func leftovers(for app: AppInfo, includeApp: Bool = true) -> [CleanItem] {
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty
        var out: [CleanItem] = []
        if includeApp { out.append(CleanItem(
            url: app.url, title: app.name + ".app", size: FS.size(of: app.url), category: L("Приложение"),
            effect: L("Приложение будет удалено. Купленные приложения и приложения из App Store можно скачать снова.")
                + (running ? L(" Сейчас оно запущено — закрой его перед удалением.") : ""),
            risk: .safe, selected: true)) }

        let id = app.bundleID.lowercased()
        let name = app.name.lowercased()
        for (loc, effect, risk) in locations {
            for u in FS.children(FS.lib(loc)) {
                let n = u.lastPathComponent.lowercased()
                let stem = (n as NSString).deletingPathExtension
                guard n.contains(id) || stem == name else { continue }
                out.append(CleanItem(url: u, title: u.lastPathComponent, size: FS.size(of: u),
                                     category: L("Хвосты: {0}", loc), effect: effect, risk: risk, selected: true))
            }
        }
        return out
    }
}
