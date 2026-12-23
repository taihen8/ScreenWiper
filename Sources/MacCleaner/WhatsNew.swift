import SwiftUI

// MARK: - «Что нового»: короткая выжимка из CHANGELOG.md для окна после обновления

/// Главное в каждой версии. Тексты — ключи L(), переводы в LocalizationExtra.swift.
/// Полный список изменений — в CHANGELOG.md, сюда попадает только то, что заметно пользователю.
enum WhatsNew {
    struct Item: Hashable {
        let icon: String
        let title: String
        let text: String
    }

    struct Release: Hashable {
        let version: String
        let items: [Item]
    }

    /// Новые версии сверху.
    static let releases: [Release] = [
        Release(version: "1.4.0", items: [
            Item(icon: "chart.line.uptrend.xyaxis", title: "Что выросло",
                 text: "Показывает, какие папки стали больше с прошлой проверки."),
            Item(icon: "terminal", title: "Следы ИИ-агентов",
                 text: "Старые версии и логи Claude Code, Codex и Cursor. Переписки видны, но никогда не отмечаются сами."),
            Item(icon: "cpu", title: "Приложения для Intel",
                 text: "Какие приложения перестанут запускаться в macOS 28 и как убрать их вместе с хвостами."),
            Item(icon: "display", title: "Протереть экран",
                 text: "Чёрный экран на всех мониторах, чтобы стереть пыль. Кнопка внизу боковой панели."),
            Item(icon: "square.on.square", title: "Честный размер дубликатов",
                 text: "Копии, удаление которых может не освободить место, помечены «до» и не отмечаются сами."),
            Item(icon: "arrow.down.circle", title: "Проверка новой версии",
                 text: "Кнопка в Настройках. Автопроверка выключена, пока ты сам её не включишь."),
        ]),
        Release(version: "1.3.1", items: [
            Item(icon: "paintpalette", title: "Один стиль везде",
                 text: "Редкие приложения, Desktop Wiper, История и Карта диска теперь выглядят как остальные разделы."),
            Item(icon: "textformat.size", title: "Текст легче читать",
                 text: "Кнопки, ссылки и подписи стали контрастнее."),
        ]),
        Release(version: "1.3.0", items: [
            Item(icon: "sparkles", title: "Что нового",
                 text: "Это окно: после каждого обновления коротко о главном. Открыть его снова можно в Настройках."),
            Item(icon: "doc.text", title: "Новая лицензия",
                 text: "Код по-прежнему открыт на GitHub, а приложение бесплатное. Новые версии выходят под FSL-1.1-MIT и через 2 года становятся MIT."),
        ]),
        Release(version: "1.2.0", items: [
            Item(icon: "checkmark.seal", title: "Проверить всё",
                 text: "Одна кнопка на Главной сканирует все разделы, а «Очистить безопасное» убирает только то, что точно можно."),
            Item(icon: "internaldrive", title: "Системные данные",
                 text: "Из чего складываются «Системные данные»: бэкапы iPhone по одному, прошивки, снимки Time Machine, симуляторы."),
            Item(icon: "bubble.left.and.bubble.right", title: "Мессенджеры",
                 text: "Кэш и медиа Telegram, WhatsApp, Slack, Discord и других. Медиа из чатов отмечаются только вручную."),
            Item(icon: "chart.pie", title: "Карта диска",
                 text: "Кольцевая карта папок: сразу видно, что занимает место."),
            Item(icon: "lock.shield", title: "Жёсткая защита",
                 text: "Системные, облачные и личные папки не удаляются, даже если сканер ошибся. У каждого пункта видно, что будет, если его удалить."),
            Item(icon: "paintpalette", title: "Новый дизайн",
                 text: "Новая палитра и иконка, боковая панель по группам с размером найденного."),
        ]),
    ]

    /// Сравнение версий вида 1.2.0 по числам: 1.10 > 1.9.
    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }
        let y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    /// Что показать после запуска.
    /// - lastSeen: версия, с которой окно уже видели (nil — ещё ни разу).
    /// - current: версия приложения.
    /// - existingUser: приложением пользовались до этой версии (есть История или настройки).
    /// Новому пользователю окно не показывается: ему всё новое.
    static func pending(lastSeen: String?, current: String, existingUser: Bool) -> [Release] {
        guard lastSeen != nil || existingUser else { return [] }
        return releases.filter { r in
            compare(r.version, current) != .orderedDescending
                && (lastSeen.map { compare(r.version, $0) == .orderedDescending } ?? true)
        }
    }

    // MARK: Состояние в приложении

    static let lastSeenKey = "whatsNewLastSeen"

    static var appVersion: String? {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    }

    /// Признаки того, что ScreenWiper уже запускали до версии с этим окном.
    static var isExistingUser: Bool {
        let d = UserDefaults.standard
        for key in ["appLanguage", "appTheme", "fdaBannerHidden", "wiperLeftFraction", Exclusions.key] where d.object(forKey: key) != nil {
            return true
        }
        // Файлы, которые пишутся только после реальной работы (папку саму создаёт История при первом обращении).
        let support = FS.lib("Application Support/ScreenWiper")
        return FS.exists(support.appendingPathComponent("history.json"))
    }

    /// Что показать при этом запуске. Считается один раз за запуск: окно приложения может
    /// создаваться несколько раз, и повторная проверка не должна «съесть» результат первой.
    static let atLaunch: [Release] = checkOnLaunch()
    /// Чтобы второе окно не показало то же самое ещё раз.
    static var shownThisLaunch = false

    /// Возвращает версии для показа и запоминает текущую как просмотренную.
    private static func checkOnLaunch() -> [Release] {
        guard let current = appVersion else { return [] }   // запуск без .app (swift run) — молчим
        let d = UserDefaults.standard
        let result = pending(lastSeen: d.string(forKey: lastSeenKey), current: current, existingUser: isExistingUser)
        d.set(current, forKey: lastSeenKey)
        return result
    }

    /// Для кнопки в Настройках: главное о текущей (или последней известной) версии.
    static var forSettings: [Release] {
        guard let current = appVersion else { return Array(releases.prefix(1)) }
        let upTo = releases.filter { compare($0.version, current) != .orderedDescending }
        return Array((upTo.isEmpty ? releases : upTo).prefix(1))
    }
}

extension Notification.Name {
    /// Открыть окно «Что нового» (кнопка в Настройках).
    static let screenWiperShowWhatsNew = Notification.Name("screenWiperShowWhatsNew")
}

struct WhatsNewSheet: View {
    let releases: [WhatsNew.Release]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                IconBubble(systemName: "sparkles", size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Что нового")).font(Theme.title(24)).foregroundStyle(Theme.ink)
                    Text(versionsLine).font(Theme.label(12.5)).foregroundStyle(Theme.muted)
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(releases, id: \.self) { r in
                        if releases.count > 1 {
                            Pill(text: "ScreenWiper \(r.version)")
                        }
                        ForEach(r.items, id: \.self) { item in
                            HStack(alignment: .top, spacing: 12) {
                                IconBubble(systemName: item.icon, size: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L(item.title)).font(Theme.strong(13.5)).foregroundStyle(Theme.ink)
                                    Text(L(item.text)).font(Theme.label(12.5)).foregroundStyle(Theme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 460)

            HStack {
                Button(L("Все изменения")) {
                    if let url = URL(string: "https://github.com/taihen8/ScreenWiper/blob/main/CHANGELOG.md") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(InkButton(kind: .outline))
                Spacer()
                Button(L("Готово")) { dismiss() }
                    .buttonStyle(InkButton(kind: .primary))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 500)
        .background(Theme.card)
    }

    private var versionsLine: String {
        guard let newest = releases.first else { return "" }
        return L("ScreenWiper {0}", newest.version)
    }
}
