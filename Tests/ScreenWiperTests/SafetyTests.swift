import Testing
import Foundation
@testable import ScreenWiper

/// Что ScreenWiper никогда не должен предлагать удалить.
@Suite struct GuardTests {
    let home = "/Users/test"

    func blocked(_ p: String, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(Guard.reason(for: p, home: home) != nil, "должно быть защищено: \(p)", sourceLocation: sourceLocation)
    }

    func allowed(_ p: String, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(Guard.reason(for: p, home: home) == nil, "должно быть разрешено: \(p)", sourceLocation: sourceLocation)
    }

    @Test func testSystemAndHomeRootsAreProtected() {
        ["/", "/System", "/System/Library/CoreServices/Finder.app", "/usr/bin/ls", "/Applications", "/Library",
         home, home + "/Documents", home + "/Desktop", home + "/Downloads", home + "/Pictures", home + "/Music",
         home + "/Library", home + "/Library/Caches", home + "/Library/Application Support", home + "/.Trash"]
            .forEach { blocked($0) }
    }

    @Test func testTrailingSlashAndDotDotDoNotBypass() {
        blocked(home + "/Library/Caches/")
        blocked(home + "/Library/Caches/../Mail/V10/INBOX.mbox")
        blocked(home + "/Downloads/../Documents")
    }

    @Test func testCloudFoldersAreProtected() {
        blocked(home + "/Library/CloudStorage/Dropbox/report.pdf")
        blocked(home + "/Library/CloudStorage/ProtonDrive-me@proton.me/photos")
        blocked(home + "/OneDrive - Acme/Budget.xlsx")
        blocked(home + "/Proton Drive - me/notes")
        blocked(home + "/Dropbox/a.txt")
        blocked(home + "/Google Drive/My Drive/x")
    }

    @Test func testPersonalLibrariesAreProtected() {
        blocked(home + "/Pictures/Photos Library.photoslibrary")
        blocked(home + "/Pictures/Photos Library.photoslibrary/originals/A/1.heic")
        blocked(home + "/Music/Music/Media.localized/Music/song.m4a")
        blocked(home + "/Library/Mail/V10")
        blocked(home + "/Library/Messages/chat.db")
        blocked(home + "/Library/Keychains/login.keychain-db")
        blocked(home + "/.ssh/id_ed25519")
    }

    @Test func testPrinterDriversAreProtected() {
        blocked("/Library/Printers/hp")
        blocked(home + "/Library/Printers/Canon.app")
    }

    @Test func testNormalCleanupTargetsAreAllowed() {
        allowed(home + "/Library/Caches/com.google.Chrome")
        allowed(home + "/Library/Logs/DiagnosticReports")
        allowed(home + "/Library/Developer/Xcode/DerivedData")
        allowed(home + "/Library/Application Support/MobileSync/Backup/00008110-000A")
        allowed(home + "/Downloads/Installer.dmg")
        allowed(home + "/Downloads/printer-manual.pdf")
        allowed(home + "/Documents/copy of report.pdf")
        allowed(home + "/projects/app/node_modules")
        allowed("/Applications/Some App.app")
        allowed(home + "/Library/Group Containers/6N38VWS5BX.ru.keepcoder.Telegram/stable/account-1/postbox/media")
    }

    @Test func testCloudPrefixNeedsSeparator() {
        // «megaproject» и «syncthing-notes» — обычные папки, не облако
        allowed(home + "/megaproject/build")
        allowed(home + "/synced-notes/old.txt")
    }
}

/// Насколько уверенно файл в ~/Library принадлежит приложению.
@Suite struct LeftoverMatchTests {
    @Test func testExactMatches() {
        #expect(AppScanner.match(fileName: "com.acme.Editor", bundleID: "com.acme.editor", appName: "Editor") == .exact)
        #expect(AppScanner.match(fileName: "com.acme.editor.plist", bundleID: "com.acme.editor", appName: "Editor") == .exact)
        #expect(AppScanner.match(fileName: "com.acme.editor.savedState", bundleID: "com.acme.editor", appName: "Editor") == .exact)
    }

    @Test func testVendorSharedFoldersAreOnlyFuzzy() {
        #expect(AppScanner.match(fileName: "ABCDE12345.com.acme.editor.shared", bundleID: "com.acme.editor", appName: "Editor") == .fuzzy)
        #expect(AppScanner.match(fileName: "group.com.acme.editor", bundleID: "com.acme.editor", appName: "Editor") == .fuzzy)
    }

    @Test func testNameOnlyMatchIsFuzzy() {
        #expect(AppScanner.match(fileName: "Editor", bundleID: "com.acme.editor", appName: "Editor") == .fuzzy)
    }

    @Test func testShortNamesAndUnrelatedDoNotMatch() {
        #expect(AppScanner.match(fileName: "Go", bundleID: "com.acme.go", appName: "Go") == .none)
        #expect(AppScanner.match(fileName: "com.other.app", bundleID: "com.acme.editor", appName: "Editor") == .none)
    }
}

@Suite struct RecoveryTests {
    @Test func testUnlabeledItemsDefaultToPermanent() {
        let item = CleanItem(url: URL(fileURLWithPath: "/tmp/x"), title: "x", size: 1, category: "c",
                             effect: "e", risk: .safe, selected: true)
        #expect(item.recovery == .gone, "без явной пометки пункт считается невосстановимым")
    }

    @Test func testMessengerCacheNamesAreLowercased() {
        for n in Messengers.cacheFolderNames { #expect(n == n.lowercased()) }
    }
}

@Suite struct DiskLayoutTests {
    @Test func testSegmentsCoverCircleAndHitTest() {
        let a = DiskEntry(url: URL(fileURLWithPath: "/a"), size: 300, isDir: true,
                          children: [DiskEntry(url: URL(fileURLWithPath: "/a/x"), size: 300, isDir: false)])
        let b = DiskEntry(url: URL(fileURLWithPath: "/b"), size: 100, isDir: true)
        let segs = DiskLayout.segments([a, b])
        let inner = segs.filter { $0.ring == 0 }
        #expect(inner.count == 2)
        #expect(abs((inner.last?.end ?? 0) - 2 * .pi) < 1e-9)
        // Точка справа от центра (90°) попадает в первую папку: она занимает 3/4 круга
        let hit = DiskLayout.hit(CGPoint(x: 15, y: 0), segments: segs, radii: [10, 20, 30])
        #expect(hit?.entry.url.path == "/a")
        // Точка слева-сверху (315°) — во вторую
        let hit2 = DiskLayout.hit(CGPoint(x: -10, y: -10), segments: segs, radii: [10, 20, 30])
        #expect(hit2?.entry.url.path == "/b")
        // Внешнее кольцо
        let hit3 = DiskLayout.hit(CGPoint(x: 25, y: 0), segments: segs, radii: [10, 20, 30])
        #expect(hit3?.entry.url.path == "/a/x")
    }
}

/// «Очистить безопасное» берёт только отмеченное, «Безопасно» и восстанавливаемое; iCloud не трогает.
@Suite struct FullCheckTests {
    func item(_ name: String, risk: Risk, selected: Bool, recovery: Recovery) -> CleanItem {
        CleanItem(url: URL(fileURLWithPath: "/tmp/sw-test/" + name), title: name, size: 10, category: "c",
                  effect: "e", risk: risk, selected: selected, recovery: recovery)
    }

    @Test func testSafeItemsFilter() {
        let junk = ScanModel(source: "junk", scanner: { [] })
        junk.items = [
            item("cache", risk: .safe, selected: true, recovery: .rebuilds),
            item("unchecked", risk: .safe, selected: false, recovery: .rebuilds),
            item("caution", risk: .caution, selected: true, recovery: .rebuilds),
            item("unique", risk: .safe, selected: true, recovery: .gone),
            item("copy", risk: .safe, selected: true, recovery: .copyKept),
        ]
        let icloud = ScanModel(source: "icloud", action: .evict, scanner: { [] })
        icloud.items = [item("cloud", risk: .safe, selected: true, recovery: .redownload)]
        let check = FullCheckModel()
        check.sections = [.init(pane: .junk, model: junk), .init(pane: .icloud, model: icloud)]
        #expect(Set(check.safeItems.map(\.title)) == ["cache", "copy"])
    }
}

@Suite struct WhatsNewTests {
    @Test func versionsCompareByNumber() {
        #expect(WhatsNew.compare("1.10.0", "1.9.0") == .orderedDescending)
        #expect(WhatsNew.compare("1.2", "1.2.0") == .orderedSame)
        #expect(WhatsNew.compare("1.1.0", "1.2.0") == .orderedAscending)
    }

    @Test func newUserSeesNothing() {
        #expect(WhatsNew.pending(lastSeen: nil, current: "1.3.0", existingUser: false).isEmpty)
    }

    @Test func updatedUserSeesNewerReleasesOnly() {
        let fromOld = WhatsNew.pending(lastSeen: nil, current: "1.3.0", existingUser: true)
        #expect(fromOld.map(\.version).contains("1.2.0"))
        #expect(WhatsNew.pending(lastSeen: "1.2.0", current: "1.2.0", existingUser: true).isEmpty)
        #expect(WhatsNew.pending(lastSeen: "1.2.0", current: "1.3.0", existingUser: true).allSatisfy {
            WhatsNew.compare($0.version, "1.2.0") == .orderedDescending })
    }

    @Test func futureNotesAreHidden() {
        #expect(WhatsNew.pending(lastSeen: "1.0.0", current: "1.1.0", existingUser: true).isEmpty)
    }

    @Test func everyTextIsTranslated() {
        for r in WhatsNew.releases {
            for i in r.items {
                #expect(Translations.table[i.title]?.count == 4, "\(i.title)")
                #expect(Translations.table[i.text]?.count == 4, "\(i.text)")
            }
        }
    }
}
