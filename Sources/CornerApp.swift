import AppKit
import UniformTypeIdentifiers

@MainActor
private final class Overlay {
    private let panel: NSPanel
    private let label = NSTextField(labelWithString: "")
    private var dismiss: DispatchWorkItem?

    init() {
        let frame = NSRect(x: 0, y: 0, width: 12, height: 12)
        panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        label.frame = frame
        label.alignment = .center
        label.drawsBackground = false
        label.font = .monospacedSystemFont(ofSize: 6, weight: .semibold)
        label.textColor = .black
        panel.contentView = label
    }

    func clear() {
        dismiss?.cancel()
        dismiss = nil
        panel.orderOut(nil)
    }

    func show(_ answer: Answer, on screen: NSScreen) {
        guard answer != .unclear else { return }
        clear()
        label.stringValue = answer.rawValue
        let bounds = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: bounds.maxX - panel.frame.width - 12, y: bounds.minY + 12))
        panel.orderFrontRegardless()
        let work = DispatchWorkItem { [weak self] in self?.clear() }
        dismiss = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
    }
}

@MainActor
private final class CornerController: NSObject, NSApplicationDelegate {
    private let icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menuStatus = NSMenuItem(title: "Starting…", action: nil, keyEquivalent: "")
    private let lastResult = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let textStatus = NSTextField(wrappingLabelWithString: "")
    private let overlay = Overlay()
    private let binding = ShortcutBinding.parse(Bundle.main.object(forInfoDictionaryKey: "MCQShortcut") as? String ?? "")
        ?? .standard
    private lazy var keyboard = ShortcutListener(binding: binding) { [weak self] in self?.shortcutPressed() }
    private let queue = ScanQueue { image in
        guard let path = CodexSolver.installedCLI() else { throw SolverError.missingCLI }
        let work = Task.detached(priority: .userInitiated) {
            try CodexSolver(executable: path).solve(image)
        }
        return try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }

    private var window: NSWindow?
    private var pauseItem: NSMenuItem?
    private var latest = 0
    private var testing = false
    private var paused = false
    private var quitting = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        queue.becameIdle = { [weak self] in
            if self?.quitting == true { NSApp.reply(toApplicationShouldTerminate: true) }
        }
        setShortcutStatus()
        showSetup()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if !paused, !keyboard.isRunning, CGPreflightListenEventAccess() {
            setShortcutStatus()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSetup()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        keyboard.stop()
        overlay.clear()
        guard queue.isWorking else { return .terminateNow }
        quitting = true
        queue.cancel()
        return .terminateLater
    }

    private func buildMenu() {
        let systemMenu = NSMenu()
        let heading = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit MCQ Corner", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        heading.submenu = appMenu
        systemMenu.addItem(heading)
        NSApp.mainMenu = systemMenu

        let menu = NSMenu()
        menu.autoenablesItems = false
        menuStatus.isEnabled = false
        lastResult.isEnabled = false
        lastResult.isHidden = true
        menu.addItem(menuStatus)
        menu.addItem(lastResult)
        menu.addItem(.separator())
        add("Read Screen", #selector(readScreen), to: menu)
        add("Open Screenshot…", #selector(openScreenshot), to: menu)
        add("Test Shortcut", #selector(testShortcut), to: menu)
        add("Test Codex", #selector(testCodex), to: menu)
        add("Preview Letter", #selector(previewLetter), to: menu)
        menu.addItem(.separator())
        add("Open Setup", #selector(showSetup), to: menu)
        add("Input Monitoring Settings…", #selector(openInputSettings), to: menu)
        add("Screen Recording Settings…", #selector(openScreenSettings), to: menu)
        pauseItem = add("Pause", #selector(togglePause), to: menu)
        add("Quit MCQ Corner", #selector(quit), to: menu)
        icon.button?.title = "MCQ"
        icon.button?.toolTip = "MCQ Corner • \(binding.label)"
        icon.menu = menu
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func status(_ text: String) {
        menuStatus.title = text
        textStatus.stringValue = text
    }

    private func setShortcutStatus() {
        if paused {
            status("Paused.")
        } else if keyboard.start() {
            status("Shortcut listener started. Use Test Shortcut to check \(binding.label).")
        } else if CGPreflightListenEventAccess() {
            status("The shortcut listener could not start. Read Screen is available from the MCQ menu.")
        } else {
            status("Enable Input Monitoring for MCQ Corner 6 to use \(binding.label).")
        }
    }

    @objc private func showSetup() {
        let setup = window ?? makeSetup()
        window = setup
        NSApp.activate()
        setup.makeKeyAndOrderFront(nil)
    }

    private func makeSetup() -> NSWindow {
        let setup = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 470, height: 230),
                             styleMask: [.titled, .closable, .miniaturizable],
                             backing: .buffered, defer: false)
        setup.title = "MCQ Corner 6"
        setup.isReleasedWhenClosed = false
        setup.center()

        let title = NSTextField(labelWithString: binding.label)
        title.font = .systemFont(ofSize: 22, weight: .semibold)
        let help = NSTextField(wrappingLabelWithString:
            "\(binding.instruction) Each use reads a fresh question.\nGPT-6.2 Sol · Medium reasoning")
        help.font = .systemFont(ofSize: 14)
        textStatus.textColor = .secondaryLabelColor
        let tests = NSStackView(views: [
            NSButton(title: "Test Shortcut", target: self, action: #selector(testShortcut)),
            NSButton(title: "Test Codex", target: self, action: #selector(testCodex)),
            NSButton(title: "Preview Letter", target: self, action: #selector(previewLetter))
        ])
        let permissions = NSStackView(views: [
            NSButton(title: "Input Monitoring", target: self, action: #selector(openInputSettings)),
            NSButton(title: "Screen Recording", target: self, action: #selector(openScreenSettings)),
            NSButton(title: "Done", target: setup, action: #selector(NSWindow.performClose(_:)))
        ])
        let column = NSStackView(views: [title, help, textStatus, tests, permissions])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 10
        column.translatesAutoresizingMaskIntoConstraints = false
        if let content = setup.contentView {
            content.addSubview(column)
            NSLayoutConstraint.activate([
                column.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
                column.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
                column.centerYAnchor.constraint(equalTo: content.centerYAnchor),
                help.widthAnchor.constraint(equalTo: column.widthAnchor),
                textStatus.widthAnchor.constraint(equalTo: column.widthAnchor)
            ])
        }
        return setup
    }

    @objc private func openInputSettings() {
        if keyboard.start() {
            if paused { keyboard.stop() }
            status("Input Monitoring is enabled.")
            return
        }
        status("Turn on MCQ Corner 6 in Input Monitoring, then quit and reopen it.")
        if CGPreflightListenEventAccess() { setShortcutStatus(); return }
        if !CGRequestListenEventAccess() { openPrivacyPane("Privacy_ListenEvent") }
    }

    @objc private func openScreenSettings() {
        if CGPreflightScreenCaptureAccess() {
            status("Screen Recording is enabled.")
            return
        }
        status(ScreenError.permission.localizedDescription)
        openPrivacyPane("Privacy_ScreenCapture")
    }

    private func openPrivacyPane(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func testShortcut() {
        guard !paused else { status("Resume MCQ Corner before testing."); return }
        guard keyboard.start() else { openInputSettings(); return }
        testing = true
        showSetup()
        status("\(binding.instruction) This test takes no screenshot.")
    }

    private func shortcutPressed() {
        guard !paused, !quitting else { return }
        if testing {
            testing = false
            status("\(binding.label) detected. The next use will read the screen.")
        } else {
            readScreen()
        }
    }

    @objc private func previewLetter() {
        guard let screen = ScreenImage.screenUnderPointer else { return }
        overlay.show(.b, on: screen)
        status("Previewed a black 6-point B in the bottom-right corner.")
    }

    @objc private func togglePause() {
        paused.toggle()
        testing = false
        if paused {
            keyboard.stop()
            queue.cancel()
            overlay.clear()
        }
        pauseItem?.title = paused ? "Resume" : "Pause"
        setShortcutStatus()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func readScreen() {
        guard !paused, !quitting else { return }
        guard let screen = ScreenImage.screenUnderPointer else {
            status(ScreenError.notAvailable.localizedDescription)
            return
        }
        guard CGPreflightScreenCaptureAccess() else {
            _ = CGRequestScreenCaptureAccess()
            showSetup()
            status(ScreenError.permission.localizedDescription)
            return
        }
        testing = false
        window?.orderOut(nil)
        submitRead(on: screen) { try await ScreenImage.capture(screen) }
    }

    @objc private func openScreenshot() {
        guard !paused, !quitting else { return }
        let chooser = NSOpenPanel()
        chooser.allowedContentTypes = [.image]
        chooser.allowsMultipleSelection = false
        chooser.message = "Choose a screenshot with one complete practice question."
        let screen = ScreenImage.screenUnderPointer
        NSApp.activate()
        chooser.begin { [weak self] result in
            guard result == .OK, let url = chooser.url, let self, !self.paused, !self.quitting else { return }
            self.submitRead(on: screen) { try ScreenImage.loadScreenshot(url) }
        }
    }

    private func submitRead(on screen: NSScreen?, acquire: @escaping ScanQueue.Capture) {
        overlay.clear()
        latest += 1
        let number = latest
        status(queue.isWorking ? "Question \(number) queued." : "Reading question \(number)…")
        queue.submit(capture: acquire, beginSolving: { [weak self] in
            guard let self else { return }
            let count = self.queue.waiting
            self.status(count == 0 ? "Codex is reading question \(number)…" :
                        "Codex is reading question \(number)… \(count) queued.")
        }, finish: { [weak self] outcome in
            self?.finishRead(number, on: screen, outcome: outcome)
        })
    }

    private func finishRead(_ number: Int, on screen: NSScreen?, outcome: Result<Answer, Error>) {
        let message: String
        switch outcome {
        case .success(.unclear):
            message = "Question \(number) was unclear. Show one full question with all four choices."
        case .success(let answer):
            message = "Question \(number) • Answer: \(answer.rawValue)"
            if number == latest, let screen { overlay.show(answer, on: screen) }
        case .failure(let error):
            message = "Question \(number) • \(error.localizedDescription)"
        }
        lastResult.isHidden = false
        lastResult.title = message
        if number == latest { status(message) }
    }

    @objc private func testCodex() {
        guard !paused, !quitting, !queue.isWorking else {
            status("Resume the app and let any queued questions finish before testing Codex.")
            return
        }
        status("Testing GPT-6.2 Sol with a built-in question…")
        queue.submit(capture: { try ScreenImage.sampleQuestion() }, beginSolving: {}, finish: { [weak self] result in
            switch result {
            case .success(.c): self?.status("Codex test passed. The sample answer was C.")
            case .success(let answer): self?.status("Codex returned \(answer.rawValue). The sample answer should be C.")
            case .failure(let error): self?.status(error.localizedDescription)
            }
        })
    }
}

@main
private enum Main {
    @MainActor
    static func main() {
        if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--validate-shortcut" {
            guard let binding = ShortcutBinding.parse(CommandLine.arguments[2]) else {
                FileHandle.standardError.write(Data("Invalid shortcut. See README.md for supported keys.\n".utf8))
                exit(2)
            }
            print(binding.label)
            return
        }
        let app = NSApplication.shared
        let delegate = CornerController()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}
