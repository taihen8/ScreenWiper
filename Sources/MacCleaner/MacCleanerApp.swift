import SwiftUI

@main
struct ScreenWiperApp: App {
    @StateObject private var monitor = SystemMonitor()

    var body: some Scene {
        WindowGroup("ScreenWiper", id: "main") {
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
            Text(monitor.menuTitle)
        }
    }
}
