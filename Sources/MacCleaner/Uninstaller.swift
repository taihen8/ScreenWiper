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

    static var locations: [(String, String, Risk, Recovery)] { [
        ("Application Support", L("Данные приложения (аккаунты, проекты, базы). При переустановке начнёшь с нуля."), .caution, .gone),
        ("Containers", L("Песочница приложения со всеми его данными."), .caution, .gone),
        ("Group Containers", L("Общие данные приложения и его расширений."), .caution, .gone),
        ("Caches", L("Кэш — удаление безопасно."), .safe, .rebuilds),
        ("Preferences", L("Файл настроек приложения."), .safe, .gone),
        ("Logs", L("Логи приложения."), .safe, .rebuilds),
        ("Saved Application State", L("Сохранённое состояние окон."), .safe, .rebuilds),
        ("HTTPStorages", L("Cookies и сетевое хранилище приложения."), .safe, .gone),
        ("WebKit", L("Веб-данные внутри приложения."), .safe, .rebuilds),
        ("LaunchAgents", L("Фоновая служба / автозапуск приложения."), .safe, .rebuilds),
    ] }

    /// Насколько уверенно файл в ~/Library принадлежит приложению.
    enum Match { case none, exact, fuzzy }

    /// Точное совпадение — имя равно bundle id (с расширением или суффиксом после точки).
    /// Нечёткое — bundle id где-то в середине имени (общие папки вендора) или совпадение только по имени приложения.
    /// Чистая функция — её проверяют тесты.
    static func match(fileName: String, bundleID: String, appName: String) -> Match {
        let n = fileName.lowercased()
        let id = bundleID.lowercased()
        let name = appName.lowercased()
        guard !id.isEmpty else { return .none }
        let stem = (n as NSString).deletingPathExtension
        if n == id || stem == id || n.hasPrefix(id + ".") { return .exact }
        if n.contains(id) { return .fuzzy }
        if name.count >= 3 && stem == name { return .fuzzy }
        return .none
    }

    /// Приложения, которые уже перетащили в Корзину, а их хвосты остались в ~/Library.
    static func trashedApps() -> [AppInfo] {
        let installed = Set(installedApps().map { $0.bundleID.lowercased() })
        let trash = FS.home.appendingPathComponent(".Trash")
        var out: [AppInfo] = []
        for u in FS.children(trash) where u.pathExtension == "app" {
            guard let id = Bundle(url: u)?.bundleIdentifier, !id.hasPrefix("com.apple."),
                  id != Bundle.main.bundleIdentifier,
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
            risk: .safe, selected: true, recovery: .redownload)) }

        // Чужие bundle id: если имя совпадает и с другим установленным приложением — это общая папка, не отмечаем.
        let ownID = app.bundleID.lowercased()
        let others = installedApps().map { $0.bundleID.lowercased() }.filter { $0 != ownID && !ownID.hasPrefix($0 + ".") }
        for (loc, effect, risk, recovery) in locations {
            for u in FS.children(FS.lib(loc)) {
                let m = match(fileName: u.lastPathComponent, bundleID: app.bundleID, appName: app.name)
                guard m != .none else { continue }
                let n = u.lastPathComponent.lowercased()
                let shared = others.contains { $0.count >= 5 && n.contains($0) }
                let sure = m == .exact && !shared
                var text = effect
                if shared {
                    text += L(" Похоже, этой папкой пользуется и другое установленное приложение.")
                } else if !sure {
                    text += L(" Совпадение только по имени — проверь, что это от этого приложения.")
                }
                out.append(CleanItem(url: u, title: u.lastPathComponent, size: FS.size(of: u),
                                     category: L("Хвосты: {0}", loc), effect: text,
                                     risk: sure ? risk : .review, selected: sure, recovery: recovery))
            }
        }
        return out
    }
}
