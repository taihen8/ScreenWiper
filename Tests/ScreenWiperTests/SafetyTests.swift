import XCTest
@testable import ScreenWiper

/// Что ScreenWiper никогда не должен предлагать удалить.
final class GuardTests: XCTestCase {
    let home = "/Users/test"

    func blocked(_ p: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertNotNil(Guard.reason(for: p, home: home), "должно быть защищено: \(p)", file: file, line: line)
    }

    func allowed(_ p: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertNil(Guard.reason(for: p, home: home), "должно быть разрешено: \(p)", file: file, line: line)
    }

    func testSystemAndHomeRootsAreProtected() {
        ["/", "/System", "/System/Library/CoreServices/Finder.app", "/usr/bin/ls", "/Applications", "/Library",
         home, home + "/Documents", home + "/Desktop", home + "/Downloads", home + "/Pictures", home + "/Music",
         home + "/Library", home + "/Library/Caches", home + "/Library/Application Support", home + "/.Trash"]
            .forEach { blocked($0) }
    }

    func testTrailingSlashAndDotDotDoNotBypass() {
        blocked(home + "/Library/Caches/")
        blocked(home + "/Library/Caches/../Mail/V10/INBOX.mbox")
        blocked(home + "/Downloads/../Documents")
    }

    func testCloudFoldersAreProtected() {
        blocked(home + "/Library/CloudStorage/Dropbox/report.pdf")
        blocked(home + "/Library/CloudStorage/ProtonDrive-me@proton.me/photos")
        blocked(home + "/OneDrive - Acme/Budget.xlsx")
        blocked(home + "/Proton Drive - me/notes")
        blocked(home + "/Dropbox/a.txt")
        blocked(home + "/Google Drive/My Drive/x")
    }

    func testPersonalLibrariesAreProtected() {
        blocked(home + "/Pictures/Photos Library.photoslibrary")
        blocked(home + "/Pictures/Photos Library.photoslibrary/originals/A/1.heic")
        blocked(home + "/Music/Music/Media.localized/Music/song.m4a")
        blocked(home + "/Library/Mail/V10")
        blocked(home + "/Library/Messages/chat.db")
        blocked(home + "/Library/Keychains/login.keychain-db")
        blocked(home + "/.ssh/id_ed25519")
    }

    func testPrinterDriversAreProtected() {
        blocked("/Library/Printers/hp")
        blocked(home + "/Library/Printers/Canon.app")
    }

    func testNormalCleanupTargetsAreAllowed() {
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

    func testCloudPrefixNeedsSeparator() {
        // «megaproject» и «syncthing-notes» — обычные папки, не облако
        allowed(home + "/megaproject/build")
        allowed(home + "/synced-notes/old.txt")
    }
}

/// Насколько уверенно файл в ~/Library принадлежит приложению.
final class LeftoverMatchTests: XCTestCase {
    func testExactMatches() {
        XCTAssertEqual(AppScanner.match(fileName: "com.acme.Editor", bundleID: "com.acme.editor", appName: "Editor"), .exact)
        XCTAssertEqual(AppScanner.match(fileName: "com.acme.editor.plist", bundleID: "com.acme.editor", appName: "Editor"), .exact)
        XCTAssertEqual(AppScanner.match(fileName: "com.acme.editor.savedState", bundleID: "com.acme.editor", appName: "Editor"), .exact)
    }

    func testVendorSharedFoldersAreOnlyFuzzy() {
        XCTAssertEqual(AppScanner.match(fileName: "ABCDE12345.com.acme.editor.shared", bundleID: "com.acme.editor", appName: "Editor"), .fuzzy)
        XCTAssertEqual(AppScanner.match(fileName: "group.com.acme.editor", bundleID: "com.acme.editor", appName: "Editor"), .fuzzy)
    }

    func testNameOnlyMatchIsFuzzy() {
        XCTAssertEqual(AppScanner.match(fileName: "Editor", bundleID: "com.acme.editor", appName: "Editor"), .fuzzy)
    }

    func testShortNamesAndUnrelatedDoNotMatch() {
        XCTAssertEqual(AppScanner.match(fileName: "Go", bundleID: "com.acme.go", appName: "Go"), .none)
        XCTAssertEqual(AppScanner.match(fileName: "com.other.app", bundleID: "com.acme.editor", appName: "Editor"), .none)
    }
}

final class RecoveryTests: XCTestCase {
    func testUnlabeledItemsDefaultToPermanent() {
        let item = CleanItem(url: URL(fileURLWithPath: "/tmp/x"), title: "x", size: 1, category: "c",
                             effect: "e", risk: .safe, selected: true)
        XCTAssertEqual(item.recovery, .gone, "без явной пометки пункт считается невосстановимым")
    }

    func testMessengerCacheNamesAreLowercased() {
        for n in Messengers.cacheFolderNames { XCTAssertEqual(n, n.lowercased()) }
    }
}

final class DiskLayoutTests: XCTestCase {
    func testSegmentsCoverCircleAndHitTest() {
        let a = DiskEntry(url: URL(fileURLWithPath: "/a"), size: 300, isDir: true,
                          children: [DiskEntry(url: URL(fileURLWithPath: "/a/x"), size: 300, isDir: false)])
        let b = DiskEntry(url: URL(fileURLWithPath: "/b"), size: 100, isDir: true)
        let segs = DiskLayout.segments([a, b])
        let inner = segs.filter { $0.ring == 0 }
        XCTAssertEqual(inner.count, 2)
        XCTAssertEqual(inner.last?.end ?? 0, 2 * .pi, accuracy: 1e-9)
        // Точка справа от центра (90°) попадает в первую папку: она занимает 3/4 круга
        let hit = DiskLayout.hit(CGPoint(x: 15, y: 0), segments: segs, radii: [10, 20, 30])
        XCTAssertEqual(hit?.entry.url.path, "/a")
        // Точка слева-сверху (315°) — во вторую
        let hit2 = DiskLayout.hit(CGPoint(x: -10, y: -10), segments: segs, radii: [10, 20, 30])
        XCTAssertEqual(hit2?.entry.url.path, "/b")
        // Внешнее кольцо
        let hit3 = DiskLayout.hit(CGPoint(x: 25, y: 0), segments: segs, radii: [10, 20, 30])
        XCTAssertEqual(hit3?.entry.url.path, "/a/x")
    }
}
