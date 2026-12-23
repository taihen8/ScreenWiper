import SwiftUI
import AppKit

// MARK: - Проверка новой версии
//
// Единственное место, где ScreenWiper обращается к сети, и только если человек нажал кнопку или сам включил автопроверку.
// Один запрос к GitHub: какая версия последняя. Приложение само ничего не скачивает и не устанавливает.

final class UpdateCheck: ObservableObject {
    static let shared = UpdateCheck()
    static let autoKey = "updateAutoCheck"
    private static let lastKey = "updateLastCheck"
    static let api = URL(string: "https://api.github.com/repos/taihen8/ScreenWiper/releases/latest")!

    struct Release: Equatable {
        let version: String
        let page: URL
    }

    enum State: Equatable { case idle, checking, upToDate, available(Release), failed }

    @Published private(set) var state: State = .idle

    var available: Release? { if case .available(let r) = state { return r } else { return nil } }

    // MARK: чистые функции, их проверяют тесты

    /// Разбирает ответ GitHub. Ссылка на чужую страницу не принимается.
    static func parse(_ data: Data) -> Release? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = o["tag_name"] as? String, let s = o["html_url"] as? String, let page = URL(string: s),
              page.scheme == "https", page.host == "github.com",
              page.path.lowercased().hasPrefix("/taihen8/screenwiper/releases/") else { return nil }
        let v = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        guard v.range(of: #"^\d+(\.\d+)*$"#, options: .regularExpression) != nil else { return nil }
        return Release(version: v, page: page)
    }

    static func isDue(last: Date?, now: Date) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) >= 86_400 || last > now
    }

    // MARK: запрос

    /// При запуске: только если автопроверка включена, и не чаще раза в сутки.
    func checkAtLaunch() {
        let d = UserDefaults.standard
        guard d.bool(forKey: Self.autoKey), Self.isDue(last: d.object(forKey: Self.lastKey) as? Date, now: Date()) else { return }
        check()
    }

    func check() {
        guard state != .checking, let current = WhatsNew.appVersion else { return }
        state = .checking
        var req = URLRequest(url: Self.api, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("ScreenWiper", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        session.dataTask(with: req) { data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let release = ok ? data.flatMap(Self.parse) : nil
            DispatchQueue.main.async {
                guard let release else { self.state = .failed; return }
                UserDefaults.standard.set(Date(), forKey: Self.lastKey)
                self.state = WhatsNew.compare(release.version, current) == .orderedDescending ? .available(release) : .upToDate
            }
        }.resume()
        session.finishTasksAndInvalidate()
    }
}

/// Блок в Настройках.
struct UpdateSettings: View {
    @ObservedObject private var updates = UpdateCheck.shared
    @AppStorage(UpdateCheck.autoKey) private var auto = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(status).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if let r = updates.available {
                    Button(L("Открыть страницу загрузки")) { NSWorkspace.shared.open(r.page) }
                } else {
                    Button(L("Проверить обновления")) { updates.check() }
                        .disabled(updates.state == .checking)
                }
            }
            Toggle(L("Проверять раз в день при запуске"), isOn: $auto)
            Text(L("Приложение спросит у GitHub номер последней версии. Больше ничего не отправляется, скачиваешь ты сам."))
                .font(Theme.label(11)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var status: String {
        switch updates.state {
        case .idle: return L("Обновления")
        case .checking: return L("Проверяю…")
        case .upToDate: return L("У тебя последняя версия")
        case .available(let r): return L("Есть версия {0}", r.version)
        case .failed: return L("Не получилось проверить. Попробуй позже.")
        }
    }
}

/// Плашка внизу окна, когда нашлась новая версия.
struct UpdateBanner: View {
    @ObservedObject private var updates = UpdateCheck.shared
    @State private var hidden = false

    var body: some View {
        if !hidden, let r = updates.available {
            HStack(spacing: 12) {
                IconBubble(systemName: "arrow.down.circle", size: 28)
                Text(L("Есть версия {0}", r.version)).font(Theme.label(12.5)).foregroundStyle(Theme.ink)
                Spacer()
                Button(L("Открыть страницу загрузки")) { NSWorkspace.shared.open(r.page) }
                    .buttonStyle(InkButton(kind: .outline))
                Button { hidden = true } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Скрыть"))
            }
            .card(padding: 12, radius: 16)
            .padding(.horizontal, 28)
            .padding(.bottom, 14)
        }
    }
}
