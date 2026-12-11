import Foundation
import ServiceManagement

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private enum Key {
        static let language = "language"
        static let autoCheckUpdates = "autoCheckUpdates"
        static let autoHideDelay = "autoHideDelay"
        static let didOnboard = "didOnboard"
        static let lastPromptedSHA = "lastPromptedSHA"
        static let didAskAccessibility = "didAskAccessibility"
    }

    private let defaults = UserDefaults.standard

    @Published var language: Language {
        didSet {
            defaults.set(language.rawValue, forKey: Key.language)
            NotificationCenter.default.post(name: .languageChanged, object: nil)
        }
    }

    @Published var autoCheckUpdates: Bool {
        didSet { defaults.set(autoCheckUpdates, forKey: Key.autoCheckUpdates) }
    }

    /// Seconds the cursor must stay outside the menu bar before icons hide again.
    @Published var autoHideDelay: Double {
        didSet { defaults.set(autoHideDelay, forKey: Key.autoHideDelay) }
    }

    @Published var loginItemError: String?

    var didOnboard: Bool {
        get { defaults.bool(forKey: Key.didOnboard) }
        set { defaults.set(newValue, forKey: Key.didOnboard) }
    }

    var lastPromptedSHA: String? {
        get { defaults.string(forKey: Key.lastPromptedSHA) }
        set { defaults.set(newValue, forKey: Key.lastPromptedSHA) }
    }

    /// Shows the Accessibility prompt the first time it's needed.
    func askForAccessibilityOnce() {
        guard !defaults.bool(forKey: Key.didAskAccessibility) else { return }
        defaults.set(true, forKey: Key.didAskAccessibility)
        OverflowIndicator.shared.requestAccess()
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
                loginItemError = nil
            } catch {
                loginItemError = L.t("login.error", error.localizedDescription)
            }
        }
    }

    private init() {
        defaults.register(defaults: [
            Key.language: Language.en.rawValue,
            Key.autoCheckUpdates: true,
            Key.autoHideDelay: 1.0,
        ])
        language = Language(rawValue: defaults.string(forKey: Key.language) ?? "") ?? .en
        autoCheckUpdates = defaults.bool(forKey: Key.autoCheckUpdates)
        autoHideDelay = defaults.double(forKey: Key.autoHideDelay)
    }
}
