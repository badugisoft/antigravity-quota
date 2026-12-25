import Cocoa
import Foundation
import Combine
import AntigravityQuotaCore

/// Main ViewModel managing quota state, timers, adaptive intervals, and menu bar summary text.
@MainActor
public final class QuotaViewModel: ObservableObject {
    @Published public var groups: [QuotaGroup] = []
    @Published public var quotaDescription: String?
    @Published public var isLoading: Bool = false
    @Published public var errorMessage: String?
    @Published public var lastUpdated: Date?
    @Published public var isServerOnline: Bool = false
    @Published public var currentNow: Date = Date()
    @Published public var isAntigravityActive: Bool = false
    
    // Compact mode preference synchronized with AppSettings
    @Published public var isCompactMode: Bool
    
    // Menu bar summary title
    @Published public var menuBarSummary: String = "..."
    
    // Whether current quota data was fetched via remote SSH
    @Published public var isRemoteConnection: Bool = false
    
    // Lowest remaining fraction (0.0 - 1.0) for dynamic gauge icon
    @Published public var lowestRemainingFraction: Double = 1.0
    
    private let service: QuotaServiceProtocol
    public let localization: LocalizationManager
    public let settings: AppSettings
    private var refreshTimer: AnyCancellable?
    private var countdownTimer: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()
    public private(set) var isPopoverVisible: Bool = false
    
    // AI Burst Activity tracking
    public let burstDuration: TimeInterval = 180.0 // 3 minutes cooldown
    public private(set) var lastAIActivityDate: Date?
    
    private let antigravityBundleId = "com.google.antigravity"
    
    public init(
        service: QuotaServiceProtocol = QuotaService.shared,
        localization: LocalizationManager? = nil,
        settings: AppSettings = .shared
    ) {
        self.service = service
        self.localization = localization ?? LocalizationManager.shared
        self.settings = settings
        self.isCompactMode = settings.isCompactMode
        
        setupWorkspaceMonitoring()
        setupLocalizationObserver()
        setupSettingsObservers()
        startTimers()
        
        Task {
            await refresh()
        }
    }
    
    deinit {
        refreshTimer?.cancel()
        countdownTimer?.cancel()
        cancellables.removeAll()
    }
    
    // MARK: - Workspace Monitoring
    
    private func setupWorkspaceMonitoring() {
        let center = NSWorkspace.shared.notificationCenter
        
        // When user switches to Antigravity, immediately trigger a refresh to catch new quota changes
        center.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self = self else { return }
                if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                    let isAntigravity = (app.bundleIdentifier == self.antigravityBundleId || app.localizedName == "Antigravity")
                    if isAntigravity {
                        Task { await self.refresh() }
                    }
                }
            }
            .store(in: &cancellables)
            
        // Detect application termination
        center.publisher(for: NSWorkspace.didTerminateApplicationNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self = self else { return }
                if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                    if app.bundleIdentifier == self.antigravityBundleId || app.localizedName == "Antigravity" {
                        self.deactivateBurstMode()
                        self.isServerOnline = false
                        self.updateMenuBarSummary()
                        
                        let snapshot = QuotaSnapshot(
                            timestamp: Date(),
                            isOnline: false,
                            groups: self.groups,
                            description: self.quotaDescription,
                            languageCode: self.localization.currentLanguage.rawValue
                        )
                        QuotaDataStore.shared.save(snapshot: snapshot)
                    }
                }
            }
            .store(in: &cancellables)
    }
    
    private func setupLocalizationObserver() {
        localization.$currentLanguage
            .receive(on: RunLoop.main)
            .sink { [weak self] lang in
                guard let self = self else { return }
                self.updateMenuBarSummary()
                let snapshot = QuotaSnapshot(
                    timestamp: Date(),
                    isOnline: self.isServerOnline,
                    groups: self.groups,
                    description: self.quotaDescription,
                    languageCode: lang.rawValue
                )
                QuotaDataStore.shared.save(snapshot: snapshot)
                self.syncScheduledNotifications()
            }
            .store(in: &cancellables)
    }
    
    private func setupSettingsObservers() {
        settings.$showMenuBarText
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateMenuBarSummary()
            }
            .store(in: &cancellables)
            
        settings.$isCompactMode
            .receive(on: RunLoop.main)
            .sink { [weak self] isCompact in
                self?.isCompactMode = isCompact
            }
            .store(in: &cancellables)
            
        settings.$menuBarGaugeBucketId
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateLowestRemainingFraction()
            }
            .store(in: &cancellables)
            
        settings.$notifyQuotaRefilled
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncScheduledNotifications()
            }
            .store(in: &cancellables)
            
        settings.$notifyFiveHourReset
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncScheduledNotifications()
            }
            .store(in: &cancellables)
            
        settings.$notifyWeeklyReset
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncScheduledNotifications()
            }
            .store(in: &cancellables)
            
        Publishers.Merge3(
            settings.$enableRemoteSSH.map { _ in () },
            settings.$remoteSSHHost.map { _ in () },
            settings.$remoteSSHInterval.map { _ in () }
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in
            self?.restartRefreshTimer()
            Task { [weak self] in
                await self?.refresh()
            }
        }
        .store(in: &cancellables)
    }
    
    // MARK: - Timers & Adaptive Polling
    
    public func startTimers() {
        restartCountdownTimer()
        restartRefreshTimer()
    }
    
    /// Adjusts countdown timer frequency based on popover visibility to avoid background SwiftUI re-renders.
    public func setPopoverVisible(_ visible: Bool) {
        guard isPopoverVisible != visible else { return }
        isPopoverVisible = visible
        
        if visible {
            let now = Date()
            self.currentNow = now
            self.checkAndApplyQuotaRefills(at: now)
        }
        restartCountdownTimer()
    }
    
    private func restartCountdownTimer() {
        countdownTimer?.cancel()
        
        // 1s UI countdown updates only while popover is visible; 10s lightweight housekeeping while hidden
        let interval: TimeInterval = isPopoverVisible ? 1.0 : 10.0
        countdownTimer = Timer.publish(every: interval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] now in
                guard let self = self else { return }
                if self.isPopoverVisible {
                    self.currentNow = now
                }
                
                // Check if any quota has passed its resetTime to optimistically recover and notify
                self.checkAndApplyQuotaRefills(at: now)
                
                // Automatically step down to idle (60s) after burst duration expires with no new AI quota usage
                if self.isAntigravityActive, let lastActivity = self.lastAIActivityDate {
                    if now.timeIntervalSince(lastActivity) >= self.burstDuration {
                        self.deactivateBurstMode()
                    }
                }
            }
    }
    
    public func activateBurstMode() {
        lastAIActivityDate = Date()
        if !isAntigravityActive {
            isAntigravityActive = true
            restartRefreshTimer()
        }
    }
    
    public func deactivateBurstMode() {
        lastAIActivityDate = nil
        if isAntigravityActive {
            isAntigravityActive = false
            restartRefreshTimer()
        }
    }
    
    private func restartRefreshTimer() {
        refreshTimer?.cancel()
        
        // 15 seconds during active AI work sessions; remoteSSHInterval if remote, else 60 seconds when idle
        let interval: TimeInterval
        if isAntigravityActive {
            interval = 15.0
        } else if isRemoteConnection || (settings.enableRemoteSSH && !settings.remoteSSHHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isServerOnline) {
            interval = TimeInterval(max(5, settings.remoteSSHInterval))
        } else {
            interval = 60.0
        }
        
        refreshTimer = Timer.publish(every: interval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                Task { [weak self] in
                    await self?.refresh()
                }
            }
    }
    
    public func didQuotaDecrease(from oldGroups: [QuotaGroup], to newGroups: [QuotaGroup]) -> Bool {
        guard !oldGroups.isEmpty, !newGroups.isEmpty else { return false }
        for oldGroup in oldGroups {
            guard let newGroup = newGroups.first(where: { $0.displayName == oldGroup.displayName }) else { continue }
            for oldBucket in oldGroup.buckets {
                guard let newBucket = newGroup.buckets.first(where: { $0.bucketId == oldBucket.bucketId }) else { continue }
                if newBucket.remainingFraction < oldBucket.remainingFraction - 0.0001 {
                    return true
                }
            }
        }
        return false
    }
    
    public func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        
        do {
            let result = try await service.fetchQuotaSummaryWithSource()
            let data = result.data
            let isRemote = result.isRemote
            
            let wasRemote = self.isRemoteConnection
            self.isRemoteConnection = isRemote
            if wasRemote != isRemote {
                restartRefreshTimer()
            }
            
            // If quota decreased, activate burst mode (15s polling)
            if didQuotaDecrease(from: self.groups, to: data.groups) {
                activateBurstMode()
            }
            
            self.groups = data.groups
            self.quotaDescription = data.description
            self.lastUpdated = Date()
            self.isServerOnline = true
            updateLowestRemainingFraction()
            updateMenuBarSummary()
            
            let snapshot = QuotaSnapshot(
                timestamp: Date(),
                isOnline: true,
                groups: data.groups,
                description: data.description,
                languageCode: self.localization.currentLanguage.rawValue
            )
            QuotaDataStore.shared.save(snapshot: snapshot)
            syncScheduledNotifications()
        } catch {
            self.errorMessage = error.localizedDescription
            self.isServerOnline = false
            self.isRemoteConnection = false
            updateLowestRemainingFraction()
            updateMenuBarSummary()
            
            let snapshot = QuotaSnapshot(
                timestamp: Date(),
                isOnline: false,
                groups: self.groups,
                description: self.quotaDescription,
                languageCode: self.localization.currentLanguage.rawValue
            )
            QuotaDataStore.shared.save(snapshot: snapshot)
        }
        
        isLoading = false
    }
    
    // MARK: - Refill Detection & Gauge Calculation
    
    public func updateLowestRemainingFraction() {
        let bucket = QuotaSnapshot.resolveGaugeBucket(in: groups, targetId: settings.menuBarGaugeBucketId)
        let fraction = bucket?.remainingFraction ?? 1.0
        self.lowestRemainingFraction = max(0.0, min(1.0, fraction))
    }
    
    /// Synchronizes pre-scheduled system notifications with the current state of all quota buckets.
    public func syncScheduledNotifications() {
        guard settings.notifyQuotaRefilled else {
            NotificationManager.shared.cancelAllScheduledRefillAlerts()
            return
        }
        
        let now = Date()
        for group in groups {
            for bucket in group.buckets {
                if bucket.remainingPercentage < 100,
                   let resetDate = bucket.parsedResetDate,
                   resetDate > now {
                    let windowLabel = bucket.window ?? bucket.displayName
                    NotificationManager.shared.scheduleQuotaRefillAlert(
                        bucketId: bucket.bucketId,
                        modelName: group.displayName,
                        window: windowLabel,
                        targetDate: resetDate,
                        settings: settings,
                        language: localization.currentLanguage
                    )
                } else {
                    NotificationManager.shared.cancelScheduledRefillAlert(bucketId: bucket.bucketId)
                }
            }
        }
    }
    
    public func checkAndApplyQuotaRefills(at now: Date) {
        var didChange = false
        var updatedGroups = groups
        
        for gIndex in 0..<updatedGroups.count {
            var updatedBuckets = updatedGroups[gIndex].buckets
            for bIndex in 0..<updatedBuckets.count {
                let bucket = updatedBuckets[bIndex]
                if bucket.isRefilled(at: now) {
                    // Cancel scheduled alert (or clear leftover request) since it has refilled
                    NotificationManager.shared.cancelScheduledRefillAlert(bucketId: bucket.bucketId)
                    
                    // Optimistically refill the bucket to 100% capacity
                    updatedBuckets[bIndex] = bucket.refilledCopy()
                    didChange = true
                }
            }
            updatedGroups[gIndex] = QuotaGroup(
                displayName: updatedGroups[gIndex].displayName,
                description: updatedGroups[gIndex].description,
                buckets: updatedBuckets
            )
        }
        
        if didChange {
            self.groups = updatedGroups
            updateLowestRemainingFraction()
            updateMenuBarSummary()
            
            let snapshot = QuotaSnapshot(
                timestamp: Date(),
                isOnline: isServerOnline,
                groups: updatedGroups,
                description: quotaDescription,
                languageCode: localization.currentLanguage.rawValue
            )
            QuotaDataStore.shared.save(snapshot: snapshot)
        }
    }
    
    // MARK: - Menu Bar Summary
    
    private func updateMenuBarSummary() {
        guard settings.showMenuBarText else {
            menuBarSummary = ""
            return
        }
        
        let abbreviations = QuotaGroup.dynamicAbbreviations(for: groups)
        var parts: [String] = []
        var isAnyLow = false
        
        for group in groups {
            guard let bucket = group.primaryBucket else { continue }
            let abbr = abbreviations[group.id] ?? String(group.displayName.prefix(1)).uppercased()
            let pct = bucket.remainingPercentage
            parts.append("\(abbr):\(pct)%")
            if isServerOnline && pct < 20 {
                isAnyLow = true
            }
        }
        
        if !isServerOnline {
            if parts.isEmpty {
                menuBarSummary = localization.string(.menuBarWaiting)
            } else {
                menuBarSummary = "⏸ " + parts.joined(separator: " · ")
            }
            return
        }
        
        let prefix = isAnyLow ? "⚠️ " : ""
        if parts.isEmpty {
            menuBarSummary = "\(prefix)AGY"
        } else {
            menuBarSummary = "\(prefix)\(parts.joined(separator: " · "))"
        }
    }
}
