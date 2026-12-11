import AppKit

/// Hides menu bar items with the "wide separator" technique:
/// every item placed to the left of `separatorItem` overflows the menu bar
/// (and is hidden by the system) when the separator is stretched.
@MainActor
final class MenuBarController: NSObject {
    private let toggleItem: NSStatusItem
    private let separatorItem: NSStatusItem

    private let pollInterval: TimeInterval = 0.15

    private(set) var isExpanded = false
    private var monitorTimer: Timer?
    private var commandWatchTimer: Timer?
    private var watchTicks = 0
    private var overflowMisses = 0
    private var cursorLeftAt: Date?

    var onOpenSettings: (() -> Void)?
    var onCheckUpdates: (() -> Void)?
    var onInstallUpdate: (() -> Void)?

    override init() {
        // Items are inserted right-to-left: the toggle is created first so the separator lands to its left.
        toggleItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        toggleItem.autosaveName = "ToolbarHider.toggle"
        separatorItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        separatorItem.autosaveName = "ToolbarHider.separator"
        super.init()

        if let button = toggleItem.button {
            button.target = self
            button.action = #selector(toggleClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        if let button = separatorItem.button {
            button.target = self
            button.action = #selector(separatorClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        updateTexts()
        NotificationCenter.default.addObserver(
            self, selector: #selector(languageChanged), name: .languageChanged, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(refitIfCollapsed),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(refitIfCollapsed),
            name: NSWorkspace.didActivateApplicationNotification, object: nil
        )

        startCommandWatch()
        // Wait for the status bar to lay out before collapsing, otherwise positions are unknown.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.collapse()
        }
    }

    // MARK: - Expand / collapse

    /// Writes layout diagnostics to the file named by the TH_DEBUG_LOG environment variable.
    private func debugLog(_ text: String) {
        guard let path = ProcessInfo.processInfo.environment["TH_DEBUG_LOG"],
              let handle = FileHandle(forWritingAtPath: path) else { return }
        let s = separatorItem.button?.window?.frame ?? .zero
        let t = toggleItem.button?.window?.frame ?? .zero
        let line = "\(Date().timeIntervalSince1970) \(text) len=\(separatorItem.length) sep=\(NSStringFromRect(s)) toggle=\(NSStringFromRect(t))\n"
        handle.seekToEndOfFile()
        handle.write(Data(line.utf8))
        handle.closeFile()
    }

    /// - Parameter fromSystem: the user opened the system overflow ("«") themselves.
    func expand(fromSystem: Bool = false) {
        fitGeneration += 1
        isFitting = false
        isExpanded = true
        systemExpanded = fromSystem
        separatorItem.length = NSStatusItem.variableLength
        separatorItem.button?.image = Self.dividerImage
        updateToggleImage()
        startMonitoring()
        guard !fromSystem else { return }

        let overflow = OverflowIndicator.shared
        guard overflow.isTrusted else {
            AppSettings.shared.askForAccessibilityOnce()
            return
        }
        // Icons that still don't fit stay in the system overflow: open it so they show up in place of the app menus.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, self.isExpanded, !self.systemExpanded else { return }
            if overflow.state == .absent { overflow.findNow() }
            if overflow.state == .collapsed, overflow.press() {
                self.systemExpanded = true
            }
        }
    }

    func collapse() {
        // Never collapse when the separator ended up to the right of the toggle: it would hide the toggle itself.
        guard separatorIsLeftOfToggle else {
            expand()
            stopMonitoring()
            return
        }
        // Remember how far the separator's right edge is from the toggle (other icons may sit between them),
        // so overflow can be detected while the separator is stretched.
        if separatorItem.length == NSStatusItem.variableLength,
           let sep = separatorItem.button?.window?.frame,
           let toggle = toggleItem.button?.window?.frame {
            let gap = toggle.minX - sep.maxX
            if gap != anchorGap { lengthCache.removeAll() }
            anchorGap = gap
        }
        isExpanded = false
        stopMonitoring()
        separatorItem.button?.image = nil
        updateToggleImage()

        let overflow = OverflowIndicator.shared
        systemExpanded = false
        if overflow.state == .expanded, overflow.press() {
            // Let the menu bar settle back before measuring free space.
            fitGeneration += 1
            let generation = fitGeneration
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self, !self.isExpanded, generation == self.fitGeneration else { return }
                self.fitCollapsedLength()
            }
        } else {
            fitCollapsedLength()
        }
    }

    // MARK: - Collapsed length fitting
    //
    // macOS hides status items that don't fit into the free space of the menu bar.
    // The separator must be as wide as possible (so everything to its left overflows),
    // but not wider than the free space, otherwise the system hides the separator itself.
    // The free space depends on the frontmost app's menus, so the length is searched
    // per app and cached.

    private var fitGeneration = 0
    /// The system overflow ("«") is open while we are expanded.
    private var systemExpanded = false
    /// Distance between the expanded separator's right edge and the toggle.
    private var anchorGap: CGFloat = 0
    private var lengthCache: [String: CGFloat] = [:]
    private let separatorPadding: CGFloat = 16
    private let pollStep: TimeInterval = 0.025
    private let fitTimeout: TimeInterval = 0.15
    private var isFitting = false

    private var fitKey: String {
        let app = NSWorkspace.shared.menuBarOwningApplication?.bundleIdentifier ?? "?"
        let screen = toggleItem.button?.window?.screen?.frame ?? .zero
        return "\(app)|\(Int(screen.minX))|\(Int(screen.width))"
    }

    @objc private func refitIfCollapsed() {
        guard !isExpanded else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, !self.isExpanded else { return }
            self.fitCollapsedLength()
        }
    }

    private func fitCollapsedLength() {
        fitGeneration += 1
        isFitting = true
        let generation = fitGeneration
        let key = fitKey
        guard let toggleFrame = toggleItem.button?.window?.frame else {
            separatorItem.length = 200
            return
        }
        let screenMinX = toggleItem.button?.window?.screen?.frame.minX ?? 0
        let maxLength = max(40, toggleFrame.minX - anchorGap - screenMinX - separatorPadding)

        if let cached = lengthCache[key] {
            test(cached, generation: generation) { [weak self] fits in
                guard let self else { return }
                if fits {
                    self.isFitting = false
                    self.debugLog("cache hit \(key)")
                } else {
                    self.lengthCache[key] = nil
                    self.search(lo: 0, hi: nil, maxLength: maxLength, key: key, generation: generation)
                }
            }
            return
        }
        search(lo: 0, hi: nil, maxLength: maxLength, key: key, generation: generation)
    }

    /// Grows the length exponentially until it stops fitting, then bisects.
    private func search(lo: CGFloat, hi: CGFloat?, maxLength: CGFloat, key: String, generation: Int) {
        let upper = hi ?? maxLength
        if upper - lo <= 8 || (hi == nil && lo >= maxLength) {
            // Keep a small safety margin below the largest length that fitted.
            let length = hi == nil ? lo : max(lo - 8, 1)
            separatorItem.length = length
            isFitting = false
            if lo > 0 { lengthCache[key] = length }
            debugLog("fitted \(key) -> \(length)")
            return
        }
        let candidate = hi == nil ? min(max(lo * 2, 64), maxLength) : ((lo + upper) / 2).rounded()
        test(candidate, generation: generation) { [weak self] fits in
            guard let self else { return }
            if fits {
                self.search(lo: candidate, hi: hi, maxLength: maxLength, key: key, generation: generation)
            } else {
                self.search(lo: lo, hi: candidate, maxLength: maxLength, key: key, generation: generation)
            }
        }
    }

    /// Sets the length and reports whether the separator got laid out in place (its right edge unchanged).
    /// A fitting separator settles within ~100 ms; an overflowing one keeps a stale frame.
    private func test(_ length: CGFloat, generation: Int, completion: @escaping (Bool) -> Void) {
        let previousMinX = separatorItem.length == length ? nil : separatorItem.button?.window?.frame.minX
        separatorItem.length = length
        let deadline = Date().addingTimeInterval(fitTimeout)
        func poll() {
            DispatchQueue.main.asyncAfter(deadline: .now() + pollStep) { [weak self] in
                guard let self, generation == self.fitGeneration, !self.isExpanded else { return }
                if self.isLaidOut(length, previousMinX: previousMinX) {
                    self.debugLog("test \(length) fits")
                    return completion(true)
                }
                if Date() >= deadline {
                    self.debugLog("test \(length) overflows")
                    return completion(false)
                }
                poll()
            }
        }
        poll()
    }

    private func isLaidOut(_ length: CGFloat, previousMinX: CGFloat?) -> Bool {
        guard let sep = separatorItem.button?.window?.frame,
              let toggle = toggleItem.button?.window?.frame else { return false }
        // When the length changes, a laid-out separator grows to the left, so its left edge must move.
        if let previousMinX, abs(sep.minX - previousMinX) < 0.5 { return false }
        // A fixed-length item may end up to 8 pt further from its neighbour than a variable one.
        let expectedMaxX = toggle.minX - anchorGap
        return sep.width >= length - 1 && sep.width <= length + 40
            && sep.maxX >= expectedMaxX - 10 && sep.maxX <= expectedMaxX + 1
    }

    private var separatorIsLeftOfToggle: Bool {
        guard let sep = separatorItem.button?.window?.frame,
              let toggle = toggleItem.button?.window?.frame else { return true }
        return sep.maxX <= toggle.minX + 1
    }

    // MARK: - Cursor tracking

    private func startMonitoring() {
        stopMonitoring()
        cursorLeftAt = nil
        let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        monitorTimer = timer
    }

    private func stopMonitoring() {
        monitorTimer?.invalidate()
        monitorTimer = nil
        cursorLeftAt = nil
    }

    /// While collapsed, holding ⌘ with the cursor in the menu bar reveals the divider,
    /// so icons can be ⌘-dragged to the correct side of it.
    /// Also re-checks from time to time that the stretched separator still fits:
    /// other items (e.g. the clock) change width and may push it into overflow.
    private func startCommandWatch() {
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isExpanded else { return }
                if NSEvent.modifierFlags.contains(.command), Self.isInMenuBar(NSEvent.mouseLocation) {
                    self.expand()
                    return
                }
                // The user clicked the system "«": shrink the separator so hidden icons show instead of empty space.
                if OverflowIndicator.shared.state == .expanded {
                    self.expand(fromSystem: true)
                    return
                }
                self.watchTicks += 1
                guard self.watchTicks % 10 == 0, !self.isFitting else { return }
                // Require two failed checks in a row: right after a length change the frame may be stale.
                if self.isLaidOut(self.separatorItem.length, previousMinX: nil) {
                    self.overflowMisses = 0
                    return
                }
                self.overflowMisses += 1
                if self.overflowMisses >= 2 {
                    self.overflowMisses = 0
                    self.debugLog("separator overflowed, refitting")
                    self.lengthCache[self.fitKey] = nil
                    self.fitCollapsedLength()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        commandWatchTimer = timer
    }

    private func tick() {
        guard isExpanded else { return stopMonitoring() }
        switch OverflowIndicator.shared.state {
        case .expanded:
            systemExpanded = true
        case .collapsed where systemExpanded:
            // The user closed the system overflow ("»") themselves.
            return collapse()
        default:
            break
        }
        let mouse = NSEvent.mouseLocation
        let isDragging = NSEvent.pressedMouseButtons & 1 != 0 && NSEvent.modifierFlags.contains(.command)
        if isDragging || Self.isInMenuBar(mouse) || Self.isOverMenuOrPopup(mouse) {
            cursorLeftAt = nil
            return
        }
        let now = Date()
        guard let leftAt = cursorLeftAt else {
            cursorLeftAt = now
            return
        }
        if now.timeIntervalSince(leftAt) >= AppSettings.shared.autoHideDelay {
            collapse()
        }
    }

    private static func isInMenuBar(_ point: NSPoint) -> Bool {
        for screen in NSScreen.screens {
            let frame = screen.frame
            guard point.x >= frame.minX, point.x <= frame.maxX,
                  point.y >= frame.minY, point.y <= frame.maxY + 1 else { continue }
            let barHeight = max(frame.maxY - screen.visibleFrame.maxY, NSStatusBar.system.thickness)
            return point.y >= frame.maxY - barHeight - 4
        }
        return false
    }

    /// True while any menu is open, or the cursor is over a popover/panel above normal windows
    /// (e.g. a menu or popover opened from a revealed status item).
    private static func isOverMenuOrPopup(_ point: NSPoint) -> Bool {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        let popUpMenuLayer = Int(CGWindowLevelForKey(.popUpMenuWindow))
        let statusLayer = Int(CGWindowLevelForKey(.statusWindow))
        let ignoredOwners: Set<String> = ["Window Server", "Dock"]
        let ownPID = Int(ProcessInfo.processInfo.processIdentifier)
        // CG window bounds use a top-left origin on the primary screen.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let cgPoint = CGPoint(x: point.x, y: primaryHeight - point.y)

        for info in list {
            guard let layer = info[kCGWindowLayer as String] as? Int else { continue }
            if (info[kCGWindowOwnerPID as String] as? Int) == ownPID { continue }
            if let owner = info[kCGWindowOwnerName as String] as? String, ignoredOwners.contains(owner) { continue }
            if layer == popUpMenuLayer { return true }
            guard layer >= statusLayer, layer < 1000,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict) else { continue }
            // Skip menu bar strips themselves; they are handled by isInMenuBar.
            if bounds.height <= NSStatusBar.system.thickness + 16 && bounds.minY <= 1 { continue }
            if bounds.contains(cgPoint) { return true }
        }
        return false
    }

    // MARK: - Actions

    @objc private func toggleClicked(_ sender: NSStatusBarButton) {
        if Self.isSecondaryClick {
            showMenu()
            return
        }
        isExpanded ? collapse() : expand()
    }

    @objc private func separatorClicked(_ sender: NSStatusBarButton) {
        if Self.isSecondaryClick {
            showMenu()
        } else if isExpanded {
            collapse()
        }
    }

    private static var isSecondaryClick: Bool {
        guard let event = NSApp.currentEvent else { return false }
        return event.type == .rightMouseUp || event.modifierFlags.contains(.control)
    }

    private func showMenu() {
        let menu = NSMenu()
        let toggleTitle = isExpanded ? L.t("menu.hide") : L.t("menu.show")
        menu.addItem(item(toggleTitle, #selector(menuToggle)))
        menu.addItem(.separator())
        menu.addItem(item(L.t("menu.settings"), #selector(menuSettings), key: ","))
        if case .available(let sha) = Updater.shared.state {
            menu.addItem(item(L.t("menu.installUpdate", sha), #selector(menuInstallUpdate)))
        } else {
            menu.addItem(item(L.t("menu.checkUpdates"), #selector(menuCheckUpdates)))
        }
        menu.addItem(.separator())
        menu.addItem(item(L.t("menu.quit"), #selector(menuQuit), key: "q"))

        toggleItem.menu = menu
        toggleItem.button?.performClick(nil)
        toggleItem.menu = nil
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
        menuItem.target = self
        return menuItem
    }

    @objc private func menuToggle() { isExpanded ? collapse() : expand() }
    @objc private func menuSettings() { onOpenSettings?() }
    @objc private func menuCheckUpdates() { onCheckUpdates?() }
    @objc private func menuInstallUpdate() { onInstallUpdate?() }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    @objc private func languageChanged() { updateTexts() }

    // MARK: - Appearance

    private func updateTexts() {
        toggleItem.button?.toolTip = L.t("tooltip.toggle")
        separatorItem.button?.toolTip = L.t("tooltip.separator")
        updateToggleImage()
    }

    private func updateToggleImage() {
        let name = isExpanded ? "chevron.right.circle.fill" : "ellipsis.circle.fill"
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Toolbar Hider")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        toggleItem.button?.image = image
    }

    private static let dividerImage: NSImage = {
        let image = NSImage(size: NSSize(width: 8, height: 16), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 3.25, y: 1.5, width: 1.5, height: 13), xRadius: 0.75, yRadius: 0.75).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
