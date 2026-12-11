import AppKit

struct ShellResult {
    let status: Int32
    let output: String

    var ok: Bool { status == 0 }
    var lastLine: String {
        output.split(whereSeparator: \.isNewline).last.map(String.init) ?? "exit code \(status)"
    }
}

enum Shell {
    static func run(
        _ executable: String, _ args: [String], cwd: URL? = nil, env extra: [String: String] = [:]
    ) async -> ShellResult {
        await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = args
            if let cwd { process.currentDirectoryURL = cwd }
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
            env["GIT_TERMINAL_PROMPT"] = "0"
            env.merge(extra) { _, new in new }
            process.environment = env
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            do {
                try process.run()
            } catch {
                return ShellResult(status: -1, output: error.localizedDescription)
            }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return ShellResult(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
        }.value
    }
}

/// Self-updater: compares the commit the app was built from with `main` on the remote,
/// then rebuilds from source and swaps the installed bundle.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    enum Step { case fetch, build, install }

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(String)
        case updating(Step)
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    let version: String
    let currentSHA: String
    let repoURL: String
    private let signIdentity: String
    private let branch = "main"
    private var periodicTimer: Timer?

    var shortSHA: String { String(currentSHA.prefix(7)) }

    var isBusy: Bool {
        switch state {
        case .checking, .updating: return true
        default: return false
        }
    }

    var statusText: String {
        switch state {
        case .idle: return ""
        case .checking: return L.t("update.checking")
        case .upToDate: return L.t("update.upToDate")
        case .available(let sha): return L.t("update.available", sha)
        case .updating(.fetch): return L.t("update.fetch")
        case .updating(.build): return L.t("update.build")
        case .updating(.install): return L.t("update.install")
        case .failed(let message): return L.t("update.failed", message)
        }
    }

    private init() {
        let info = Bundle.main.infoDictionary ?? [:]
        version = info["CFBundleShortVersionString"] as? String ?? "0.0.0"
        currentSHA = info["THCommitSHA"] as? String ?? "unknown"
        repoURL = info["THRepoURL"] as? String ?? "https://github.com/vovsi/toolbar-hider.git"
        signIdentity = info["THSignIdentity"] as? String ?? "-"
    }

    func startPeriodicChecks() {
        periodicTimer?.invalidate()
        let timer = Timer(timeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkInBackground() }
        }
        RunLoop.main.add(timer, forMode: .common)
        periodicTimer = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            self?.checkInBackground()
        }
    }

    private func checkInBackground() {
        guard AppSettings.shared.autoCheckUpdates else { return }
        Task { await check(interactive: false) }
    }

    func check(interactive: Bool) async {
        guard !isBusy else { return }
        state = .checking
        let result = await Shell.run("/usr/bin/git", ["ls-remote", repoURL, "refs/heads/\(branch)"])
        guard result.ok,
              let sha = result.output.split(whereSeparator: \.isWhitespace).first.map(String.init),
              sha.count == 40 else {
            let message = result.ok ? "branch \(branch) not found" : result.lastLine
            state = .failed(message)
            if interactive {
                alert(title: L.t("alert.failed.title"), text: message)
            }
            return
        }

        if sha == currentSHA {
            state = .upToDate
            if interactive {
                alert(title: L.t("alert.upToDate.title"), text: L.t("alert.upToDate.text", "\(version) (\(shortSHA))"))
            }
            return
        }

        let short = String(sha.prefix(7))
        state = .available(short)
        let settings = AppSettings.shared
        if interactive || settings.lastPromptedSHA != sha {
            settings.lastPromptedSHA = sha
            if confirmInstall(short) {
                await install()
            }
        }
    }

    func install() async {
        guard !isBusy else { return }
        let fm = FileManager.default
        let target = Bundle.main.bundleURL
        let targetParent = target.deletingLastPathComponent().path
        guard fm.isWritableFile(atPath: targetParent) else {
            state = .failed(L.t("update.notWritable", targetParent))
            return
        }

        state = .updating(.fetch)
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ToolbarHider", isDirectory: true)
        try? fm.createDirectory(at: support, withIntermediateDirectories: true)
        let source = support.appendingPathComponent("source", isDirectory: true)

        var result: ShellResult
        if fm.fileExists(atPath: source.appendingPathComponent(".git").path) {
            result = await Shell.run("/usr/bin/git", ["-C", source.path, "fetch", "--depth", "1", repoURL, branch])
            if result.ok {
                result = await Shell.run("/usr/bin/git", ["-C", source.path, "reset", "--hard", "FETCH_HEAD"])
            }
        } else {
            try? fm.removeItem(at: source)
            result = await Shell.run("/usr/bin/git", ["clone", "--depth", "1", "--branch", branch, repoURL, source.path])
        }
        guard result.ok else { return fail(result) }

        state = .updating(.build)
        result = await Shell.run(
            "/bin/bash", [source.appendingPathComponent("build.sh").path], cwd: source,
            env: ["TH_SIGN_IDENTITY": signIdentity]
        )
        guard result.ok else { return fail(result) }

        let newApp = source.appendingPathComponent("build/Toolbar Hider.app")
        guard fm.fileExists(atPath: newApp.path) else {
            state = .failed("build produced no app bundle")
            return
        }

        state = .updating(.install)
        do {
            try launchSwapScript(newApp: newApp, target: target)
        } catch {
            state = .failed(error.localizedDescription)
            return
        }
        NSApp.terminate(nil)
    }

    private func fail(_ result: ShellResult) {
        state = .failed(result.lastLine)
    }

    /// Waits for this process to exit, replaces the bundle (rolling back on failure) and relaunches it.
    private func launchSwapScript(newApp: URL, target: URL) throws {
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = """
        #!/bin/bash
        PID=\(pid)
        TARGET=\(Self.shellQuote(target.path))
        NEW=\(Self.shellQuote(newApp.path))
        for _ in $(seq 1 100); do kill -0 "$PID" 2>/dev/null || break; sleep 0.1; done
        rm -rf "$TARGET.old"
        if mv "$TARGET" "$TARGET.old" && ditto "$NEW" "$TARGET"; then
            rm -rf "$TARGET.old"
        else
            rm -rf "$TARGET"
            mv "$TARGET.old" "$TARGET"
        fi
        open "$TARGET"
        """
        let scriptURL = FileManager.default.temporaryDirectory.appendingPathComponent("toolbar-hider-update.sh")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", "nohup /bin/bash \(Self.shellQuote(scriptURL.path)) >/dev/null 2>&1 &"]
        try process.run()
        process.waitUntilExit()
    }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    // MARK: - Alerts

    private func confirmInstall(_ sha: String) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L.t("alert.update.title")
        alert.informativeText = L.t("alert.update.text", sha)
        alert.addButton(withTitle: L.t("alert.update.install"))
        alert.addButton(withTitle: L.t("alert.update.later"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func alert(title: String, text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: L.t("alert.ok"))
        alert.runModal()
    }
}
