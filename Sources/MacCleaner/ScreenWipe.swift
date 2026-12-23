import SwiftUI
import AppKit

// MARK: - «Протереть экран»: чёрный экран на всех мониторах, чтобы стереть пыль
//
// Клавиши и клики не доходят до других программ. Выход: Esc, а если клавиатура не отвечает — сам через 3 минуты.

final class ScreenWipe {
    static let shared = ScreenWipe()
    private static let timeout: TimeInterval = 180

    private final class Window: NSWindow {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { true }
    }

    private var windows: [NSWindow] = []
    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var savedOptions: NSApplication.PresentationOptions = []

    func start() {
        guard windows.isEmpty, !NSScreen.screens.isEmpty else { return }
        NSApp.activate(ignoringOtherApps: true)
        savedOptions = NSApp.presentationOptions

        for screen in NSScreen.screens {
            let w = Window(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.level = .screenSaver
            w.backgroundColor = .black
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            w.contentView = NSHostingView(rootView: ScreenWipeHint())
            w.setFrame(screen.frame, display: true)
            w.orderFrontRegardless()
            windows.append(w)
        }
        windows.first?.makeKeyAndOrderFront(nil)
        // Force Quit (⌥⌘Esc) намеренно не отключаем: это запасной выход.
        NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableHideApplication]
        NSCursor.hide()

        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in
            if e.type == .keyDown && e.keyCode == 53 { self?.stop() }   // Esc
            return nil
        }
        let nc = NotificationCenter.default
        for name in [NSApplication.didResignActiveNotification, NSApplication.didChangeScreenParametersNotification] {
            observers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.stop() })
        }
        activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated],
                                                         reason: "Screen cleaning")
        timer = Timer.scheduledTimer(withTimeInterval: Self.timeout, repeats: false) { [weak self] _ in self?.stop() }
    }

    func stop() {
        guard !windows.isEmpty else { return }
        let closing = windows
        windows = []
        timer?.invalidate(); timer = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        NSApp.presentationOptions = savedOptions
        NSCursor.unhide()
        closing.forEach { $0.orderOut(nil); $0.close() }
    }
}

private struct ScreenWipeHint: View {
    @State private var visible = true

    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 10) {
                Text(L("Можно протирать экран")).font(Theme.title(24))
                Text(L("Esc — выйти. Через 3 минуты экран вернётся сам.")).font(Theme.label(14)).opacity(0.7)
            }
            .foregroundStyle(.white)
            .opacity(visible ? 1 : 0)
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.easeIn(duration: 1).delay(4)) { visible = false } }
    }
}
