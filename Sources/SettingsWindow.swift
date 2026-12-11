import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var updater = Updater.shared

    private let delays: [Double] = [0.3, 0.5, 1, 2, 3, 5]

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Toolbar Hider").font(.title2.bold())
                        Text(L.t("settings.version", updater.version, updater.shortSHA))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section(L.t("settings.general")) {
                Picker(L.t("settings.language"), selection: $settings.language) {
                    ForEach(Language.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                Toggle(L.t("settings.launchAtLogin"), isOn: $settings.launchAtLogin)
                if let error = settings.loginItemError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                Picker(L.t("settings.autoHideDelay"), selection: $settings.autoHideDelay) {
                    ForEach(delays, id: \.self) { delay in
                        Text(L.t("settings.seconds", delay.formatted())).tag(delay)
                    }
                }
            }

            Section(L.t("settings.accessibility")) {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let trusted = OverflowIndicator.shared.isTrusted
                    HStack {
                        Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(trusted ? .green : .orange)
                        Text(L.t(trusted ? "settings.accessibilityGranted" : "settings.accessibilityMissing"))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if !trusted {
                            Button(L.t("settings.accessibilityGrant")) {
                                OverflowIndicator.shared.requestAccess()
                            }
                        }
                    }
                }
            }

            Section(L.t("settings.updates")) {
                Toggle(L.t("settings.autoCheck"), isOn: $settings.autoCheckUpdates)
                HStack {
                    if updater.isBusy {
                        ProgressView().controlSize(.small)
                    }
                    Text(updater.statusText)
                        .foregroundStyle(isFailure ? .red : .secondary)
                        .lineLimit(3)
                    Spacer()
                    if case .available = updater.state {
                        Button(L.t("settings.install")) {
                            Task { await updater.install() }
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button(L.t("settings.checkNow")) {
                            Task { await updater.check(interactive: false) }
                        }
                        .disabled(updater.isBusy)
                    }
                }
            }

            Section(L.t("settings.howto")) {
                Text(L.t("settings.howtoText"))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var isFailure: Bool {
        if case .failed = updater.state { return true }
        return false
    }
}

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    convenience init() {
        let hosting = NSHostingController(rootView: SettingsView())
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        self.init(window: window)
        window.delegate = self
        updateTitle()
        NotificationCenter.default.addObserver(
            self, selector: #selector(updateTitle), name: .languageChanged, object: nil
        )
    }

    @objc private func updateTitle() {
        window?.title = L.t("settings.title")
    }

    func show() {
        if window?.isVisible != true {
            window?.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}
