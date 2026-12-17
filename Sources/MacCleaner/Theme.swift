import SwiftUI
import AppKit

// MARK: - Палитра: бумага, тушь, киноварь

enum Theme {
    // Светлая тема — бумага и тушь; тёмная — тушь и бумага, киноварь чуть ярче.
    static let red = dynamic(light: NSColor(red: 0.80, green: 0.10, blue: 0.13, alpha: 1),
                             dark: NSColor(red: 0.95, green: 0.27, blue: 0.27, alpha: 1))
    static let ink = dynamic(light: NSColor(red: 0.08, green: 0.08, blue: 0.08, alpha: 1),
                             dark: NSColor(white: 0.93, alpha: 1))
    static let paper = dynamic(light: .white, dark: NSColor(white: 0.11, alpha: 1))
    static let mist = dynamic(light: NSColor(white: 0.965, alpha: 1), dark: NSColor(white: 0.16, alpha: 1))
    static let hair = dynamic(light: NSColor(white: 0.87, alpha: 1), dark: NSColor(white: 0.26, alpha: 1))
    static let muted = dynamic(light: NSColor(white: 0.46, alpha: 1), dark: NSColor(white: 0.62, alpha: 1))

    static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    static func title(_ size: CGFloat = 28) -> Font { .system(size: size, weight: .light, design: .serif) }
    static func label(_ size: CGFloat = 12) -> Font { .system(size: size, weight: .regular) }
}

// MARK: - Тонкие плавные красные линии

struct WaveLines: View {
    var count = 7
    var amplitude: CGFloat = 16
    var opacity: Double = 0.6
    var lineWidth: CGFloat = 0.8
    var rise: CGFloat = 0.25

    var body: some View {
        Canvas { ctx, size in
            let n = max(count, 1)
            for i in 0..<n {
                let t = CGFloat(i) / CGFloat(max(n - 1, 1))
                let y0 = size.height * (0.30 + 0.62 * t)
                let phase = t * .pi * 0.85
                var p = Path()
                let steps = 90
                for s in 0...steps {
                    let k = CGFloat(s) / CGFloat(steps)
                    let x = -10 + (size.width + 20) * k
                    let y = y0 + sin(k * .pi * 2.1 + phase) * amplitude * (1 - 0.35 * t) - k * size.height * rise
                    if s == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
                let a = opacity * Double(0.35 + 0.65 * (1 - t))
                ctx.stroke(p, with: .color(Theme.red.opacity(a)), lineWidth: lineWidth)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Кнопки

struct InkButton: ButtonStyle {
    enum Kind { case primary, outline, danger }
    var kind: Kind = .outline
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let fg: Color = kind == .outline ? Theme.ink : (kind == .primary ? Theme.paper : .white)
        let bg: Color = kind == .primary ? Theme.ink : (kind == .danger ? Theme.red : Color.clear)
        let border: Color = kind == .danger ? Theme.red : Theme.ink
        return configuration.label
            .font(.system(size: 12, weight: .medium))
            .tracking(0.4)
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .foregroundStyle(fg)
            .background(bg)
            .overlay(Rectangle().stroke(border, lineWidth: 1))
            .contentShape(Rectangle())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.3)
    }
}

struct LinkText: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11))
            .foregroundStyle(Theme.red)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

// MARK: - Чекбокс

struct InkCheckbox: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Rectangle().fill(configuration.isOn ? Theme.red : Theme.paper)
                Rectangle().stroke(configuration.isOn ? Theme.red : Theme.ink.opacity(0.45), lineWidth: 1)
                if configuration.isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 13, height: 13)
            .padding(.top, 2)
            configuration.label
        }
        .contentShape(Rectangle())
        .onTapGesture { configuration.isOn.toggle() }
    }
}

// MARK: - Тонкая полоса прогресса

struct ThinBar: View {
    var value: Double
    var color: Color = Theme.ink
    var height: CGFloat = 2

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.hair)
                Rectangle().fill(color).frame(width: g.size.width * CGFloat(min(max(value, 0), 1)))
            }
        }
        .frame(height: height)
    }
}

// MARK: - Заголовок экрана

struct ScreenHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(Theme.title(30)).foregroundStyle(Theme.ink)
                Rectangle().fill(Theme.red).frame(width: 28, height: 1)
                Text(subtitle)
                    .font(Theme.label(12))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 520, alignment: .leading)
            }
            Spacer(minLength: 24)
            trailing()
        }
        .padding(.horizontal, 32)
        .padding(.top, 40)
        .padding(.bottom, 20)
        .background(
            WaveLines(count: 6, amplitude: 10, opacity: 0.55, rise: 0.35)
                .mask(LinearGradient(colors: [.clear, .clear, .black], startPoint: .leading, endPoint: .trailing))
        )
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
    }
}

// MARK: - Логотип

struct Logo: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text("ScreenWiper").font(.system(size: 18, weight: .light, design: .serif)).foregroundStyle(Theme.ink)
                Rectangle().fill(Theme.red).frame(width: 34, height: 1)
            }
        }
    }
}

// MARK: - Круги на воде

/// Непрерывно расходящиеся тонкие круги — во время работы.
struct RippleField: View {
    var core: CGFloat = 17
    var reach: CGFloat = 58
    var period: Double = 2.2
    var rings = 3

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let t = tl.date.timeIntervalSinceReferenceDate / period
                for k in 0..<rings {
                    let ph = (t + Double(k) / Double(rings)).truncatingRemainder(dividingBy: 1)
                    let r = core + CGFloat(ph) * reach
                    let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
                    ctx.stroke(Path(ellipseIn: rect),
                               with: .color(Theme.red.opacity((1 - ph) * 0.75)),
                               lineWidth: 1.1 - 0.6 * CGFloat(ph))
                }
                let coreRect = CGRect(x: c.x - core, y: c.y - core, width: core * 2, height: core * 2)
                ctx.stroke(Path(ellipseIn: coreRect), with: .color(Theme.red), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Один расходящийся круг — для всплеска при нажатии.
struct RippleRing: View {
    var delay: Double
    @State private var go = false

    var body: some View {
        Circle()
            .stroke(Theme.red, lineWidth: go ? 0.4 : 1.2)
            .frame(width: 34, height: 34)
            .scaleEffect(go ? 4.2 : 1)
            .opacity(go ? 0 : 0.9)
            .onAppear {
                withAnimation(.easeOut(duration: 1.2).delay(delay)) { go = true }
            }
    }
}

struct BusyView: View {
    var text: String
    var body: some View {
        VStack(spacing: 6) {
            RippleField().frame(width: 160, height: 160)
            Text(text).font(Theme.title(16)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Пустое состояние. Если передан action — круг можно нажать: расходятся круги и запускается действие.
struct EmptyState: View {
    var text: String
    var action: (() -> Void)? = nil
    @State private var burst = 0
    @State private var hover = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if burst > 0 {
                    ForEach(0..<3, id: \.self) { i in
                        RippleRing(delay: Double(i) * 0.16)
                    }
                    .id(burst)
                }
                Circle()
                    .stroke(Theme.red, lineWidth: hover ? 1.4 : 1)
                    .frame(width: 34, height: 34)
                if action != nil {
                    Circle().fill(Theme.red).frame(width: hover ? 9 : 6, height: hover ? 9 : 6)
                }
            }
            .frame(width: 160, height: 160)
            .contentShape(Circle().inset(by: 40))
            .onTapGesture { fire() }
            .onHover { h in
                guard action != nil else { return }
                if h && !hover { NSCursor.pointingHand.push() } else if !h && hover { NSCursor.pop() }
                withAnimation(.easeOut(duration: 0.2)) { hover = h }
            }

            Text(text)
                .font(Theme.title(16))
                .foregroundStyle(hover ? Theme.ink : Theme.muted)
                .onTapGesture { fire() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDisappear { if hover { NSCursor.pop(); hover = false } }
    }

    private func fire() {
        guard let action else { return }
        burst += 1
        if hover { NSCursor.pop(); hover = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { action() }
    }
}
