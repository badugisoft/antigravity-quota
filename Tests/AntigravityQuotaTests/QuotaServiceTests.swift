import XCTest
@testable import AntigravityQuota
@testable import AntigravityQuotaCore

final class QuotaServiceTests: XCTestCase {
    func testQuotaServiceSessionAndDelegateDeallocateOnDeinit() async {
        weak var weakSession: URLSession?
        weak var weakDelegate: URLSessionDelegate?
        
        autoreleasepool {
            let service = QuotaService(discovery: LanguageServerDiscovery())
            weakSession = service.session
            weakDelegate = service.session.delegate
            
            XCTAssertNotNil(weakSession)
            XCTAssertNotNil(weakDelegate)
            XCTAssertNil(service.session.configuration.urlCache)
            XCTAssertNil(service.session.configuration.httpCookieStorage)
            XCTAssertNil(service.session.configuration.urlCredentialStorage)
        }
        
        for _ in 0..<50 where weakSession != nil || weakDelegate != nil {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        
        XCTAssertNil(weakDelegate, "SelfSignedDelegate should be released after QuotaService deinit")
        XCTAssertNil(weakSession, "URLSession should be released after QuotaService deinit")
    }
    
    func testLanguageServerDiscoverySessionAndDelegateDeallocateOnDeinit() async {
        weak var weakSession: URLSession?
        weak var weakDelegate: URLSessionDelegate?
        
        autoreleasepool {
            let discovery = LanguageServerDiscovery()
            weakSession = discovery.session
            weakDelegate = discovery.session.delegate
            
            XCTAssertNotNil(weakSession)
            XCTAssertNotNil(weakDelegate)
            XCTAssertNil(discovery.session.configuration.urlCache)
            XCTAssertNil(discovery.session.configuration.httpCookieStorage)
            XCTAssertNil(discovery.session.configuration.urlCredentialStorage)
        }
        
        for _ in 0..<50 where weakSession != nil || weakDelegate != nil {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        
        XCTAssertNil(weakDelegate, "SelfSignedDelegate should be released after LanguageServerDiscovery deinit")
        XCTAssertNil(weakSession, "URLSession should be released after LanguageServerDiscovery deinit")
    }
    
    @MainActor
    func testViewModelRefreshUpdatesRemoteConnectionFromSource() async {
        final class SourceMockService: QuotaServiceProtocol {
            var isRemote: Bool = false
            var errorToThrow: Error?
            
            func fetchQuotaSummary() async throws -> QuotaResponseData {
                try await fetchQuotaSummaryWithSource().data
            }
            
            func fetchQuotaSummaryWithSource() async throws -> QuotaFetchResult {
                if let errorToThrow {
                    throw errorToThrow
                }
                let bucket = QuotaBucket(
                    bucketId: "gemini-5h",
                    displayName: "Five Hour Limit Remaining",
                    window: "5h",
                    remainingFraction: 0.8,
                    resetTime: nil
                )
                let group = QuotaGroup(displayName: "Gemini Models", buckets: [bucket])
                return QuotaFetchResult(data: QuotaResponseData(groups: [group]), isRemote: isRemote)
            }
        }
        
        let suiteName = "QuotaServiceTests.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }
        
        let mock = SourceMockService()
        mock.isRemote = true
        let settings = AppSettings(defaults: testDefaults)
        let vm = QuotaViewModel(service: mock, settings: settings)
        
        // Wait for initial refresh triggered by init()
        for _ in 0..<50 where vm.isLoading {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        await vm.refresh()
        XCTAssertTrue(vm.isRemoteConnection)
        XCTAssertTrue(vm.isServerOnline)
        
        mock.isRemote = false
        await vm.refresh()
        XCTAssertFalse(vm.isRemoteConnection)
        XCTAssertTrue(vm.isServerOnline)
        
        mock.isRemote = true
        mock.errorToThrow = QuotaServiceError.serverNotFound
        await vm.refresh()
        XCTAssertFalse(vm.isRemoteConnection)
        XCTAssertFalse(vm.isServerOnline)
    }
    
    func testCachedFormattersThreadSafety() {
        let fractionalBucket = QuotaBucket(
            bucketId: "frac",
            displayName: "Fractional",
            remainingFraction: 0.5,
            resetTime: "2026-06-15T12:00:00.123Z"
        )
        let standardBucket = QuotaBucket(
            bucketId: "std",
            displayName: "Standard",
            remainingFraction: 0.5,
            resetTime: "2026-06-15T12:00:00Z"
        )
        let expectedStandard = standardBucket.parsedResetDate
        let expectedFractional = fractionalBucket.parsedResetDate
        XCTAssertNotNil(expectedStandard)
        XCTAssertNotNil(expectedFractional)
        
        let languages = AppLanguage.allCases
        let lock = NSLock()
        var failures: [String] = []
        
        DispatchQueue.concurrentPerform(iterations: 200) { i in
            let parsedStd = standardBucket.parsedResetDate
            let parsedFrac = fractionalBucket.parsedResetDate
            let lang = languages[i % languages.count]
            let medium = (expectedStandard ?? Date()).formattedTime(for: lang)
            let short = (expectedStandard ?? Date()).formattedShortTime(for: lang)
            
            var localFailures: [String] = []
            if parsedStd != expectedStandard {
                localFailures.append("Standard parse mismatch at \(i)")
            }
            if parsedFrac != expectedFractional {
                localFailures.append("Fractional parse mismatch at \(i)")
            }
            if medium.isEmpty {
                localFailures.append("Empty medium format for \(lang) at \(i)")
            }
            if short.isEmpty {
                localFailures.append("Empty short format for \(lang) at \(i)")
            }
            if !localFailures.isEmpty {
                lock.lock()
                failures.append(contentsOf: localFailures)
                lock.unlock()
            }
        }
        
        XCTAssertTrue(failures.isEmpty, failures.joined(separator: "\n"))
    }
    
    @MainActor
    func testPopoverVisibilityControlsCurrentNowUpdates() async {
        final class SimpleMockService: QuotaServiceProtocol {
            func fetchQuotaSummary() async throws -> QuotaResponseData {
                QuotaResponseData(groups: [])
            }
        }
        
        let suiteName = "QuotaServiceTests.Visibility.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }
        
        let vm = QuotaViewModel(service: SimpleMockService(), settings: AppSettings(defaults: testDefaults))
        XCTAssertFalse(vm.isPopoverVisible)
        
        let initialNow = vm.currentNow
        try? await Task.sleep(nanoseconds: 1_150_000_000)
        XCTAssertEqual(vm.currentNow, initialNow, "currentNow should not tick while popover is hidden")
        
        vm.setPopoverVisible(true)
        XCTAssertTrue(vm.isPopoverVisible)
        XCTAssertGreaterThan(vm.currentNow, initialNow, "currentNow should refresh immediately when popover opens")
        
        let openedNow = vm.currentNow
        try? await Task.sleep(nanoseconds: 1_150_000_000)
        XCTAssertGreaterThan(vm.currentNow, openedNow, "currentNow should tick every second while popover is visible")
        
        vm.setPopoverVisible(false)
        XCTAssertFalse(vm.isPopoverVisible)
        let closedNow = vm.currentNow
        try? await Task.sleep(nanoseconds: 1_150_000_000)
        XCTAssertEqual(vm.currentNow, closedNow, "currentNow should stop ticking after popover closes")
    }
}
