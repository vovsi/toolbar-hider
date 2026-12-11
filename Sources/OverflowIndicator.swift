import AppKit
import ApplicationServices

/// Controls the system menu bar overflow button ("«") that macOS shows when status items don't fit.
/// Pressing it makes macOS show the overflowed items in place of the app menus.
/// Requires the Accessibility permission.
@MainActor
final class OverflowIndicator {
    enum State {
        case absent
        case collapsed
        case expanded
    }

    static let shared = OverflowIndicator()

    private static let agentBundleID = "com.apple.MenuBarAgent"
    private nonisolated static let collapsedID = "menu-bar-overflow-indicator"
    private nonisolated static let expandedID = "menu-bar-overflow-indicator-expanded"
    private static let searchInterval: TimeInterval = 10

    private var element: AXUIElement?
    private var lastSearch = Date.distantPast
    private var isSearching = false

    var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that leads to Privacy & Security → Accessibility.
    func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    var state: State {
        guard isTrusted else { return .absent }
        if let element, let id = Self.identifier(of: element) {
            switch id {
            case Self.expandedID: return .expanded
            case Self.collapsedID: return .collapsed
            default: break
            }
        }
        element = nil
        searchIfNeeded()
        return .absent
    }

    @discardableResult
    func press() -> Bool {
        guard isTrusted else { return false }
        if element == nil { findNow() }
        guard let element else { return false }
        return AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
    }

    /// Synchronous lookup, used right before a user-initiated action.
    func findNow() {
        guard isTrusted,
              let agent = NSRunningApplication.runningApplications(withBundleIdentifier: Self.agentBundleID).first
        else { return }
        lastSearch = Date()
        element = Self.find(in: AXUIElementCreateApplication(agent.processIdentifier), depth: 6)
    }

    /// Looks the button up in the background: walking the agent's AX tree takes a few hundred ms.
    private func searchIfNeeded() {
        guard !isSearching, Date().timeIntervalSince(lastSearch) >= Self.searchInterval,
              let agent = NSRunningApplication.runningApplications(withBundleIdentifier: Self.agentBundleID).first
        else { return }
        isSearching = true
        lastSearch = Date()
        let pid = agent.processIdentifier
        DispatchQueue.global(qos: .utility).async {
            let found = Self.find(in: AXUIElementCreateApplication(pid), depth: 6)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.element = found
                    self.isSearching = false
                }
            }
        }
    }

    private nonisolated static func identifier(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXIdentifierAttribute as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private nonisolated static func find(in element: AXUIElement, depth: Int) -> AXUIElement? {
        if let id = identifier(of: element), id == collapsedID || id == expandedID {
            return element
        }
        guard depth > 0 else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success,
              let children = value as? [AXUIElement] else { return nil }
        for child in children {
            if let found = find(in: child, depth: depth - 1) { return found }
        }
        return nil
    }
}
