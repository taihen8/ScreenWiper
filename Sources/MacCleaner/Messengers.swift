import Foundation
import AppKit

// MARK: - Мессенджеры: кэш и медиа Telegram, WhatsApp, Slack, Discord и других
//
// Кэш отмечен сразу (приложение создаст его заново). Медиа из чатов — «Проверь вручную»:
// в Telegram оно лежит в облаке и скачается снова, в WhatsApp может быть единственной копией.

enum Messengers {
    /// Папки в ~/Library/Caches, которые показываются здесь, а не в «Мусоре».
    static let cacheFolderNames: Set<String> = [
        "ru.keepcoder.telegram", "com.tdesktop.telegram", "org.telegram.desktop",
        "net.whatsapp.whatsapp", "com.tinyspeck.slackmacgap", "com.hnc.discord",
        "com.viber.osx", "org.whispersystems.signal-desktop", "com.microsoft.teams2",
    ]

    static let electronCaches = ["Cache", "Code Cache", "GPUCache", "Service Worker/CacheStorage",
                                 "DawnCache", "DawnGraphiteCache", "DawnWebGPUCache"]

    enum Kind { case cache, cloudMedia, localMedia }

    static func scan() -> [CleanItem] {
        var out: [CleanItem] = []
        let h = FS.home

        func running(_ ids: [String]) -> Bool {
            ids.contains { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
        }

        func add(_ url: URL, _ title: String, app: String, ids: [String], _ kind: Kind, min: Int64 = 5_000_000) {
            guard !ScanProgress.isCancelled, FS.exists(url) else { return }
            ScanProgress.report(L("{0}: {1}", app, title))
            let size = FS.size(of: url)
            guard size >= min else { return }
            let isRunning = running(ids)
            let closeFirst = isRunning ? L(" Сейчас {0} запущен — закрой его перед очисткой, иначе можно повредить его базу.", app) : ""
            let effect: String
            let risk: Risk
            let selected: Bool
            let recovery: Recovery
            switch kind {
            case .cache:
                effect = L("Кэш {0}: картинки, превью, временные файлы. Переписка и настройки не затрагиваются, кэш создастся заново.", app) + closeFirst
                risk = isRunning ? .caution : .safe
                selected = !isRunning
                recovery = .rebuilds
            case .cloudMedia:
                effect = L("Фото, видео и файлы из чатов {0}, сохранённые на Mac. Они остаются в облаке и скачаются снова, когда откроешь чат. Исключение — секретные чаты и удалённые сообщения.", app) + closeFirst
                risk = .review
                selected = false
                recovery = .redownload
            case .localMedia:
                effect = L("Фото, видео и документы из чатов {0}. Они могут храниться только на этом Mac — без резервной копии их не вернуть.", app) + closeFirst
                risk = .review
                selected = false
                recovery = .gone
            }
            out.append(CleanItem(url: url, title: title, size: size, category: app, effect: effect,
                                 risk: risk, selected: selected, recovery: recovery))
        }

        func electron(_ base: URL, app: String, ids: [String]) {
            guard FS.exists(base) else { return }
            for c in electronCaches {
                add(base.appendingPathComponent(c), L("Кэш · {0}", c), app: app, ids: ids, .cache, min: 1_000_000)
            }
        }

        func libraryCache(_ id: String, app: String, ids: [String]) {
            add(FS.lib("Caches").appendingPathComponent(id), L("Кэш приложения"), app: app, ids: ids, .cache, min: 1_000_000)
        }

        // Telegram для macOS (ru.keepcoder.Telegram): медиа в Group Containers, по папке на аккаунт
        let tg = ["ru.keepcoder.Telegram"]
        let tgGroup = FS.lib("Group Containers/6N38VWS5BX.ru.keepcoder.Telegram")
        for channel in FS.children(tgGroup) where FS.isDir(channel) {
            for account in FS.children(channel) where account.lastPathComponent.hasPrefix("account-") {
                add(account.appendingPathComponent("postbox/media"),
                    L("Медиа из чатов ({0})", account.lastPathComponent), app: "Telegram", ids: tg, .cloudMedia)
            }
        }
        libraryCache("ru.keepcoder.Telegram", app: "Telegram", ids: tg)

        // Telegram Desktop (обычная и из App Store)
        let td = ["com.tdesktop.Telegram", "org.telegram.desktop"]
        for base in [FS.lib("Application Support/Telegram Desktop/tdata"),
                     FS.lib("Containers/org.telegram.desktop/Data/Library/Application Support/Telegram Desktop/tdata")] {
            add(base.appendingPathComponent("user_data"), L("Медиа из чатов"), app: "Telegram Desktop", ids: td, .cloudMedia)
            add(base.appendingPathComponent("emoji"), L("Эмодзи и стикеры"), app: "Telegram Desktop", ids: td, .cache, min: 1_000_000)
        }
        libraryCache("com.tdesktop.Telegram", app: "Telegram Desktop", ids: td)

        // WhatsApp: нативное приложение хранит медиа только локально
        let wa = ["net.whatsapp.WhatsApp", "desktop.WhatsApp"]
        add(FS.lib("Group Containers/group.net.whatsapp.WhatsApp.shared/Message/Media"),
            L("Медиа из чатов"), app: "WhatsApp", ids: wa, .localMedia)
        add(FS.lib("Containers/net.whatsapp.WhatsApp/Data/Library/Caches"),
            L("Кэш приложения"), app: "WhatsApp", ids: wa, .cache, min: 1_000_000)
        electron(FS.lib("Application Support/WhatsApp"), app: "WhatsApp", ids: wa)

        // Slack (с сайта и из App Store)
        let slack = ["com.tinyspeck.slackmacgap"]
        electron(FS.lib("Application Support/Slack"), app: "Slack", ids: slack)
        electron(FS.lib("Containers/com.tinyspeck.slackmacgap/Data/Library/Application Support/Slack"), app: "Slack", ids: slack)
        libraryCache("com.tinyspeck.slackmacgap", app: "Slack", ids: slack)

        // Discord
        let discord = ["com.hnc.Discord"]
        electron(FS.lib("Application Support/discord"), app: "Discord", ids: discord)
        libraryCache("com.hnc.Discord", app: "Discord", ids: discord)

        // Signal: вложения хранятся только локально, поэтому трогаем только кэш
        let signal = ["org.whispersystems.signal-desktop"]
        electron(FS.lib("Application Support/Signal"), app: "Signal", ids: signal)

        // Microsoft Teams (новый)
        let teams = ["com.microsoft.teams2"]
        add(FS.lib("Containers/com.microsoft.teams2/Data/Library/Caches"),
            L("Кэш приложения"), app: "Microsoft Teams", ids: teams, .cache, min: 1_000_000)

        // Viber
        libraryCache("com.viber.osx", app: "Viber", ids: ["com.viber.osx"])

        return out
    }
}
