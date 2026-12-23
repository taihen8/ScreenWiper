import Testing
import Foundation
@testable import ScreenWiper

@Suite struct AIAgentTests {
    let day: TimeInterval = 86_400
    func e(_ p: String, _ daysAgo: Double) -> (path: String, modified: Date) {
        (p, Date(timeIntervalSince1970: 1_000_000_000 - daysAgo * day))
    }

    @Test func onlyVersionsOlderThanTheLiveOneAreOffered() {
        let list = [e("/v/1", 30), e("/v/2", 20), e("/v/3", 10), e("/v/4", 1)]
        // 4 скачана, но ещё не используется: не трогаем
        #expect(AIAgentScanner.superseded(list, live: ["/v/3/bin/tool"]) == ["/v/1", "/v/2"])
    }

    @Test func runningOldVersionIsKept() {
        let list = [e("/v/1", 30), e("/v/2", 20), e("/v/3", 10)]
        #expect(AIAgentScanner.superseded(list, live: ["/v/3", "/v/1"]) == ["/v/2"])
    }

    @Test func nothingIsOfferedWhenLiveVersionIsUnknown() {
        let list = [e("/v/1", 30), e("/v/10", 20)]
        #expect(AIAgentScanner.superseded(list, live: []).isEmpty)
        #expect(AIAgentScanner.superseded(list, live: ["/v/100"]).isEmpty)
    }

    /// Новая раскладка Claude Code: versions/<v> — ссылка внутрь versions/bundles/<v>/claude.app.
    @Test func bundledVersionsAreOfferedWhole() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("sw-ai-" + UUID().uuidString).resolvingSymlinksInPath()
        defer { try? fm.removeItem(at: root) }
        for v in ["2", "3"] {
            let bin = root.appendingPathComponent("bundles/\(v)/claude.app/Contents/MacOS")
            try fm.createDirectory(at: bin, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: bin.appendingPathComponent("claude"))
            try fm.createSymbolicLink(at: root.appendingPathComponent(v), withDestinationURL: bin.appendingPathComponent("claude"))
        }
        try Data("x".utf8).write(to: root.appendingPathComponent("1"))   // старая раскладка: просто файл

        let (units, links) = AIAgentScanner.installed(in: root)
        let base = root.path
        #expect(Set(units.map(\.path)) == [base + "/1", base + "/bundles/2", base + "/bundles/3"])
        #expect(links[base + "/bundles/2"]?.map(\.lastPathComponent) == ["2"])

        let live = root.appendingPathComponent("3").resolvingSymlinksInPath().path
        let dates = units.map { (path: $0.path, modified: Date(timeIntervalSince1970: Double($0.lastPathComponent)! * 1000)) }
        #expect(Set(AIAgentScanner.superseded(dates, live: [live])) == [base + "/1", base + "/bundles/2"])
    }

    @Test func recentCodexMonthsAreKept() {
        #expect(!AIAgentScanner.isOldMonth(year: 2026, month: 12, nowYear: 2027, nowMonth: 1))
        #expect(AIAgentScanner.isOldMonth(year: 2026, month: 11, nowYear: 2027, nowMonth: 1))
    }

    @Test func agentSettingsKeysAndMemoryAreProtected() {
        let home = "/Users/test"
        for p in ["/.claude", "/.claude.json", "/.claude/settings.json", "/.claude/.credentials.json", "/.claude/CLAUDE.md",
                  "/.claude/projects", "/.claude/projects/-Users-test-app", "/.claude/projects/-Users-test-app/memory/MEMORY.md",
                  "/.codex", "/.codex/auth.json", "/.codex/config.toml", "/.codex/sessions"] {
            #expect(Guard.reason(for: home + p, home: home) != nil, "\(p)")
        }
        for p in ["/.claude/debug", "/.claude/projects/-Users-test-app/abc.jsonl", "/.codex/sessions/2026/01", "/.codex/log",
                  "/.local/share/claude/versions/2.0.1"] {
            #expect(Guard.reason(for: home + p, home: home) == nil, "\(p)")
        }
    }
}

@Suite struct IntelAppTests {
    @Test func architectures() {
        #expect(IntelApps.isIntelOnly([0x0100_0007]))
        #expect(!IntelApps.isIntelOnly([0x0100_0007, 0x0100_000C]))
        #expect(!IntelApps.isIntelOnly([0x0100_000C]))
        #expect(!IntelApps.isIntelOnly([]))
    }
}

@Suite struct DuplicateSizeTests {
    func item(_ size: Int64, shared: Bool) -> CleanItem {
        CleanItem(url: URL(fileURLWithPath: "/tmp/x"), title: "x", size: size, category: "c", effect: "e",
                  risk: .safe, selected: true, recovery: .copyKept, mayShareSpace: shared)
    }

    @Test func clonesAreNotCountedAsFreedSpace() {
        let list = [item(100, shared: false), item(900, shared: true)]
        #expect(list.reliableSize == 100)
        #expect(list.sizeText != formatBytes(1000))
        #expect([item(100, shared: false)].sizeText == formatBytes(100))
    }

    /// Проверяем на настоящем диске: копия через clonefile помечена, обычная запись — нет.
    @Test func systemReportsClones() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sw-clone-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let data = Data((0..<2_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let a = dir.appendingPathComponent("a"), plain = dir.appendingPathComponent("plain"), clone = dir.appendingPathComponent("clone")
        try data.write(to: a)
        try data.write(to: plain)
        guard clonefile(a.path, clone.path, 0) == 0 else { return }   // не APFS
        func shares(_ u: URL) throws -> Bool? { try u.resourceValues(forKeys: [.mayShareFileContentKey]).mayShareFileContent }
        #expect(try shares(clone) == true)
        #expect(try shares(plain) == false)
    }
}

@Suite struct GrowthTests {
    func snap(_ hours: Double, _ sizes: [String: Int64], unreadable: [String] = [], full: Bool = true) -> GrowthSnapshot {
        GrowthSnapshot(date: Date(timeIntervalSince1970: 1_000_000_000 + hours * 3600), sizes: sizes,
                       unreadable: unreadable, fullAccess: full)
    }

    @Test func growthNewAndShrunk() {
        let r = Growth.compare(snap(0, ["/a": 100, "/b": 500, "/c": 10]), snap(1, ["/a": 400, "/b": 100, "/c": 15, "/d": 200]), minDelta: 50)
        #expect(r.map(\.path) == ["/a", "/d", "/b"])
        #expect(r.map(\.delta) == [300, 200, -400])
        #expect(r[1].isNew)
    }

    @Test func unreadableFoldersAreNotReportedAsGrowth() {
        let old = snap(0, ["/a": 1], unreadable: ["/lib", "/x"])
        let new = snap(1, ["/a": 1, "/lib/app": 900, "/x": 900])
        #expect(Growth.compare(old, new, minDelta: 50).isEmpty)
    }

    @Test func baselinePrefersADayOldAndSameAccess() {
        let noAccess = snap(-60, [:], full: false), old = snap(-48, [:]), recent = snap(-2, [:]), now = snap(0, [:])
        #expect(Growth.defaultBaseline(for: now, in: [noAccess, old, recent, now])?.id == old.id)
        #expect(Growth.defaultBaseline(for: now, in: [recent, now])?.id == recent.id)
        #expect(Growth.defaultBaseline(for: now, in: [noAccess, now]) == nil)
    }

    @Test func pruneDropsFrequentSnapshotsButKeepsFirstAndLast() {
        let list = [snap(0, [:]), snap(10, [:]), snap(10.5, [:]), snap(20, [:])]
        #expect(Growth.prune(list).map(\.id) == [list[0].id, list[2].id, list[3].id])
        #expect(Growth.prune((0..<50).map { snap(Double($0) * 5, [:]) }).count == Growth.limit)
    }
}

@Suite struct UpdateCheckTests {
    func json(_ tag: String, _ url: String) -> Data { Data(#"{"tag_name":"\#(tag)","html_url":"\#(url)"}"#.utf8) }

    @Test func parsesOwnReleasesOnly() {
        let ok = UpdateCheck.parse(json("v1.4.0", "https://github.com/taihen8/ScreenWiper/releases/tag/v1.4.0"))
        #expect(ok?.version == "1.4.0")
        #expect(UpdateCheck.parse(json("v9", "https://github.com/evil/ScreenWiper/releases/tag/v9")) == nil)
        #expect(UpdateCheck.parse(json("v9", "http://github.com/taihen8/ScreenWiper/releases/tag/v9")) == nil)
        #expect(UpdateCheck.parse(json("latest", "https://github.com/taihen8/ScreenWiper/releases/tag/latest")) == nil)
        #expect(UpdateCheck.parse(Data("oops".utf8)) == nil)
    }

    @Test func oncePerDay() {
        let now = Date()
        #expect(UpdateCheck.isDue(last: nil, now: now))
        #expect(!UpdateCheck.isDue(last: now.addingTimeInterval(-3600), now: now))
        #expect(UpdateCheck.isDue(last: now.addingTimeInterval(-90_000), now: now))
    }
}

@Suite struct TranslationTests {
    @Test func v14RowsAreComplete() {
        for (k, row) in Translations.v14 { #expect(row.count == 4, "\(k)") }
    }
}
