import Cocoa
import AntigravityQuotaCore

if Bundle.main.bundleURL.pathExtension == "app" {
    AppLanguage.syncAppleLanguages(for: AppLanguage.currentPreference)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
