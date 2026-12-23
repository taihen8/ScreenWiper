import SwiftUI
import AppKit

// MARK: - Приложения только для Intel: перестанут работать в macOS 28, когда Apple уберёт Rosetta

struct IntelApp: Identifiable {
    var id: String { app.url.path }
    let app: AppInfo
    let size: Int64
    let lastUsed: Date?
}

enum IntelApps {
    private static let arm64 = 0x0100_000C
    private static let intel: Set<Int> = [0x0100_0007, 0x0000_0007]   // x86_64, i386

    /// Есть код для Intel и нет для Apple Silicon. Чистая функция, её проверяют тесты.
    static func isIntelOnly(_ architectures: [Int]) -> Bool {
        !architectures.contains(arm64) && architectures.contains { intel.contains($0) }
    }

    static func scan() -> [IntelApp] {
        var out: [IntelApp] = []
        for app in AppScanner.installedApps() {
            if ScanProgress.isCancelled { return [] }
            guard let archs = Bundle(url: app.url)?.executableArchitectures?.map(\.intValue),
                  isIntelOnly(archs) else { continue }
            ScanProgress.report(app.name)
            out.append(IntelApp(app: app, size: FS.size(of: app.url),
                                lastUsed: RareApps.md(app.url, "kMDItemLastUsedDate")))
        }
        return out.sorted { $0.size > $1.size }
    }
}

/// Приложение, которое нужно сразу выбрать при открытии Деинсталлятора.
enum UninstallRequest {
    static var pending: String?
}

final class IntelAppsModel: ObservableObject {
    @Published var apps: [IntelApp] = []
    @Published var loading = false
    @Published var hasScanned = false

    func scan() {
        guard !loading else { return }
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let res = IntelApps.scan()
            DispatchQueue.main.async {
                self.apps = res
                self.loading = false
                self.hasScanned = true
            }
        }
    }
}

struct IntelAppsView: View {
    @ObservedObject var model: IntelAppsModel

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("Приложения для Intel"),
                         subtitle: L("Эти приложения работают через Rosetta. В macOS 28 она останется только для части старых игр, остальные перестанут запускаться. Проверь, есть ли у разработчика новая версия.")) {
                Button { model.scan() } label: { Label(L("Проверить ещё раз"), systemImage: "arrow.clockwise") }
                    .buttonStyle(InkButton(kind: .outline))
                    .disabled(model.loading)
            }
            if model.loading {
                BusyView(text: L("Сканирую…"))
            } else if model.apps.isEmpty {
                EmptyState(text: L("Все приложения готовы к macOS 28"), icon: "checkmark.seal")
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(model.apps.enumerated()), id: \.element.id) { n, a in
                            if n > 0 { Rectangle().fill(Theme.hair).frame(height: 0.5) }
                            row(a)
                        }
                    }
                    .card(padding: 16)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 6)
                }
            }
        }
        .onAppear { model.scan() }
    }

    private func row(_ a: IntelApp) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: a.app.url.path))
                .resizable().frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(a.app.name).font(Theme.strong(13)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(a.lastUsed.map { L("Последний запуск: {0}", RareApps.dateString($0)) } ?? L("Когда запускалось, неизвестно"))
                    .font(Theme.label(11.5)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            Text(formatBytes(a.size)).font(Theme.strong(12.5)).foregroundStyle(Theme.ink).monospacedDigit()
            Button(L("Удалить с хвостами…")) {
                UninstallRequest.pending = a.app.url.path
                navigate(to: .uninstall)
            }
            .buttonStyle(InkButton(kind: .outline))
        }
        .padding(.vertical, 9)
        .contextMenu {
            Button(L("Показать в Finder")) { revealInFinder(a.app.url) }
        }
    }
}
