import SwiftUI

@main
struct ScreenWiperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    // Не @StateObject: иначе всё окно пересоздаётся при каждом обновлении процессора.
    private let monitor = SystemMonitor.shared

    var body: some Scene {
        // Одно окно: «Открыть ScreenWiper» в строке меню показывает его же, а не создаёт новое.
        Window("ScreenWiper", id: "main") {
            ContentView()
                .environmentObject(monitor)
                .frame(minWidth: 1000, minHeight: 660)
        }
        .windowStyle(.hiddenTitleBar)

        Settings {
            SettingsView()
        }

        MenuBarExtra {
            MenuBarView().environmentObject(monitor)
        } label: {
            MenuBarLabel(monitor: monitor)
        }
    }
}

private struct MenuBarLabel: View {
    @ObservedObject var monitor: SystemMonitor
    var body: some View { Text(monitor.menuTitle) }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// С одним окном macOS завершает приложение, когда его закрывают. Нам нужно остаться в строке меню.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
