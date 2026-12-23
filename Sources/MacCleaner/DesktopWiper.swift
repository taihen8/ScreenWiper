import SwiftUI
import AppKit
import CoreServices

// MARK: - Desktop Wiper: раскладывает файлы рабочего стола по папкам

struct DesktopFile: Identifiable {
    let id = UUID()
    let url: URL
    let folder: String          // куда поедет: Screenshots, Sheets…
    let keepReason: String?     // не nil — файл не трогаем
    let useCount: Int
    var selected: Bool

    var name: String { url.lastPathComponent }
}

struct DesktopMove: Codable {
    let from: String
    let to: String
}

struct DesktopUndoLog: Codable {
    let date: Date
    let moves: [DesktopMove]
    let createdFolders: [String]
}

enum DesktopSorter {
    static var desktop: URL { FS.home.appendingPathComponent("Desktop") }

    /// Папки, которые создаёт сортировщик (в порядке показа).
    static let folderOrder = ["Screenshots", "Screen Recordings", "Images", "Videos", "Audio",
                              "Documents", "Sheets", "Presentations", "Archives", "Installers",
                              "Code", "Other"]

    static let ext: [String: Set<String>] = [
        "Images": ["png", "jpg", "jpeg", "heic", "heif", "gif", "webp", "tiff", "tif", "bmp", "svg",
                   "raw", "cr2", "nef", "arw", "dng", "psd", "ai", "sketch", "fig", "ico", "icns"],
        "Videos": ["mov", "mp4", "m4v", "avi", "mkv", "webm", "wmv", "flv", "mpg", "mpeg"],
        "Audio": ["mp3", "m4a", "wav", "aac", "flac", "aiff", "aif", "ogg", "opus"],
        "Documents": ["pdf", "doc", "docx", "pages", "txt", "rtf", "rtfd", "md", "odt", "epub", "tex"],
        "Sheets": ["xls", "xlsx", "xlsm", "csv", "tsv", "numbers", "ods"],
        "Presentations": ["ppt", "pptx", "key", "odp"],
        "Archives": ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz"],
        "Installers": ["dmg", "pkg", "mpkg", "iso"],
        "Code": ["swift", "py", "js", "ts", "jsx", "tsx", "json", "html", "css", "sh", "rb", "go",
                 "rs", "java", "kt", "c", "cpp", "h", "m", "php", "sql", "yml", "yaml", "xml", "ipynb"],
    ]

    static let incomplete: Set<String> = ["download", "crdownload", "part", "partial", "opdownload"]

    static func spotlight(_ url: URL) -> (useCount: Int, isScreenCapture: Bool) {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return (0, false) }
        let count = (MDItemCopyAttribute(item, "kMDItemUseCount" as CFString) as? NSNumber)?.intValue ?? 0
        let shot = (MDItemCopyAttribute(item, "kMDItemIsScreenCapture" as CFString) as? NSNumber)?.boolValue ?? false
        return (count, shot)
    }

    static func folder(for url: URL, isScreenCapture: Bool) -> String {
        let n = url.lastPathComponent.lowercased()
        let e = url.pathExtension.lowercased()
        let videoExt = ext["Videos"] ?? []
        if n.hasPrefix("screen recording") || n.hasPrefix("запись экрана") || n.hasPrefix("запис екрана")
            || n.hasPrefix("bildschirmaufnahme") || n.hasPrefix("grabación de pantalla")
            || ((isScreenCapture || ClutterScanner.screenshotPrefixes.contains(where: { n.hasPrefix($0) })) && videoExt.contains(e)) {
            return "Screen Recordings"
        }
        if isScreenCapture || ClutterScanner.screenshotPrefixes.contains(where: { n.hasPrefix($0) }) {
            return "Screenshots"
        }
        for (f, set) in ext where set.contains(e) { return f }
        return "Other"
    }

    /// Позиции иконок на рабочем столе от Finder. Ключ — имя файла.
    /// Координаты в точках от левого верхнего угла главного экрана.
    /// nil — Finder не ответил (нет доступа к Автоматизации).
    static func iconPositions() -> [String: CGPoint]? {
        let src = """
        set out to ""
        tell application "Finder"
            repeat with i in (get every item of desktop)
                try
                    set p to desktop position of i
                    set out to out & (name of i) & tab & (item 1 of p) & tab & (item 2 of p) & linefeed
                end try
            end repeat
        end tell
        return out
        """
        var err: NSDictionary?
        guard let script = NSAppleScript(source: src) else { return nil }
        let res = script.executeAndReturnError(&err)
        if err != nil { return nil }
        var map: [String: CGPoint] = [:]
        for line in (res.stringValue ?? "").split(separator: "\n") {
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard parts.count >= 3,
                  let x = Double(parts[parts.count - 2].trimmingCharacters(in: .whitespaces)),
                  let y = Double(parts[parts.count - 1].trimmingCharacters(in: .whitespaces)) else { continue }
            let name = parts.dropLast(2).joined(separator: "\t")
            map[name.precomposedStringWithCanonicalMapping] = CGPoint(x: x, y: y)
        }
        return map
    }

    /// Ставит папки сортировщика ровной колонкой в правый верхний угол рабочего стола
    /// (в порядке folderOrder). Не сработает, если в Finder включено «Упорядочить по…».
    static func arrangeFolders(_ names: [String]) {
        let ordered = folderOrder.filter { names.contains($0) && FS.exists(desktop.appendingPathComponent($0)) }
        guard !ordered.isEmpty else { return }
        let list = ordered.map { "\"\($0)\"" }.joined(separator: ", ")
        let src = """
        tell application "Finder"
            set b to bounds of window of desktop
            set w to item 3 of b
            set sz to 64
            set ts to 12
            try
                set sz to icon size of icon view options of window of desktop
                set ts to text size of icon view options of window of desktop
            end try
            set stepY to sz + ts * 2 + 30
            set stepX to sz + 60
            set x to w - (stepX div 2) - 10
            set y to (sz div 2) + 20
            repeat with n in {\(list)}
                try
                    set desktop position of folder (n as text) of desktop to {x, y}
                    set y to y + stepY
                end try
            end repeat
        end tell
        """
        var err: NSDictionary?
        NSAppleScript(source: src)?.executeAndReturnError(&err)
    }

    static func scan(positions: [String: CGPoint]?, leftLimit: CGFloat) -> [DesktopFile] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .isAliasFileKey, .isHiddenKey]
        let kids = (try? FS.fm.contentsOfDirectory(at: desktop, includingPropertiesForKeys: keys,
                                                   options: [.skipsHiddenFiles])) ?? []
        var out: [DesktopFile] = []
        for u in kids {
            guard let v = try? u.resourceValues(forKeys: Set(keys)) else { continue }
            if v.isHidden == true || v.isSymbolicLink == true || v.isAliasFile == true { continue }
            if v.isDirectory == true && v.isPackage != true { continue }   // папки не трогаем
            let e = u.pathExtension.lowercased()
            if e == "app" { continue }                                     // приложения тоже
            if Exclusions.isExcluded(u) { continue }                       // «никогда не трогать»

            let md = spotlight(u)
            let target = folder(for: u, isScreenCapture: md.isScreenCapture)
            var reason: String?
            let key = u.lastPathComponent.precomposedStringWithCanonicalMapping

            if incomplete.contains(e) {
                reason = L("Ещё скачивается")
            } else if let positions {
                if let p = positions[key] {
                    if p.x < leftLimit { reason = L("Лежит в левой части стола") }
                } else {
                    reason = L("Finder не сообщил позицию — не трогаем на всякий случай")
                }
            }
            out.append(DesktopFile(url: u, folder: target, keepReason: reason,
                                   useCount: md.useCount, selected: reason == nil))
        }
        return out.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func uniqueDestination(_ dir: URL, _ name: String) -> URL {
        var dst = dir.appendingPathComponent(name)
        guard FS.exists(dst) else { return dst }
        let base = (name as NSString).deletingPathExtension
        let e = (name as NSString).pathExtension
        var i = 2
        repeat {
            let n = e.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(e)"
            dst = dir.appendingPathComponent(n)
            i += 1
        } while FS.exists(dst)
        return dst
    }

    static var undoURL: URL {
        FS.lib("Application Support/ScreenWiper/desktop-wiper-undo.json")
    }
    static var oldUndoURL: URL {
        FS.lib("Application Support/MacWiper/desktop-wiper-undo.json")
    }

    static func loadUndo() -> DesktopUndoLog? {
        // Журнал мог остаться от версии под именем MacWiper — переносим.
        if !FS.exists(undoURL), FS.exists(oldUndoURL) {
            try? FS.fm.createDirectory(at: undoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FS.fm.moveItem(at: oldUndoURL, to: undoURL)
        }
        guard let d = try? Data(contentsOf: undoURL) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(DesktopUndoLog.self, from: d)
    }

    static func saveUndo(_ log: DesktopUndoLog?) {
        guard let log else { try? FS.fm.removeItem(at: undoURL); return }
        try? FS.fm.createDirectory(at: undoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(log) { try? d.write(to: undoURL) }
    }
}

final class DesktopWiperModel: ObservableObject {
    @Published var files: [DesktopFile] = []
    @Published var isBusy = false
    @Published var hasScanned = false
    @Published var status: String?
    @Published var positionsAvailable = true
    @Published var undo: DesktopUndoLog? = DesktopSorter.loadUndo()

    var toMove: [DesktopFile] { files.filter { $0.keepReason == nil && $0.selected } }
    var kept: [DesktopFile] { files.filter { $0.keepReason != nil } }

    func indices(in folder: String) -> [Int] {
        files.indices.filter { files[$0].keepReason == nil && files[$0].folder == folder }
    }

    var folders: [String] {
        let used = Set(files.filter { $0.keepReason == nil }.map(\.folder))
        return DesktopSorter.folderOrder.filter { used.contains($0) }
    }

    func scan(leftFraction: Double) {
        isBusy = true
        // Finder и NSScreen — на главном потоке.
        let positions = DesktopSorter.iconPositions()
        positionsAvailable = positions != nil
        let width = (NSScreen.screens.first ?? NSScreen.main)?.frame.width ?? 1440
        let leftLimit = width * CGFloat(leftFraction)
        DispatchQueue.global(qos: .userInitiated).async {
            let res = DesktopSorter.scan(positions: positions, leftLimit: leftLimit)
            DispatchQueue.main.async {
                self.files = res
                self.isBusy = false
                self.hasScanned = true
            }
        }
    }

    func sort() {
        let targets = toMove
        guard !targets.isEmpty, positionsAvailable else { return }
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let desk = DesktopSorter.desktop
            var moves: [DesktopMove] = []
            var created: [String] = []
            var failed: [String] = []
            for f in targets {
                let dir = desk.appendingPathComponent(f.folder)
                do {
                    if !FS.exists(dir) {
                        try FS.fm.createDirectory(at: dir, withIntermediateDirectories: false)
                        created.append(dir.path)
                    }
                    let dst = DesktopSorter.uniqueDestination(dir, f.name)
                    try FS.fm.moveItem(at: f.url, to: dst)
                    moves.append(DesktopMove(from: f.url.path, to: dst.path))
                } catch {
                    failed.append(f.name)
                }
            }
            // Дописываем к прошлому журналу, чтобы «Вернуть как было» откатывало все сортировки подряд.
            let prev = DesktopSorter.loadUndo()
            let log = moves.isEmpty ? nil : DesktopUndoLog(date: Date(),
                                                         moves: (prev?.moves ?? []) + moves,
                                                         createdFolders: (prev?.createdFolders ?? []) + created)
            if log != nil { DesktopSorter.saveUndo(log) }
            let usedFolders = Array(Set(targets.map(\.folder)))
            DispatchQueue.main.async {
                if let log { self.undo = log }
                // Даём Finder заметить новые папки, потом ставим их колонкой справа сверху.
                if !moves.isEmpty {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        DesktopSorter.arrangeFolders(usedFolders)
                    }
                }
                let moved = Set(moves.map(\.from))
                self.files.removeAll { moved.contains($0.url.path) }
                self.isBusy = false
                var msg = L("Разложено файлов: {0}. Если что-то не так — «Вернуть как было».", moves.count)
                if !failed.isEmpty {
                    msg += L("\nНе удалось переместить ({0}): {1}", failed.count, failed.prefix(5).joined(separator: ", "))
                        + (failed.count > 5 ? "…" : "")
                }
                self.status = msg
            }
        }
    }

    func revert(leftFraction: Double) {
        guard let log = undo else { return }
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async {
            var back = 0
            var failed: [String] = []
            for m in log.moves.reversed() {
                let from = URL(fileURLWithPath: m.from)
                let to = URL(fileURLWithPath: m.to)
                guard FS.exists(to) else { failed.append(to.lastPathComponent); continue }
                let dst = FS.exists(from)
                    ? DesktopSorter.uniqueDestination(from.deletingLastPathComponent(), from.lastPathComponent)
                    : from
                do { try FS.fm.moveItem(at: to, to: dst); back += 1 } catch { failed.append(to.lastPathComponent) }
            }
            // Удаляем только созданные нами папки и только если они пустые.
            for p in log.createdFolders {
                let u = URL(fileURLWithPath: p)
                let rest = ((try? FS.fm.contentsOfDirectory(atPath: p)) ?? []).filter { $0 != ".DS_Store" && $0 != ".localized" }
                if rest.isEmpty { try? FS.fm.removeItem(at: u) }
            }
            DesktopSorter.saveUndo(nil)
            DispatchQueue.main.async {
                self.undo = nil
                self.isBusy = false
                var msg = L("Возвращено на рабочий стол: {0}.", back)
                if !failed.isEmpty { msg += L(" Не нашлись или не переместились: {0}.", failed.prefix(5).joined(separator: ", ")) }
                self.status = msg
                self.scan(leftFraction: leftFraction)
            }
        }
    }
}

// MARK: - Экран

struct DesktopWiperView: View {
    @ObservedObject var model: DesktopWiperModel
    @AppStorage("wiperLeftFraction") private var leftFraction = 0.33
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Desktop Wiper",
                         subtitle: L("Раскладывает файлы с рабочего стола по папкам Screenshots, Sheets, Documents и т.д. Не трогает всё в левой части стола, папки и приложения. Ничего не удаляется — только перемещается.")) {
                if model.hasScanned && !model.files.isEmpty {
                    Button { rescan() } label: { Label(L("Проверить ещё раз"), systemImage: "arrow.clockwise") }
                        .buttonStyle(InkButton(kind: .outline))
                        .keyboardShortcut("r")
                        .disabled(model.isBusy)
                }
            }

            HStack(spacing: 28) {
                HStack(spacing: 8) {
                    Text(L("Левая зона стола")).foregroundStyle(Theme.muted)
                    Slider(value: $leftFraction, in: 0.15...0.6, step: 0.05).frame(width: 130)
                    Text("\(Int(leftFraction * 100))%").font(Theme.strong(12.5)).monospacedDigit()
                        .foregroundStyle(Theme.ink).frame(width: 40, alignment: .leading)
                }
                Spacer()
            }
            .font(Theme.label(12.5))
            .card(padding: 12, radius: 16)
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
            .onChange(of: leftFraction) { _ in if model.hasScanned { rescan() } }

            if !model.positionsAvailable {
                HStack(spacing: 12) {
                    IconBubble(systemName: "lock", tint: Theme.amber, size: 28)
                    Text(L("Нет доступа к Finder, поэтому непонятно, что лежит слева — сортировка выключена. Разреши ScreenWiper управлять Finder: Настройки → Конфиденциальность → Автоматизация."))
                        .font(Theme.label(12)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(L("Открыть настройки")) {
                        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                            NSWorkspace.shared.open(u)
                        }
                    }
                    .buttonStyle(InkButton(kind: .outline))
                }
                .card(padding: 12, radius: 16)
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
            }

            if let s = model.status { StatusNote(text: s) }

            if model.isBusy {
                BusyView(text: L("Смотрю на рабочий стол…"))
            } else if !model.hasScanned {
                EmptyState(text: L("Сначала покажу план, ничего не двигая"), icon: "menubar.dock.rectangle", button: L("Проверить")) { rescan() }
            } else if model.files.isEmpty {
                EmptyState(text: L("На рабочем столе нечего раскладывать"), icon: "checkmark.seal", button: L("Проверить ещё раз")) { rescan() }
            } else {
                CardScroll {
                    ForEach(model.folders, id: \.self) { folder in
                        let idx = model.indices(in: folder)
                        GroupCard(title: "Desktop / \(folder)", detail: "\(idx.count)") {
                            ForEach(idx, id: \.self) { i in
                                RowLine()
                                Toggle(isOn: $model.files[i].selected) {
                                    HStack(spacing: 0) {
                                        Text(model.files[i].name)
                                            .font(Theme.label(13)).foregroundStyle(Theme.ink)
                                            .lineLimit(1).truncationMode(.middle)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.vertical, 8)
                                }
                                .toggleStyle(InkCheckbox())
                                .contextMenu {
                                    Button(L("Открыть")) { NSWorkspace.shared.open(model.files[i].url) }
                                    Button(L("Показать в Finder")) { revealInFinder(model.files[i].url) }
                                }
                            }
                        }
                    }
                    let kept = model.kept
                    if !kept.isEmpty {
                        GroupCard(title: L("Не трогаем"), detail: "\(kept.count)") {
                            ForEach(kept) { f in
                                RowLine()
                                HStack(spacing: 12) {
                                    Image(systemName: "lock").font(.system(size: 11))
                                        .foregroundStyle(Theme.muted).frame(width: 17)
                                    Text(f.name).font(Theme.label(13)).foregroundStyle(Theme.ink)
                                        .lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    Text(f.keepReason ?? "").font(Theme.label(11.5)).foregroundStyle(Theme.muted)
                                }
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                                .contextMenu { Button(L("Показать в Finder")) { revealInFinder(f.url) } }
                            }
                        }
                    }
                }
            }

            let moving = model.toMove
            // До первой проверки панель нужна, только если есть что вернуть.
            if model.undo != nil || (model.hasScanned && !model.files.isEmpty) {
                BottomBar {
                    if model.hasScanned {
                        BarTotal(caption: L("ПЕРЕМЕСТИТСЯ · {0} ПАПОК", Set(moving.map(\.folder)).count),
                                 value: L("{0} файлов", moving.count))
                    }
                    Spacer()
                    if model.undo != nil {
                        Button(L("Вернуть как было")) { model.revert(leftFraction: leftFraction) }
                            .buttonStyle(InkButton(kind: .outline))
                            .disabled(model.isBusy)
                    }
                    if model.hasScanned {
                        // Мятная, а не коралловая: файлы только перемещаются.
                        Button(L("Рассортировать рабочий стол")) { confirm = true }
                            .buttonStyle(InkButton(kind: .primary, large: true))
                            .disabled(model.isBusy || moving.isEmpty || !model.positionsAvailable)
                    }
                }
            }
        }
        .confirmationDialog(L("Разложить {0} файлов по папкам на рабочем столе?", model.toMove.count),
                            isPresented: $confirm) {
            Button(L("Рассортировать")) { model.sort() }
            Button(L("Отмена"), role: .cancel) {}
        } message: {
            Text(L("Файлы только перемещаются, ничего не удаляется. Отменить можно кнопкой «Вернуть как было»."))
        }
    }

    private func rescan() { model.scan(leftFraction: leftFraction) }
}
