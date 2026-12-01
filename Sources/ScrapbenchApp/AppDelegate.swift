import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: StatusItemController!
    private var hotkey: HotkeyController!
    private var session: SessionController!
    private var settingsWindow: SettingsWindowController?
    private var helpWindow: HelpWindowController?
    private var sigterm: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Settings.shared.applyAppearance()
        NSApp.mainMenu = MainMenu.build(about: #selector(openAbout), settings: #selector(openSettings),
                                        help: #selector(openHelp), transform: #selector(openTransformPalette),
                                        repeatTransform: #selector(repeatTransform), target: self)
        statusItem = StatusItemController(open: #selector(openBench), about: #selector(openAbout),
                                          settings: #selector(openSettings), help: #selector(openHelp), target: self)
        // The session does no file I/O until open(), which rebuilds its store
        // from Settings; Quit from the status item during the alert needs it.
        session = SessionController()
        restoreScrapFile()
        hotkey = HotkeyController { [weak self] in self?.session.toggle() }
        NSApp.servicesProvider = self
        if CommandLine.arguments.contains("--open") { session.open() }
        routeSigtermThroughTerminate()
    }

    // MARK: - Scrap file in the sandbox

    /// The sandboxed build reaches a file outside its container only through
    /// the bookmark saved by Choose…; without one the container default is used.
    private func restoreScrapFile() {
        guard Distribution.isSandboxed else { return }
        switch ScrapFileLocation.restore() {
        case .none:
            break
        case let .resolved(url):
            Settings.shared.fileURL = url
        case let .failed(path):
            askForScrapFile(lostPath: path)
        }
    }

    private func askForScrapFile(lostPath: String) {
        var lostPath = lostPath
        NSApp.activate(ignoringOtherApps: true)
        while true {
            let alert = NSAlert()
            alert.messageText = "Scrapbench can't open \(lostPath)"
            alert.informativeText = "The file was moved, deleted or is on a volume that is not mounted."
            alert.addButton(withTitle: "Choose…")
            alert.addButton(withTitle: "Use default")
            // The status item menu is disabled while the alert runs. Quit keeps
            // the bookmark, so a volume that mounts later is found on the next launch.
            alert.addButton(withTitle: "Quit").keyEquivalent = "\u{1b}"
            switch alert.runModal() {
            case .alertFirstButtonReturn:
                guard let url = chooseScrapFile() else { continue }
                do { try adopt(url) } catch { lostPath = url.path; continue }
            case .alertSecondButtonReturn:
                ScrapFileLocation.forget()
                Settings.shared.fileURL = Settings.defaultFileURL
            default:
                NSApp.terminate(nil)
            }
            return
        }
    }

    /// The Choose… panel shared by Settings and the launch alert.
    func chooseScrapFile() -> URL? {
        let panel = NSSavePanel()
        let current = Settings.shared.fileURL
        panel.title = "Choose scrap file"
        if Distribution.isSandboxed {
            panel.message = "Pick an existing file or type a new name. A new name moves the scrap file there."
            // The panel cannot show the container and falls back to a folder of
            // its own choosing; Documents is where the user expects the file.
            panel.directoryURL = current.path.hasPrefix(Settings.supportDirectory.path)
                ? Settings.userHome.appendingPathComponent("Documents")
                : current.deletingLastPathComponent()
        } else {
            panel.message = "Pick an existing file or type a new name"
            panel.directoryURL = current.deletingLastPathComponent()
        }
        panel.nameFieldStringValue = current.lastPathComponent
        panel.allowedContentTypes = [.plainText]
        panel.allowsOtherFileTypes = true
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Switches the app to `url`. In the sandbox a new name takes the current
    /// file with it (the container default is hidden from the user, so
    /// choosing a place means moving there) and the bookmark is saved.
    func adopt(_ url: URL) throws {
        session?.close()
        let current = Settings.shared.fileURL
        if Distribution.isSandboxed {
            let fm = FileManager.default
            if url != current, !fm.fileExists(atPath: url.path), fm.fileExists(atPath: current.path) {
                try fm.moveItem(at: current, to: url)
            }
            // A bookmark needs a file: a fresh install has none until the first save.
            if !fm.fileExists(atPath: url.path) { try Data().write(to: url) }
            try ScrapFileLocation.remember(url)
        }
        Settings.shared.fileURL = url
    }

    @objc func closeBench() { session.close() }

    /// `kill`/`pkill` would drop the process with the panel open and leave
    /// the session's empty separator in the file; go through the normal quit.
    private func routeSigtermThroughTerminate() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        sigterm = source
    }

    /// "Take to Scrapbench" service; the selector name must match `NSMessage` in Info.plist.
    @objc func takeToBench(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let text = pasteboard.string(forType: .string) else {
            error.pointee = "No text selected"
            return
        }
        session.take(text: text)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        session.transform.cancelRunning()
        session.close()
        return .terminateNow
    }

    @objc func openBench() { session.open() }

    @objc func openTransformPalette() { session.transform.openPalette() }

    @objc func repeatTransform() { session.transform.repeatLast() }

    @objc func openHelp() {
        if helpWindow == nil { helpWindow = HelpWindowController() }
        helpWindow?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func openAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: AboutCredits.text])
    }

    @objc func openSettings() {
        if settingsWindow == nil { settingsWindow = SettingsWindowController() }
        settingsWindow?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
