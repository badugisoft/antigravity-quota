import Foundation
import Combine

/// Supported application languages.
public enum AppLanguage: String, CaseIterable, Identifiable {
    case en = "en"
    case ko = "ko"
    case zh = "zh"
    case ja = "ja"
    case de = "de"
    case fr = "fr"
    case es = "es"
    
    public var id: String { rawValue }
    
    /// User-facing display name in native tongue.
    public var displayName: String {
        switch self {
        case .en: return "English"
        case .ko: return "한국어"
        case .zh: return "简体中文"
        case .ja: return "日本語"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        }
    }
    
    /// Short 2-letter abbreviation for compact UI buttons.
    public var shortName: String {
        switch self {
        case .en: return "EN"
        case .ko: return "KO"
        case .zh: return "ZH"
        case .ja: return "JA"
        case .de: return "DE"
        case .fr: return "FR"
        case .es: return "ES"
        }
    }
    
    /// Canonical locale for language-sensitive formatting (dates, times, numbers).
    public var locale: Locale {
        switch self {
        case .en: return Locale(identifier: "en_US")
        case .ko: return Locale(identifier: "ko_KR")
        case .zh: return Locale(identifier: "zh_Hans_CN")
        case .ja: return Locale(identifier: "ja_JP")
        case .de: return Locale(identifier: "de_DE")
        case .fr: return Locale(identifier: "fr_FR")
        case .es: return Locale(identifier: "es_ES")
        }
    }

    /// BCP-47 / AppleLanguages code matching macOS & Sparkle `.lproj` bundles.
    public var appleLanguageCode: String {
        switch self {
        case .en: return "en"
        case .ko: return "ko"
        case .zh: return "zh-Hans"
        case .ja: return "ja"
        case .de: return "de"
        case .fr: return "fr"
        case .es: return "es"
        }
    }

    /// Synchronizes macOS `AppleLanguages` so system/framework UIs (such as Sparkle) follow the app language.
    public static func syncAppleLanguages(for language: AppLanguage, defaults: UserDefaults = .standard) {
        defaults.set([language.appleLanguageCode], forKey: "AppleLanguages")
    }
    
    /// Current language preference resolved from UserDefaults or system locale (thread-safe).
    public static var currentPreference: AppLanguage {
        if let saved = UserDefaults.standard.string(forKey: "appLanguage"),
           let language = AppLanguage(rawValue: saved) {
            return language
        }
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if preferred.starts(with: "ko") { return .ko }
        if preferred.starts(with: "zh") { return .zh }
        if preferred.starts(with: "ja") { return .ja }
        if preferred.starts(with: "de") { return .de }
        if preferred.starts(with: "fr") { return .fr }
        if preferred.starts(with: "es") { return .es }
        return .en
    }
}

/// Central localization manager providing reactive language switching and string lookups.
@MainActor
public final class LocalizationManager: ObservableObject {
    public static let shared = LocalizationManager()
    
    private static let userDefaultsKey = "appLanguage"
    
    @Published public var currentLanguage: AppLanguage {
        didSet {
            UserDefaults.standard.set(currentLanguage.rawValue, forKey: Self.userDefaultsKey)
            if Bundle.main.bundleURL.pathExtension == "app" {
                AppLanguage.syncAppleLanguages(for: currentLanguage)
            }
        }
    }
    
    public init() {
        self.currentLanguage = AppLanguage.currentPreference
    }
    
    // MARK: - Localized Strings Lookup
    
    public func string(_ key: LocalizedStringKey) -> String {
        key.string(for: currentLanguage)
    }
}

/// Strongly typed keys for all user-facing strings across the application.
public enum LocalizedStringKey {
    // Menu Bar & Status
    case menuBarWaiting
    case statusOffline
    case statusActive
    case statusIdle
    
    // Header & Tooltips
    case tooltipSwitchToCompact
    case tooltipSwitchToStandard
    
    // Empty & Connection States
    case loadingQuota
    case waitingForConnection
    case connectionDescription
    
    // Group & Card Labels
    case fiveHourResetTitle
    case weeklyResetTitle
    case fiveHourShort
    case weeklyShort
    case remaining(percent: Int)
    case used(percent: Int)
    
    // Countdown Formats
    case countdownDaysHours(days: Int, hours: Int)
    case countdownHoursMinutes(hours: Int, minutes: Int)
    case countdownMinutesSeconds(minutes: Int, seconds: Int)
    case countdownSeconds(seconds: Int)
    case resetComplete
    case quotaUnused
    
    // Action Buttons & Info
    case refresh
    case quit
    case lastUpdated(time: String)
    
    // Error Descriptions
    case errorServerNotFound
    case errorInvalidResponse
    case errorHttp(code: Int)
    case errorDecoding(details: String)
    case errorNetwork(details: String)
    
    // Settings & Preferences
    case settings
    case generalTab
    case notificationsTab
    case launchAtLogin
    case launchAtLoginDescription
    case menuBarStyle
    case menuBarIconAndText
    case menuBarIconOnly
    case menuBarGaugeSource
    case popoverStyle
    case standardMode
    case compactMode
    case language
    
    // Notifications Configuration & Delivery
    case enableNotifications
    case notifyFiveHour
    case notifyWeekly
    case sendTestNotification
    case notificationTitleRefilled
    case notificationBodyRefilled(model: String, window: String)
    case notificationTestBody
    case notificationPermissionRequired
    case notificationPermissionDescription
    case openSystemSettings
    case requestPermission
    
    // Remote SSH Sync
    case remoteTab
    case enableRemoteSSH
    case enableRemoteSSHDescription
    case remoteSSHHost
    case remoteSSHHostPlaceholder
    case remoteSSHInterval
    case remoteInterval30s
    case remoteInterval60s
    case remoteInterval120s
    case remoteInterval300s
    case testConnection
    case testingConnection
    case testConnectionSuccess
    case testConnectionFailed(details: String)
    case sshNotice

    // Updates
    case updatesSection
    case versionLabel
    case checkForUpdates
    case automaticallyChecksForUpdates
    case automaticallyDownloadsUpdates
    
    public func string(for language: AppLanguage) -> String {
        switch language {
        case .en: return englishString
        case .ko: return koreanString
        case .zh: return chineseString
        case .ja: return japaneseString
        case .de: return germanString
        case .fr: return frenchString
        case .es: return spanishString
        }
    }
}

// MARK: - Localized Date & Time Formatting

extension Date {
    /// Formats time with medium precision (hours, minutes, seconds) localized to the specified language.
    public func formattedTime(for language: AppLanguage) -> String {
        LocalizedTimeFormatterCache.string(from: self, for: language, style: .medium)
    }
    
    /// Formats time with short precision (hours, minutes) localized to the specified language.
    public func formattedShortTime(for language: AppLanguage) -> String {
        LocalizedTimeFormatterCache.string(from: self, for: language, style: .short)
    }
}

private enum LocalizedTimeFormatterCache {
    private static let lock = NSLock()
    private static var mediumFormatters: [AppLanguage: DateFormatter] = [:]
    private static var shortFormatters: [AppLanguage: DateFormatter] = [:]
    
    static func string(from date: Date, for language: AppLanguage, style: DateFormatter.Style) -> String {
        lock.lock()
        defer { lock.unlock() }
        
        let formatter: DateFormatter
        if style == .medium {
            if let cached = mediumFormatters[language] {
                formatter = cached
            } else {
                let created = makeFormatter(for: language, style: .medium)
                mediumFormatters[language] = created
                formatter = created
            }
        } else {
            if let cached = shortFormatters[language] {
                formatter = cached
            } else {
                let created = makeFormatter(for: language, style: .short)
                shortFormatters[language] = created
                formatter = created
            }
        }
        return formatter.string(from: date)
    }
    
    private static func makeFormatter(for language: AppLanguage, style: DateFormatter.Style) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = language.locale
        formatter.timeStyle = style
        formatter.dateStyle = .none
        formatter.timeZone = .autoupdatingCurrent
        return formatter
    }
}
