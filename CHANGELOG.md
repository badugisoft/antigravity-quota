# Changelog

All notable changes to **Antigravity Quota** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.5.3] - 2026-12-23

### Fixed
- Eliminated unnecessary 1-second SwiftUI popover re-renders while the menu bar popover is closed, reducing idle CPU usage to ~0% while preserving immediate countdown refresh on open and 10-second background refill/burst checks (`QuotaViewModel`, `AppDelegate`).

### Changed
- Added automatic single-retry GitHub Actions workflow (`release-retry.yml`) after 15 minutes when a tag-pushed `Release` run is canceled due to GitHub-hosted macOS runner unavailability.

## [1.5.2] - 2026-12-23

### Fixed
- Fixed a severe `URLSession` memory leak caused by creating un-invalidated `URLSession` instances on every polling and endpoint-verification request (`QuotaService`, `LanguageServerDiscovery`); both services now reuse a single ephemeral `URLSession` with in-memory cache/cookie/credential stores disabled and call `invalidateAndCancel()` on `deinit`.
- Replaced unread `standardError = Pipe()` allocations with `FileHandle.nullDevice` in local process discovery (`LanguageServerDiscovery`).

### Changed
- Eliminated duplicate `discoverEndpoint()` calls per poll via `QuotaServiceProtocol.fetchQuotaSummaryWithSource()` (`QuotaService`, `QuotaViewModel`).
- Cached `ISO8601DateFormatter` and localized `DateFormatter` instances behind thread-safe locks with `.autoupdatingCurrent` time zones (`QuotaModel`, `LocalizationManager`).
- Removed unused legacy notification and localization code (`NotificationManager`, `LocalizationManager`, `LocalizedStrings+*`) and deduplicated `SelfSignedDelegate`.

## [1.5.1] - 2026-12-07

### Fixed
- Automatically refresh the WidgetKit extension once on the first launch after an app update (`CFBundleVersion` change) by terminating stale `AntigravityQuotaWidgetExtension` processes, re-registering the app bundle and `.appex`, and reloading timelines (`WidgetExtensionRefresher`, `AppDelegate`).

## [1.5.0] - 2026-12-05

### Added
- Automatic in-app updates powered by **Sparkle 2** (`UpdateManager`), with **Check for Updates…** and toggles for automatic update checks and downloads in Settings (`SettingsView`) across all 7 languages.
- Synchronized macOS `AppleLanguages` and `CFBundleLocalizations` with the app's selected language so Sparkle's update UI follows the chosen app language (`LocalizationManager`, `main.swift`, `scripts/build_app.sh`).
- Automated EdDSA-signed `appcast.xml` generation, numeric `CFBundleVersion` computation, and inside-out `Sparkle.framework` embedding/signing in build and release workflows (`scripts/build_app.sh`, `.github/workflows/release.yml`).

### Changed
- Unified the Settings window layout across General, Remote, and Notifications tabs using native macOS grouped form style (`.formStyle(.grouped)`), updated window sizing, and synced window title with language changes (`SettingsView`, `SettingsWindowController`).
- Removed the duplicate language switcher from the menu bar popover header so language selection lives in Settings (`MenuBarPopoverView`).
- Simplified the popover status badge to show Active / Idle / Offline without polling intervals across all 7 languages, with a network icon indicator when connected via remote SSH (`MenuBarPopoverView`, `LocalizationManager`, `LocalizedStrings+*`).

## [1.4.1] - 2026-11-23

### Fixed
- Prevented the menu bar popover from remaining stuck open when focus moves or clicks occur during the opening animation, and ensured it closes cleanly when opening Settings (`AppDelegate`, `MenuBarPopoverView`).

## [1.4.0] - 2026-11-23

### Added
- Developer ID code signing (Hardened Runtime) and Apple notarization/stapling in release builds (`scripts/build_app.sh`, `scripts/package_release.sh`, `.github/workflows/release.yml`).
- Automatic local Developer ID certificate detection in `scripts/build_app.sh` with ad-hoc (`-`) fallback when no certificate is present.
- `CHANGELOG.md` and automated release note extraction with Full Changelog comparison links.
- Cloudflare Web Analytics tracking on the GitHub Pages promotional site (`site/index.html`).
- Project skills for commit/push and release workflows in `.agents/skills/`.

### Changed
- Updated documentation (`README.md`, `docs/README.*.md`, `CONTRIBUTING.md`, `AGENTS.md`, `site/`) to reflect Apple Developer ID signing, notarization, and changelog workflow.
- Updated default app version to `1.4.0`.

## [1.3.1] - 2026-11-21

### Added
- Multi-language GitHub Pages promotional site (`site/`) and automated deployment workflow (`.github/workflows/pages.yml`).
- Community health files (`CONTRIBUTING.md`, `SECURITY.md`, issue/PR templates) and localized READMEs for all 7 supported languages (`en`, `ko`, `zh`, `ja`, `de`, `fr`, `es`).

### Fixed
- Dynamically sized the menu bar popover to fit its content and clamped the window within the top screen boundary (`MenuBarPopoverView`, `AppDelegate`).

### Changed
- Bumped GitHub Actions workflows to Node.js 24 compatible action versions.
- Updated default app version to `1.3.1`.

## [1.3.0] - 2026-11-21

### Added
- Dynamic rendering of all server-returned quota groups and buckets across widgets, menu bar, popover cards, and settings—eliminating hardcoded model group lookups.

### Changed
- Updated default app version to `1.3.0`.

## [1.2.3] - 2026-11-21

### Fixed
- Extracted CSRF token from the `ANTIGRAVITY_SERVER_CSRF_TOKEN` environment variable for Antigravity 2.34+ compatibility (across both local `LanguageServerDiscovery` and `RemoteSSHQuotaService`).

### Changed
- Updated release workflow runner from `macos-14` to `macos-latest`.

## [1.2.2] - 2026-10-15

### Fixed
- Switched local listening port discovery from `netstat` to `lsof` for reliable output in child processes on macOS Sonoma/Sequoia.
- Preserved HTTP vs. HTTPS endpoint protocol schemes during `language_server` discovery to prevent HTTP 400 errors against HTTPS servers.

## [1.2.1] - 2026-09-22

### Fixed
- Suppressed rolling-window reset countdowns and scheduled reset times when quota is 100% full, displaying an "Unused" status instead.

## [1.2.0] - 2026-09-21

### Added
- Remote SSH quota query fallback (`RemoteSSHQuotaService`) when Antigravity is not running locally.
- Configurable polling interval settings in the Settings window.

## [1.1.1] - 2026-09-14

### Added
- Pre-scheduled local system notifications for upcoming quota refills.

## [1.1.0] - 2026-09-14

### Added
- Native macOS Settings window (Launch at Login, menu bar gauge source, display style, and language).
- Circular progress ring gauge around the Antigravity logo in the menu bar.
- Offline quota auto-recovery tracking when the IDE is closed.
- Quota refill banner notifications when 5-hour or weekly buckets reach 100%.

## [1.0.0] - 2026-09-13

### Added
- Initial release of Antigravity Quota macOS menu bar monitor and WidgetKit desktop/Notification Center widgets (Small & Medium).
- Real-time quota monitoring via local `language_server` Connect-RPC discovery.
- Quota-driven adaptive burst polling (15s active with 3-minute cooldown, 60s idle).
- Multi-language support for 7 languages (`EN`, `KO`, `ZH`, `JA`, `DE`, `FR`, `ES`).
- Automated GitHub Actions release workflow with `.dmg` and `.zip` packaging.

[Unreleased]: https://github.com/badugisoft/antigravity-quota/compare/v1.5.3...HEAD
[1.5.3]: https://github.com/badugisoft/antigravity-quota/compare/v1.5.2...v1.5.3
[1.5.2]: https://github.com/badugisoft/antigravity-quota/compare/v1.5.1...v1.5.2
[1.5.1]: https://github.com/badugisoft/antigravity-quota/compare/v1.5.0...v1.5.1
[1.5.0]: https://github.com/badugisoft/antigravity-quota/compare/v1.4.1...v1.5.0
[1.4.1]: https://github.com/badugisoft/antigravity-quota/compare/v1.4.0...v1.4.1
[1.4.0]: https://github.com/badugisoft/antigravity-quota/compare/v1.3.1...v1.4.0
[1.3.1]: https://github.com/badugisoft/antigravity-quota/compare/v1.3.0...v1.3.1
[1.3.0]: https://github.com/badugisoft/antigravity-quota/compare/v1.2.3...v1.3.0
[1.2.3]: https://github.com/badugisoft/antigravity-quota/compare/v1.2.2...v1.2.3
[1.2.2]: https://github.com/badugisoft/antigravity-quota/compare/v1.2.1...v1.2.2
[1.2.1]: https://github.com/badugisoft/antigravity-quota/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/badugisoft/antigravity-quota/compare/v1.1.1...v1.2.0
[1.1.1]: https://github.com/badugisoft/antigravity-quota/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/badugisoft/antigravity-quota/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/badugisoft/antigravity-quota/releases/tag/v1.0.0
