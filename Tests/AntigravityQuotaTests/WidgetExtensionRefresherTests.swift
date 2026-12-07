import XCTest
@testable import AntigravityQuota

final class WidgetExtensionRefresherTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    private final class CallRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var commands: [(String, [String])] = []
        private(set) var reloadCount = 0

        func recordCommand(_ path: String, _ args: [String]) {
            lock.lock()
            commands.append((path, args))
            lock.unlock()
        }

        func recordReload() {
            lock.lock()
            reloadCount += 1
            lock.unlock()
        }
    }

    override func setUp() {
        super.setUp()
        suiteName = "com.badugisoft.AntigravityQuota.WidgetExtensionRefresherTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testSkipsWhenNotAppBundle() {
        let recorder = CallRecorder()
        let refresher = WidgetExtensionRefresher(
            defaults: defaults,
            bundleURL: URL(fileURLWithPath: "/tmp/AntigravityQuota"),
            currentBundleVersion: "10500",
            isScreenshotMode: false,
            fileExists: { _ in true },
            runProcess: { recorder.recordCommand($0, $1) },
            reloadTimelines: { recorder.recordReload() }
        )

        let task = refresher.refreshIfNeeded()

        XCTAssertNil(task)
        XCTAssertTrue(recorder.commands.isEmpty)
        XCTAssertEqual(recorder.reloadCount, 0)
        XCTAssertNil(defaults.string(forKey: WidgetExtensionRefresher.lastLaunchedVersionKey))
    }

    func testSkipsInScreenshotMode() {
        let recorder = CallRecorder()
        let refresher = WidgetExtensionRefresher(
            defaults: defaults,
            bundleURL: URL(fileURLWithPath: "/Applications/Antigravity Quota.app"),
            currentBundleVersion: "10500",
            isScreenshotMode: true,
            fileExists: { _ in true },
            runProcess: { recorder.recordCommand($0, $1) },
            reloadTimelines: { recorder.recordReload() }
        )

        let task = refresher.refreshIfNeeded()

        XCTAssertNil(task)
        XCTAssertTrue(recorder.commands.isEmpty)
        XCTAssertEqual(recorder.reloadCount, 0)
    }

    func testSkipsWhenVersionUnchanged() {
        defaults.set("10500", forKey: WidgetExtensionRefresher.lastLaunchedVersionKey)
        let recorder = CallRecorder()
        let refresher = WidgetExtensionRefresher(
            defaults: defaults,
            bundleURL: URL(fileURLWithPath: "/Applications/Antigravity Quota.app"),
            currentBundleVersion: "10500",
            isScreenshotMode: false,
            fileExists: { _ in true },
            runProcess: { recorder.recordCommand($0, $1) },
            reloadTimelines: { recorder.recordReload() }
        )

        let task = refresher.refreshIfNeeded()

        XCTAssertNil(task)
        XCTAssertTrue(recorder.commands.isEmpty)
        XCTAssertEqual(recorder.reloadCount, 0)
    }

    func testRefreshesWhenVersionChangedOrMissing() async {
        defaults.set("10400", forKey: WidgetExtensionRefresher.lastLaunchedVersionKey)
        let recorder = CallRecorder()
        let appURL = URL(fileURLWithPath: "/Applications/Antigravity Quota.app")
        let refresher = WidgetExtensionRefresher(
            defaults: defaults,
            bundleURL: appURL,
            currentBundleVersion: "10500",
            isScreenshotMode: false,
            fileExists: { _ in true },
            runProcess: { recorder.recordCommand($0, $1) },
            reloadTimelines: { recorder.recordReload() }
        )

        let task = refresher.refreshIfNeeded()
        XCTAssertNotNil(task)
        await task?.value

        XCTAssertEqual(recorder.commands.count, 3)
        XCTAssertEqual(recorder.commands[0].0, WidgetExtensionRefresher.pkillPath)
        XCTAssertEqual(recorder.commands[0].1, ["-x", WidgetExtensionRefresher.widgetProcessName])
        XCTAssertEqual(recorder.commands[1].0, WidgetExtensionRefresher.lsregisterPath)
        XCTAssertEqual(recorder.commands[1].1, ["-f", "-R", "/Applications/Antigravity Quota.app"])
        XCTAssertEqual(recorder.commands[2].0, WidgetExtensionRefresher.pluginkitPath)
        XCTAssertEqual(
            recorder.commands[2].1,
            ["-a", "/Applications/Antigravity Quota.app/Contents/PlugIns/AntigravityQuotaWidget.appex"]
        )
        XCTAssertEqual(recorder.reloadCount, 1)
        XCTAssertEqual(defaults.string(forKey: WidgetExtensionRefresher.lastLaunchedVersionKey), "10500")
    }

    func testSkipsOnSubsequentLaunchAfterRefresh() async {
        let recorder = CallRecorder()
        let refresher = WidgetExtensionRefresher(
            defaults: defaults,
            bundleURL: URL(fileURLWithPath: "/Applications/Antigravity Quota.app"),
            currentBundleVersion: "10500",
            isScreenshotMode: false,
            fileExists: { _ in true },
            runProcess: { recorder.recordCommand($0, $1) },
            reloadTimelines: { recorder.recordReload() }
        )

        let firstTask = refresher.refreshIfNeeded()
        XCTAssertNotNil(firstTask)
        await firstTask?.value
        XCTAssertEqual(recorder.commands.count, 3)
        XCTAssertEqual(recorder.reloadCount, 1)

        let secondTask = refresher.refreshIfNeeded()
        XCTAssertNil(secondTask)
        XCTAssertEqual(recorder.commands.count, 3)
        XCTAssertEqual(recorder.reloadCount, 1)
    }
}
