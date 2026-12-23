import SwiftUI
import AppKit

// MARK: - Палитра «Warm Mint»: тёплая бумага, мята, коралл только для удаления

enum Theme {
    /// Яркая мята и бирюза — только для украшений (кольцо диска, точки), не для текста.
    static let mint = dynamic(light: NSColor(red: 0.24, green: 0.84, blue: 0.69, alpha: 1),
                              dark: NSColor(red: 0.30, green: 0.86, blue: 0.72, alpha: 1))
    static let teal = dynamic(light: NSColor(red: 0.11, green: 0.64, blue: 0.61, alpha: 1),
                              dark: NSColor(red: 0.27, green: 0.80, blue: 0.74, alpha: 1))
    /// Бирюза для текста, ссылок и иконок: в светлой теме темнее, чтобы контраст был не ниже 4,5:1 (WCAG AA).
    static let accent = dynamic(light: NSColor(red: 0.06, green: 0.46, blue: 0.43, alpha: 1),
                                dark: NSColor(red: 0.27, green: 0.80, blue: 0.74, alpha: 1))
    /// Мягкая мятная подложка (выбранный пункт, метка «Безопасно»).
    static let mintSoft = dynamic(light: NSColor(red: 0.89, green: 0.96, blue: 0.93, alpha: 1),
                                  dark: NSColor(red: 0.13, green: 0.25, blue: 0.23, alpha: 1))
    /// Коралл — только удаление и предупреждения.
    static let danger = dynamic(light: NSColor(red: 0.74, green: 0.22, blue: 0.16, alpha: 1),
                                dark: NSColor(red: 1.00, green: 0.50, blue: 0.44, alpha: 1))
    static let dangerSoft = dynamic(light: NSColor(red: 0.99, green: 0.93, blue: 0.89, alpha: 1),
                                    dark: NSColor(red: 0.30, green: 0.17, blue: 0.15, alpha: 1))
    /// Янтарь — «проверь вручную».
    static let amber = dynamic(light: NSColor(red: 0.60, green: 0.32, blue: 0.06, alpha: 1),
                               dark: NSColor(red: 0.96, green: 0.66, blue: 0.33, alpha: 1))
    static let amberSoft = dynamic(light: NSColor(red: 0.99, green: 0.93, blue: 0.86, alpha: 1),
                                   dark: NSColor(red: 0.30, green: 0.22, blue: 0.12, alpha: 1))

    /// Текст — глубокий тёмно-синий.
    static let ink = dynamic(light: NSColor(red: 0.12, green: 0.14, blue: 0.20, alpha: 1),
                             dark: NSColor(red: 0.93, green: 0.94, blue: 0.95, alpha: 1))
    /// Фон окна — тёплый молочный.
    static let paper = dynamic(light: NSColor(red: 0.98, green: 0.973, blue: 0.96, alpha: 1),
                               dark: NSColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 1))
    /// Карточки.
    static let card = dynamic(light: .white, dark: NSColor(red: 0.15, green: 0.16, blue: 0.20, alpha: 1))
    /// Боковая панель — тёплый беж.
    static let mist = dynamic(light: NSColor(red: 0.945, green: 0.93, blue: 0.91, alpha: 1),
                              dark: NSColor(red: 0.13, green: 0.14, blue: 0.18, alpha: 1))
    /// Вторичные кнопки и метки: в тёмной теме светлее карточки, иначе кнопка на ней пропадает.
    static let control = dynamic(light: NSColor(red: 0.945, green: 0.93, blue: 0.91, alpha: 1),
                                 dark: NSColor(red: 0.21, green: 0.225, blue: 0.27, alpha: 1))
    static let hair = dynamic(light: NSColor(red: 0.91, green: 0.90, blue: 0.88, alpha: 1),
                              dark: NSColor(white: 1, alpha: 0.08))
    static let muted = dynamic(light: NSColor(red: 0.38, green: 0.40, blue: 0.45, alpha: 1),
                               dark: NSColor(red: 0.62, green: 0.64, blue: 0.69, alpha: 1))

    /// Старое имя: всё, что было «красным», теперь коралловое (удаление и предупреждения).
    static var red: Color { danger }

    /// Заливка главных кнопок. Одинаковая в обеих темах: на ней всегда белый текст (контраст от 4,8:1).
    static let gradient = LinearGradient(colors: [Color(red: 0.05, green: 0.50, blue: 0.47),
                                                  Color(red: 0.04, green: 0.41, blue: 0.39)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Заливка кнопок удаления, тоже под белый текст.
    static let dangerFill = Color(red: 0.74, green: 0.22, blue: 0.16)

    static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    static func title(_ size: CGFloat = 26) -> Font { .system(size: size, weight: .bold, design: .rounded) }
    static func label(_ size: CGFloat = 12.5) -> Font { .system(size: size, weight: .regular, design: .rounded) }
    static func strong(_ size: CGFloat = 13) -> Font { .system(size: size, weight: .semibold, design: .rounded) }
}

// MARK: - Карточка

struct CardModifier: ViewModifier {
    var padding: CGFloat = 18
    var radius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.card))
            .shadow(color: Color.black.opacity(0.05), radius: 14, x: 0, y: 4)
    }
}

extension View {
    func card(padding: CGFloat = 18, radius: CGFloat = 20) -> some View {
        modifier(CardModifier(padding: padding, radius: radius))
    }
}

/// Иконка в мягком цветном кружке.
struct IconBubble: View {
    let systemName: String
    var tint: Color = Theme.accent
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.45, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(Circle().fill(tint.opacity(0.14)))
    }
}

/// Мягкая метка-«таблетка».
struct Pill: View {
    let text: String
    var fg: Color = Theme.accent
    var bg: Color = Theme.mintSoft

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .foregroundStyle(fg)
            .background(Capsule().fill(bg))
    }
}

/// Тонкая «декоративная» линия из прошлого стиля. Оставлена пустой, чтобы старые экраны собирались.
struct WaveLines: View {
    var count = 7
    var amplitude: CGFloat = 16
    var opacity: Double = 0.6
    var lineWidth: CGFloat = 0.8
    var rise: CGFloat = 0.25
    var body: some View { Color.clear.allowsHitTesting(false) }
}

// MARK: - Общие блоки экранов

/// Сообщение под заголовком: что только что произошло.
struct StatusNote: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle").foregroundStyle(Theme.accent)
            Text(text)
                .font(Theme.label(12.5))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.mintSoft))
        .padding(.horizontal, 28)
        .padding(.bottom, 10)
    }
}

/// Прокручиваемая колонка карточек.
struct CardScroll<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14, content: content)
                .padding(.horizontal, 28)
                .padding(.vertical, 6)
                .padding(.bottom, 12)
        }
    }
}

/// Карточка с заголовком группы и строками. Каждая строка сама рисует линию сверху (`RowLine`).
struct GroupCard<Content: View>: View {
    let title: String
    let detail: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(title).font(Theme.strong(14)).foregroundStyle(Theme.ink)
                Spacer()
                Text(detail).font(Theme.label(12)).foregroundStyle(Theme.muted).monospacedDigit()
            }
            .padding(.bottom, 8)
            content()
        }
        .card(padding: 16)
    }
}

struct RowLine: View {
    var body: some View { Rectangle().fill(Theme.hair).frame(height: 0.5) }
}

/// Нижняя панель с итогом слева и кнопками справа.
struct BottomBar<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(alignment: .center, spacing: 14, content: content)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
            .shadow(color: .black.opacity(0.07), radius: 16, x: 0, y: -2)
            .padding(.horizontal, 28)
            .padding(.bottom, 14)
    }
}

/// Подпись и крупная цифра в нижней панели.
struct BarTotal: View {
    let caption: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(caption)
                .font(.system(size: 10, weight: .bold, design: .rounded)).tracking(0.8).foregroundStyle(Theme.muted)
            Text(value).font(Theme.title(22)).foregroundStyle(Theme.ink)
        }
    }
}

// MARK: - Кнопки-таблетки

struct InkButton: ButtonStyle {
    enum Kind { case primary, outline, danger }
    var kind: Kind = .outline
    var large = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let fg: Color = kind == .outline ? Theme.ink : .white
        return configuration.label
            .font(.system(size: large ? 14 : 12.5, weight: .semibold, design: .rounded))
            .padding(.horizontal, large ? 26 : 16)
            .padding(.vertical, large ? 11 : 7)
            .foregroundStyle(fg)
            .background(
                Group {
                    switch kind {
                    case .primary: Capsule().fill(Theme.gradient)
                    case .danger: Capsule().fill(Theme.dangerFill)
                    case .outline: Capsule().fill(Theme.control)
                    }
                }
            )
            .shadow(color: kind == .primary ? Theme.accent.opacity(0.30)
                    : (kind == .danger ? Theme.danger.opacity(0.25) : .clear),
                    radius: 8, x: 0, y: 3)
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct LinkText: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.accent)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

// MARK: - Чекбокс: круглый, мятный

struct InkCheckbox: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle().fill(configuration.isOn ? Theme.accent : Color.clear)
                Circle().stroke(configuration.isOn ? Theme.accent : Theme.muted.opacity(0.5), lineWidth: 1.2)
                if configuration.isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Theme.card)
                }
            }
            .frame(width: 17, height: 17)
            configuration.label
        }
        .contentShape(Rectangle())
        .onTapGesture { configuration.isOn.toggle() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(configuration.isOn ? Text("✓") : Text(""))
        .accessibilityAction { configuration.isOn.toggle() }
    }
}

// MARK: - Полоса прогресса

struct ThinBar: View {
    var value: Double
    var color: Color = Theme.accent
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.hair)
                Capsule().fill(color).frame(width: g.size.width * CGFloat(min(max(value, 0), 1)))
            }
        }
        .frame(height: height)
    }
}

/// Кольцевой индикатор (диск на Главной).
struct RingGauge: View {
    var value: Double
    var lineWidth: CGFloat = 16

    var body: some View {
        ZStack {
            Circle().stroke(Theme.hair, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(value, 0), 1)))
                .stroke(AngularGradient(colors: [Theme.mint, Theme.teal, Theme.mint], center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.8), value: value)
        }
    }
}

// MARK: - Заголовок экрана

struct ScreenHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(Theme.title(26)).foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(Theme.label(12.5))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 560, alignment: .leading)
            }
            Spacer(minLength: 24)
            trailing()
        }
        .padding(.horizontal, 28)
        .padding(.top, 34)
        .padding(.bottom, 16)
    }
}

// MARK: - Логотип

struct Logo: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 34, height: 34)
            Text("ScreenWiper").font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
        }
    }
}

// MARK: - Индикатор работы: мягко расходящиеся мятные круги

struct RippleField: View {
    var core: CGFloat = 20
    var reach: CGFloat = 56
    var period: Double = 2.0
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
                    ctx.fill(Path(ellipseIn: rect), with: .color(Theme.mint.opacity((1 - ph) * 0.18)))
                }
                let coreRect = CGRect(x: c.x - core, y: c.y - core, width: core * 2, height: core * 2)
                ctx.fill(Path(ellipseIn: coreRect), with: .color(Theme.accent))
            }
        }
        .allowsHitTesting(false)
    }
}

struct BusyView: View {
    var text: String
    var body: some View {
        VStack(spacing: 10) {
            RippleField().frame(width: 160, height: 160)
            Text(text).font(Theme.strong(15)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Пустое состояние: понятная иконка, текст и кнопка.
struct EmptyState: View {
    var text: String
    var icon: String = "sparkles"
    var button: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            IconBubble(systemName: icon, size: 64)
            Text(text)
                .font(Theme.strong(15))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if let action {
                Button(button ?? L("Проверить"), action: action)
                    .buttonStyle(InkButton(kind: .primary, large: true))
                    .keyboardShortcut("r")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
