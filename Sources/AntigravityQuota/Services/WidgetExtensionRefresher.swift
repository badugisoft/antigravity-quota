import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Refreshes the WidgetKit extension registration once after an app version update
/// so `chronod` does not keep holding a stale widget extension process.
public final class WidgetExtensionRefresher: @unchecked Sendable {
    public static let lastLaunchedVersionKey = "lastLaunchedBundleVersion"
    public static let widgetProcessName = "AntigravityQuotaWidgetExtension"
    public static let lsregisterPath = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    public static let pkillPath = "/usr/bin/pkill"
    public static let pluginkitPath = "/usr/bin/pluginkit"
    public static let widgetAppexRelativePath = "Contents/PlugIns/AntigravityQuotaWidget.appex"

    private let defaults: UserDefaults
    private let bundleURL: URL
    private let currentBundleVersion: String?
    private let isScreenshotMode: Bool
    private let fileExists: @Sendable (String) -> Bool
    private let runProcess: @Sendable (String, [String]) -> Void
    private let reloadTimelines: @Sendable () -> Void

    public init(
        defaults: UserDefaults = .standard,
        bundleURL: URL = Bundle.main.bundleURL,
        currentBundleVersion: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
        isScreenshotMode: Bool = ProcessInfo.processInfo.environment["GENERATE_SCREENSHOTS"] == "1",
        fileExists: @escaping @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
        runProcess: @escaping @Sendable (String, [String]) -> Void = { WidgetExtensionRefresher.defaultRunProcess($0, $1) },
        reloadTimelines: @escaping @Sendable () -> Void = { WidgetExtensionRefresher.defaultReloadTimelines() }
    ) {
        self.defaults = defaults
        self.bundleURL = bundleURL
        self.currentBundleVersion = currentBundleVersion
        self.isScreenshotMode = isScreenshotMode
        self.fileExists = fileExists
        self.runProcess = runProcess
        self.reloadTimelines = reloadTimelines
    }

    public static func defaultRunProcess(_ executablePath: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            // Best-effort refresh; ignore launch errors so app startup is never disrupted.
        }
    }

    public static func defaultReloadTimelines() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    /// Checks whether `CFBundleVersion` changed since the last launch and, if so,
    /// terminates any stale widget extension process, re-registers the bundle, and reloads timelines.
    @discardableResult
    public func refreshIfNeeded() -> Task<Void, Never>? {
        guard !isScreenshotMode else { return nil }
        guard bundleURL.pathExtension == "app" else { return nil }
        guard let currentVersion = currentBundleVersion, !currentVersion.isEmpty else { return nil }
        guard defaults.string(forKey: Self.lastLaunchedVersionKey) != currentVersion else { return nil }

        let defaults = self.defaults
        let bundlePath = self.bundleURL.path
        let appexPath = self.bundleURL.appendingPathComponent(Self.widgetAppexRelativePath).path
        let fileExists = self.fileExists
        let runProcess = self.runProcess
        let reloadTimelines = self.reloadTimelines

        return Task.detached(priority: .utility) {
            runProcess(Self.pkillPath, ["-x", Self.widgetProcessName])

            if fileExists(Self.lsregisterPath) {
                runProcess(Self.lsregisterPath, ["-f", "-R", bundlePath])
            }

            if fileExists(appexPath) && fileExists(Self.pluginkitPath) {
                runProcess(Self.pluginkitPath, ["-a", appexPath])
            }

            reloadTimelines()
            defaults.set(currentVersion, forKey: Self.lastLaunchedVersionKey)
        }
    }
}
