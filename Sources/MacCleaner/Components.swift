import SwiftUI
import AppKit

// MARK: - Метка «что будет, если удалить»

struct RecoveryBadge: View {
    let recovery: Recovery

    var body: some View {
        let color: Color = {
            switch recovery {
            case .rebuilds, .copyKept: return Theme.muted
            case .redownload: return Theme.ink.opacity(0.75)
            case .gone: return Theme.red
            }
        }()
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(recovery.title)
                .font(.system(size: 10.5, design: .rounded))
                .foregroundStyle(recovery == .gone ? Theme.red : Theme.muted)
                .lineLimit(1)
        }
        .help(recovery.hint)
    }
}

// MARK: - Сканирование: что смотрим сейчас и кнопка «Отменить»

struct ScanBusyView: View {
    var text: String
    var detail: String?
    var onCancel: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            RippleField().frame(width: 160, height: 160)
            Text(text).font(Theme.strong(15)).foregroundStyle(Theme.muted)
            Text(detail ?? " ")
                .font(Theme.label(11)).foregroundStyle(Theme.muted)
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: 420)
            Button(L("Отменить"), action: onCancel)
                .buttonStyle(InkButton(kind: .outline))
                .keyboardShortcut(.cancelAction)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Экран результата после очистки

struct ResultSheet: View {
    let result: CleanResult
    @Environment(\.dismiss) private var dismiss
    @State private var appear = false

    var body: some View {
        let evict = result.action == .evict
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(Theme.mintSoft).frame(width: 96, height: 96)
                Circle().fill(Theme.gradient).frame(width: 64, height: 64)
                    .shadow(color: Theme.accent.opacity(0.35), radius: 10, x: 0, y: 4)
                Image(systemName: "checkmark").font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                Image(systemName: "sparkle").font(.system(size: 14)).foregroundStyle(Theme.mint)
                    .offset(x: 46, y: -36).opacity(appear ? 1 : 0)
                Image(systemName: "sparkle").font(.system(size: 9)).foregroundStyle(Theme.accent)
                    .offset(x: -44, y: 30).opacity(appear ? 1 : 0)
            }
            .scaleEffect(appear ? 1 : 0.6)
            .padding(.top, 8)

            VStack(spacing: 6) {
                Text(evict ? L("Оставлено только в iCloud") : L("Перемещено в Корзину"))
                    .font(Theme.label(13)).foregroundStyle(Theme.muted)
                Text(formatBytes(result.size)).font(Theme.title(34)).foregroundStyle(Theme.ink)
                Text(evict
                     ? L("{0} объектов. Файлы остались в iCloud Drive и в Finder, место на Mac уже освобождается.", result.count)
                     : L("{0} объектов. Ничего не удалено навсегда: всё лежит в Корзине, и любой файл можно вернуть в «Истории».", result.count))
                    .font(Theme.label(12.5)).foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 400)
            }

            if result.byCategory.count > 1 || !result.failed.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(result.byCategory.enumerated()), id: \.offset) { _, g in
                            HStack {
                                Text(g.0).font(Theme.label(12.5)).foregroundStyle(Theme.ink).lineLimit(1)
                                Spacer()
                                Text("\(g.1) · \(formatBytes(g.2))")
                                    .font(Theme.label(12)).foregroundStyle(Theme.muted).monospacedDigit()
                            }
                        }
                        if !result.failed.isEmpty {
                            Text(L("Не получилось ({0}): {1}", result.failed.count,
                                   result.failed.prefix(5).joined(separator: ", ") + (result.failed.count > 5 ? "…" : "")))
                                .font(Theme.label(11.5)).foregroundStyle(Theme.red)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 4)
                            Text(L("Обычно нужен «Полный доступ к диску», файл занят другим приложением или защищён ScreenWiper."))
                                .font(Theme.label(11)).foregroundStyle(Theme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(14)
                }
                .frame(maxHeight: 130)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.mist))
            }

            if !evict {
                Text(L("На диске место появится, когда ты очистишь Корзину. ScreenWiper никогда не очищает её сам."))
                    .font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if result.permanentCount > 0 {
                    Text(L("Среди удалённого {0} пунктов с уникальными данными — проверь их до очистки Корзины.", result.permanentCount))
                        .font(Theme.label(12)).foregroundStyle(Theme.red)
                        .multilineTextAlignment(.center)
                }
            }

            HStack(spacing: 10) {
                if !evict {
                    Button { navigate(to: .history); dismiss() } label: {
                        Label(L("Открыть Историю"), systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(InkButton(kind: .outline))
                    Button(L("Открыть Корзину")) {
                        NSWorkspace.shared.open(FS.home.appendingPathComponent(".Trash"))
                    }
                    .buttonStyle(InkButton(kind: .outline))
                }
                Button(L("Готово")) { dismiss() }
                    .buttonStyle(InkButton(kind: .primary))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(28)
        .frame(width: 500)
        .background(Theme.card)
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { appear = true } }
    }
}
