import SwiftUI
import AppKit

// MARK: - Карта диска: кольцевая диаграмма папок + список

/// Один сектор диаграммы.
struct DiskSegment {
    let entry: DiskEntry
    let ring: Int          // 0 — внутреннее кольцо (папки текущего уровня), 1 — внешнее (их содержимое)
    let start: Double      // радианы, от 12 часов по часовой стрелке
    let end: Double
    let shade: Int         // номер оттенка
}

enum DiskLayout {
    /// Сектора меньше этой доли круга не рисуем — их всё равно не разглядеть.
    static let minFraction = 0.004

    static func segments(_ entries: [DiskEntry]) -> [DiskSegment] {
        let total = Double(entries.reduce(0) { $0 + $1.size })
        guard total > 0 else { return [] }
        var out: [DiskSegment] = []
        var angle = 0.0
        for (i, e) in entries.enumerated() {
            let sweep = Double(e.size) / total * 2 * .pi
            defer { angle += sweep }
            guard sweep / (2 * .pi) >= minFraction else { continue }
            out.append(DiskSegment(entry: e, ring: 0, start: angle, end: angle + sweep, shade: i))
            var inner = angle
            for c in e.children {
                let cs = Double(c.size) / total * 2 * .pi
                defer { inner += cs }
                guard cs / (2 * .pi) >= minFraction else { continue }
                out.append(DiskSegment(entry: c, ring: 1, start: inner, end: inner + cs, shade: i))
            }
        }
        return out
    }

    /// Какой сектор под точкой (точка — относительно центра).
    static func hit(_ p: CGPoint, segments: [DiskSegment], radii: [CGFloat]) -> DiskSegment? {
        let r = sqrt(p.x * p.x + p.y * p.y)
        var ring = -1
        for k in 0..<(radii.count - 1) where r >= radii[k] && r < radii[k + 1] { ring = k }
        guard ring >= 0 else { return nil }
        var a = atan2(Double(p.x), Double(-p.y))   // 0 — вверх, по часовой
        if a < 0 { a += 2 * .pi }
        return segments.first { $0.ring == ring && a >= $0.start && a < $0.end }
    }
}

struct DiskSunburst: View {
    let entries: [DiskEntry]
    let total: Int64
    @Binding var hovered: DiskEntry?
    var onOpen: (DiskEntry) -> Void

    var body: some View {
        let segments = DiskLayout.segments(entries)
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            let radii: [CGFloat] = [side * 0.17, side * 0.33, side * 0.48]
            let center = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
            ZStack {
                Canvas { ctx, _ in
                    for s in segments {
                        let path = Self.arc(center: center, r0: radii[s.ring] + 1, r1: radii[s.ring + 1] - 1,
                                            start: s.start, end: s.end)
                        let isHover = hovered?.url == s.entry.url
                        ctx.fill(path, with: .color(Self.color(s, hover: isHover)))
                        ctx.stroke(path, with: .color(Theme.paper), lineWidth: 1)
                    }
                }
                VStack(spacing: 2) {
                    Text(hovered?.url.lastPathComponent ?? L("Всего"))
                        .font(.system(size: 11)).foregroundStyle(Theme.muted)
                        .lineLimit(1).truncationMode(.middle)
                    Text(formatBytes(hovered?.size ?? total))
                        .font(Theme.title(18)).foregroundStyle(Theme.ink)
                }
                .frame(width: radii[0] * 1.8)
                .position(center)
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let p):
                    let hit = DiskLayout.hit(CGPoint(x: p.x - center.x, y: p.y - center.y), segments: segments, radii: radii)
                    if hit?.entry.url != hovered?.url { hovered = hit?.entry }
                case .ended:
                    hovered = nil
                }
            }
            .gesture(SpatialTapGesture(coordinateSpace: .local).onEnded { v in
                let p = CGPoint(x: v.location.x - center.x, y: v.location.y - center.y)
                if let s = DiskLayout.hit(p, segments: segments, radii: radii), s.entry.isDir { onOpen(s.entry) }
            })
        }
    }

    static func arc(center: CGPoint, r0: CGFloat, r1: CGFloat, start: Double, end: Double) -> Path {
        // В SwiftUI 0 радиан — «на 3 часа», поворачиваем на 12.
        let a0 = Angle(radians: start - .pi / 2)
        let a1 = Angle(radians: end - .pi / 2)
        var p = Path()
        p.addArc(center: center, radius: r1, startAngle: a0, endAngle: a1, clockwise: false)
        p.addArc(center: center, radius: max(r0, 0), startAngle: a1, endAngle: a0, clockwise: true)
        p.closeSubpath()
        return p
    }

    static func color(_ s: DiskSegment, hover: Bool) -> Color {
        if hover { return Theme.ink }
        let base: [Double] = [0.95, 0.7, 0.5, 0.35]
        let o = base[s.shade % base.count] * (s.ring == 0 ? 1 : 0.55)
        return s.entry.isDir ? Theme.accent.opacity(o) : Theme.muted.opacity(o * 0.8)
    }
}

struct DiskView: View {
    @StateObject private var model = DiskModel()
    @State private var hovered: DiskEntry?
    @State private var pendingTrash: DiskEntry?

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("Карта диска"), subtitle: FS.prettyPath(model.current)) {
                HStack(spacing: 8) {
                    Button { model.back() } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(InkButton(kind: .outline))
                        .disabled(model.path.count <= 1)
                    Button(L("Домой")) { model.setRoot(FS.home) }
                        .buttonStyle(InkButton(kind: .outline))
                    Button(L("Папка…")) {
                        let p = NSOpenPanel()
                        p.canChooseDirectories = true
                        p.canChooseFiles = false
                        if p.runModal() == .OK, let u = p.url { model.setRoot(u) }
                    }
                    .buttonStyle(InkButton(kind: .primary))
                }
            }

            if let s = model.status {
                Text(s)
                    .font(Theme.label(12)).foregroundStyle(Theme.ink)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) { Capsule().fill(Theme.accent).frame(width: 3) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 32).padding(.vertical, 10)
            }

            if model.loading {
                ScanBusyView(text: L("Считаю размеры…"), detail: model.progress) { model.cancel() }
            } else if model.entries.isEmpty {
                EmptyState(text: L("Нажми, чтобы посчитать"), icon: "chart.pie", button: L("Посчитать")) { model.load() }
            } else {
                HStack(spacing: 0) {
                    DiskSunburst(entries: model.entries, total: model.total, hovered: $hovered) { model.open($0.url) }
                        .frame(width: 320)
                        .padding(20)
                    Rectangle().fill(Theme.hair).frame(width: 0.5)
                    list
                }

                Text(L("Клик по сектору или двойной клик по строке — открыть папку · правый клик — показать в Finder или в Корзину"))
                    .font(Theme.label(11)).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 32).padding(.vertical, 10)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
            }
        }
        .onAppear { if model.entries.isEmpty && !model.loading { model.load() } }
        .confirmationDialog(L("Отправить в Корзину?"), isPresented: Binding(get: { pendingTrash != nil },
                                                                         set: { if !$0 { pendingTrash = nil } })) {
            Button(L("Переместить в Корзину"), role: .destructive) {
                if let e = pendingTrash { model.trash(e) }
                pendingTrash = nil
            }
            Button(L("Отмена"), role: .cancel) { pendingTrash = nil }
        } message: {
            if let e = pendingTrash {
                Text(L("{0} · {1}. Файл можно будет вернуть в «Истории», пока Корзина не очищена.",
                       FS.prettyPath(e.url), formatBytes(e.size)))
            }
        }
    }

    private var list: some View {
        let maxSize = max(model.entries.first?.size ?? 1, 1)
        return List(model.entries) { e in
            let isHover = hovered?.url == e.url
            HStack(spacing: 12) {
                Image(systemName: e.isDir ? "folder" : "doc")
                    .font(.system(size: 12, weight: .light))
                    .foregroundStyle(e.isDir ? Theme.ink : Theme.muted)
                    .frame(width: 16)
                Text(e.url.lastPathComponent).font(.system(size: 13, weight: isHover ? .medium : .regular))
                    .foregroundStyle(Theme.ink).lineLimit(1)
                Spacer()
                ThinBar(value: Double(e.size) / Double(maxSize), height: 5)
                    .frame(width: 120)
                Text(formatBytes(e.size))
                    .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.ink)
                    .frame(width: 90, alignment: .trailing)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .onHover { h in hovered = h ? e : (hovered?.url == e.url ? nil : hovered) }
            .onTapGesture(count: 2) { if e.isDir { model.open(e.url) } }
            .contextMenu {
                Button(L("Показать в Finder")) { revealInFinder(e.url) }
                if Guard.isProtected(e.url) {
                    Text(L("Защищено: {0}", Guard.reason(for: e.url) ?? ""))
                } else {
                    Button(L("В Корзину…")) { pendingTrash = e }
                }
            }
            .listRowSeparatorTint(Theme.hair)
            .listRowBackground(isHover ? Theme.mist : Theme.paper)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}
