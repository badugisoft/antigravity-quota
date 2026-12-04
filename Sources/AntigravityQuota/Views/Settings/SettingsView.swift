import SwiftUI
import UserNotifications
import AntigravityQuotaCore

/// Native macOS settings view organizing general preferences and notification rules.
@MainActor
public struct SettingsView: View {
    @ObservedObject public var settings: AppSettings
    @ObservedObject public var localization: LocalizationManager
    @ObservedObject private var updateManager = UpdateManager.shared

    private var appVersion: String {
        overrideAppVersion ?? (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.5.0")
    }
    
    private let fixedAvailableGroups: [QuotaGroup]?
    private let overridePermissionStatus: UNAuthorizationStatus?
    private let overrideCanCheckForUpdates: Bool?
    private let overrideAppVersion: String?

    @State private var selectedTab: SettingsTab
    @State private var testNotificationSent: Bool = false
    @State private var permissionStatus: UNAuthorizationStatus
    @State private var availableGroups: [QuotaGroup]
    
    private static func loadAvailableGroups() -> [QuotaGroup] {
        let saved = QuotaDataStore.shared.loadLatestSnapshot().groups
        return saved.isEmpty ? QuotaSnapshot.placeholder.groups : saved
    }
    
    private var isSystemAuthorized: Bool {
        permissionStatus == .authorized || permissionStatus == .provisional
    }
    
    public enum SettingsTab: String, CaseIterable, Identifiable {
        case general
        case remote
        case notifications
        
        public var id: String { rawValue }
    }
    
    @State private var isTestingConnection: Bool = false
    @State private var connectionTestResult: String?
    @State private var connectionTestSuccess: Bool?
    
    public init(
        settings: AppSettings = .shared,
        localization: LocalizationManager? = nil,
        initialTab: SettingsTab = .general,
        initialAvailableGroups: [QuotaGroup]? = nil,
        overridePermissionStatus: UNAuthorizationStatus? = nil,
        overrideCanCheckForUpdates: Bool? = nil,
        overrideAppVersion: String? = nil,
        initialConnectionTestResult: String? = nil,
        initialConnectionTestSuccess: Bool? = nil
    ) {
        self.settings = settings
        self.localization = localization ?? LocalizationManager.shared
        self.fixedAvailableGroups = initialAvailableGroups
        self.overridePermissionStatus = overridePermissionStatus
        self.overrideCanCheckForUpdates = overrideCanCheckForUpdates
        self.overrideAppVersion = overrideAppVersion
        self._selectedTab = State(initialValue: initialTab)
        self._permissionStatus = State(initialValue: overridePermissionStatus ?? .notDetermined)
        self._availableGroups = State(initialValue: initialAvailableGroups ?? Self.loadAvailableGroups())
        self._connectionTestResult = State(initialValue: initialConnectionTestResult)
        self._connectionTestSuccess = State(initialValue: initialConnectionTestSuccess)
    }
    
    public var body: some View {
        TabView(selection: $selectedTab) {
            generalTabContent
                .tabItem {
                    Label(localization.string(.generalTab), systemImage: "gearshape")
                }
                .tag(SettingsTab.general)
            
            remoteTabContent
                .tabItem {
                    Label(localization.string(.remoteTab), systemImage: "network")
                }
                .tag(SettingsTab.remote)
            
            notificationsTabContent
                .tabItem {
                    Label(localization.string(.notificationsTab), systemImage: "bell.badge")
                }
                .tag(SettingsTab.notifications)
        }
        .frame(width: 480, height: 490)
        .environment(\.locale, localization.currentLanguage.locale)
        .onAppear {
            if fixedAvailableGroups == nil {
                availableGroups = Self.loadAvailableGroups()
            }
            refreshPermissionStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if fixedAvailableGroups == nil {
                availableGroups = Self.loadAvailableGroups()
            }
            refreshPermissionStatus()
        }
    }
    
    private func refreshPermissionStatus() {
        if let overridePermissionStatus {
            self.permissionStatus = overridePermissionStatus
            return
        }
        NotificationManager.shared.getAuthorizationStatus { status in
            self.permissionStatus = status
        }
    }
    
    // MARK: - General Tab Content
    
    private var generalTabContent: some View {
        Form {
            Section {
                Toggle(isOn: $settings.launchAtLogin) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(localization.string(.launchAtLogin))
                        Text(localization.string(.launchAtLoginDescription))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .toggleStyle(.switch)
                
                Picker(localization.string(.language), selection: $localization.currentLanguage) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .pickerStyle(.menu)
            }
            
            Section {
                Picker(localization.string(.menuBarStyle), selection: $settings.showMenuBarText) {
                    Text(localization.string(.menuBarIconAndText)).tag(true)
                    Text(localization.string(.menuBarIconOnly)).tag(false)
                }
                .pickerStyle(.menu)
                
                Picker(localization.string(.menuBarGaugeSource), selection: $settings.menuBarGaugeBucketId) {
                    ForEach(availableGroups) { group in
                        ForEach(group.orderedBuckets) { bucket in
                            Text("\(group.shortDisplayName) (\(bucket.localizedWindowTitle(for: localization.currentLanguage, short: true)))")
                                .tag(bucket.bucketId)
                        }
                    }
                    if !availableGroups.flatMap(\.buckets).contains(where: { $0.bucketId == settings.menuBarGaugeBucketId }) {
                        Text(settings.menuBarGaugeBucketId)
                            .tag(settings.menuBarGaugeBucketId)
                    }
                }
                .pickerStyle(.menu)
            }
            
            Section {
                Picker(localization.string(.popoverStyle), selection: $settings.isCompactMode) {
                    Text(localization.string(.standardMode)).tag(false)
                    Text(localization.string(.compactMode)).tag(true)
                }
                .pickerStyle(.segmented)
            }

            Section(localization.string(.updatesSection)) {
                HStack {
                    Text("\(localization.string(.versionLabel)) \(appVersion)")
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(localization.string(.checkForUpdates)) {
                        updateManager.checkForUpdates()
                    }
                    .disabled(!(overrideCanCheckForUpdates ?? updateManager.canCheckForUpdates))
                }

                Toggle(
                    localization.string(.automaticallyChecksForUpdates),
                    isOn: Binding(
                        get: { updateManager.automaticallyChecksForUpdates },
                        set: { updateManager.automaticallyChecksForUpdates = $0 }
                    )
                )
                .toggleStyle(.switch)

                Toggle(
                    localization.string(.automaticallyDownloadsUpdates),
                    isOn: Binding(
                        get: { updateManager.automaticallyDownloadsUpdates },
                        set: { updateManager.automaticallyDownloadsUpdates = $0 }
                    )
                )
                .toggleStyle(.switch)
                .disabled(!updateManager.automaticallyChecksForUpdates)
            }
        }
        .formStyle(.grouped)
    }
    
    // MARK: - Remote SSH Tab Content
    
    private var remoteTabContent: some View {
        Form {
            Section {
                Toggle(isOn: $settings.enableRemoteSSH) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(localization.string(.enableRemoteSSH))
                        Text(localization.string(.enableRemoteSSHDescription))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .toggleStyle(.switch)
            } footer: {
                Label(localization.string(.sshNotice), systemImage: "key.fill")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Section {
                TextField(
                    localization.string(.remoteSSHHost),
                    text: $settings.remoteSSHHost,
                    prompt: Text(localization.string(.remoteSSHHostPlaceholder))
                )
                
                Picker(localization.string(.remoteSSHInterval), selection: $settings.remoteSSHInterval) {
                    Text(localization.string(.remoteInterval30s)).tag(30)
                    Text(localization.string(.remoteInterval60s)).tag(60)
                    Text(localization.string(.remoteInterval120s)).tag(120)
                    Text(localization.string(.remoteInterval300s)).tag(300)
                }
                .pickerStyle(.menu)
            }
            .disabled(!settings.enableRemoteSSH)
            
            Section {
                HStack {
                    Button(action: {
                        runConnectionTest()
                    }) {
                        HStack(spacing: 6) {
                            if isTestingConnection {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "antenna.radiowaves.left.and.right")
                            }
                            Text(isTestingConnection ? localization.string(.testingConnection) : localization.string(.testConnection))
                        }
                    }
                    .disabled(!settings.enableRemoteSSH || settings.remoteSSHHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isTestingConnection)
                    
                    Spacer()
                    
                    if let success = connectionTestSuccess {
                        Image(systemName: success ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundColor(success ? .green : .red)
                    }
                }
                
                if let result = connectionTestResult {
                    Text(result)
                        .font(.caption.monospaced())
                        .foregroundColor(connectionTestSuccess == true ? .green : .red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .formStyle(.grouped)
    }
    
    private func runConnectionTest() {
        let host = settings.remoteSSHHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return }
        
        isTestingConnection = true
        connectionTestResult = nil
        connectionTestSuccess = nil
        
        Task {
            let result = await RemoteSSHQuotaService.shared.testConnection(host: host)
            await MainActor.run {
                isTestingConnection = false
                switch result {
                case .success(let data):
                    connectionTestSuccess = true
                    connectionTestResult = localization.string(.testConnectionSuccess) + " (\(data.groups.count) groups)"
                case .failure(let error):
                    connectionTestSuccess = false
                    connectionTestResult = error.localizedDescription
                }
            }
        }
    }
    
    // MARK: - Notifications Tab Content
    
    private var notificationsTabContent: some View {
        Form {
            if !isSystemAuthorized {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                                .font(.system(size: 14))
                            
                            VStack(alignment: .leading, spacing: 3) {
                                Text(localization.string(.notificationPermissionRequired))
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.primary)
                                
                                Text(localization.string(.notificationPermissionDescription))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        
                        HStack(spacing: 8) {
                            if permissionStatus == .notDetermined {
                                Button(action: {
                                    NotificationManager.shared.requestAuthorization { _ in
                                        refreshPermissionStatus()
                                    }
                                }) {
                                    Text(localization.string(.requestPermission))
                                }
                                .controlSize(.small)
                            }
                            
                            Button(action: {
                                NotificationManager.shared.openSystemNotificationSettings()
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.up.forward.app")
                                    Text(localization.string(.openSystemSettings))
                                }
                            }
                            .controlSize(.small)
                        }
                    }
                }
            }
            
            Section {
                Toggle(localization.string(.enableNotifications), isOn: $settings.notifyQuotaRefilled)
                    .toggleStyle(.switch)
                    .disabled(!isSystemAuthorized)
                
                Toggle(localization.string(.notifyFiveHour), isOn: $settings.notifyFiveHourReset)
                    .toggleStyle(.switch)
                    .disabled(!isSystemAuthorized || !settings.notifyQuotaRefilled)
                
                Toggle(localization.string(.notifyWeekly), isOn: $settings.notifyWeeklyReset)
                    .toggleStyle(.switch)
                    .disabled(!isSystemAuthorized || !settings.notifyQuotaRefilled)
            }
            
            Section {
                HStack {
                    Button(action: {
                        NotificationManager.shared.sendTestNotification(
                            settings: settings,
                            language: localization.currentLanguage
                        ) { success in
                            DispatchQueue.main.async {
                                refreshPermissionStatus()
                                if success {
                                    testNotificationSent = true
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                                        testNotificationSent = false
                                    }
                                }
                            }
                        }
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 11))
                            Text(localization.string(.sendTestNotification))
                        }
                    }
                    .disabled(!isSystemAuthorized || !settings.notifyQuotaRefilled)
                    
                    Spacer()
                    
                    if testNotificationSent {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .transition(.opacity)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
