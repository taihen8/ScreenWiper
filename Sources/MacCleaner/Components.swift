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
                .font(.system(size: 10))
                .foregroundStyle(recovery == .gone ? Theme.red : Theme.muted)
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
            Text(text).font(Theme.title(16)).foregroundStyle(Theme.muted)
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

    var body: some View {
        let evict = result.action == .evict
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(evict ? L("Оставлено только в iCloud") : L("Перемещено в Корзину"))
                    .font(.system(size: 10, weight: .medium)).tracking(1.2).foregroundStyle(Theme.muted)
                Text(formatBytes(result.size)).font(Theme.title(40)).foregroundStyle(Theme.ink)
                Rectangle().fill(Theme.red).frame(width: 28, height: 1)
                Text(evict
                     ? L("{0} объектов. Файлы остались в iCloud Drive и в Finder, место на Mac уже освобождается.", result.count)
                     : L("{0} объектов. Ничего не удалено навсегда: всё лежит в Корзине, и любой файл можно вернуть в «Истории».", result.count))
                    .font(Theme.label(12.5)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(28)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.hair).frame(height: 0.5) }

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(result.byCategory.enumerated()), id: \.offset) { _, g in
                        HStack {
                            Text(g.0).font(.system(size: 13)).foregroundStyle(Theme.ink).lineLimit(1)
                            Spacer()
                            Text("\(g.1) · \(formatBytes(g.2))")
                                .font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.muted)
                        }
                    }
                    if !result.failed.isEmpty {
                        Text(L("Не получилось ({0}): {1}", result.failed.count,
                               result.failed.prefix(5).joined(separator: ", ") + (result.failed.count > 5 ? "…" : "")))
                            .font(Theme.label(11.5)).foregroundStyle(Theme.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 6)
                        Text(L("Обычно нужен «Полный доступ к диску», файл занят другим приложением или защищён ScreenWiper."))
                            .font(Theme.label(11)).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 10) {
                if !evict {
                    Text(L("На диске место появится, когда ты очистишь Корзину. ScreenWiper никогда не очищает её сам."))
                        .font(Theme.label(12)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if result.permanentCount > 0 {
                        Text(L("Среди удалённого {0} пунктов с уникальными данными — проверь их до очистки Корзины.", result.permanentCount))
                            .font(Theme.label(12)).foregroundStyle(Theme.red)
                    }
                }
                HStack {
                    if !evict {
                        Button(L("Открыть Историю")) { navigate(to: .history); dismiss() }
                            .buttonStyle(InkButton(kind: .outline))
                        Button(L("Открыть Корзину")) {
                            NSWorkspace.shared.open(FS.home.appendingPathComponent(".Trash"))
                        }
                        .buttonStyle(InkButton(kind: .outline))
                    }
                    Spacer()
                    Button(L("Готово")) { dismiss() }
                        .buttonStyle(InkButton(kind: .primary))
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(28)
            .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 0.5) }
        }
        .frame(width: 520, height: 480)
        .background(Theme.paper)
    }
}
