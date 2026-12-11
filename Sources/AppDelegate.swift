import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBar: MenuBarController?
    private lazy var settingsWindow = SettingsWindowController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menuBar = MenuBarController()
        menuBar.onOpenSettings = { [weak self] in self?.settingsWindow.show() }
        menuBar.onCheckUpdates = { Task { await Updater.shared.check(interactive: true) } }
        menuBar.onInstallUpdate = { Task { await Updater.shared.install() } }
        self.menuBar = menuBar

        Updater.shared.startPeriodicChecks()

        let settings = AppSettings.shared
        if !settings.didOnboard {
            settings.didOnboard = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.menuBar?.expand()
                self?.settingsWindow.show()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settingsWindow.show()
        return false
    }
}
