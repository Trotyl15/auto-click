import AppKit
import ApplicationServices
import CoreGraphics
import ScreenCaptureKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private let folderLabel = NSTextField(wrappingLabelWithString: "Choose a folder containing your button screenshots.")
    private let interval = NSTextField(string: "500")
    private let status = NSTextField(wrappingLabelWithString: "Stopped")
    private let logs = NSTextView()
    private let startButton = NSButton(title: "Start", target: nil, action: nil)
    private let stopButton = NSButton(title: "Stop", target: nil, action: nil)
    private let chooseButton = NSButton(title: "Choose image folder…", target: nil, action: nil)
    private var folder: URL?
    private var worker: Process?
    private var stopping = false
    private var checkingPermissions = false
    private let permissionChecks = PermissionChecks(
        accessibilityStatus: { AXIsProcessTrusted() },
        screenRecordingStatus: { CGPreflightScreenCaptureAccess() },
        probeScreenRecording: { completion in
            SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
                DispatchQueue.main.async { completion(content != nil && error == nil) }
            }
        },
        requestAccessibility: {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 500),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Auto Click"
        window.minSize = NSSize(width: 560, height: 460)
        window.delegate = self
        let content = NSStackView()
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 14
        content.translatesAutoresizingMaskIntoConstraints = false
        window.contentView!.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: window.contentView!.leadingAnchor, constant: 24),
            content.trailingAnchor.constraint(equalTo: window.contentView!.trailingAnchor, constant: -24),
            content.topAnchor.constraint(equalTo: window.contentView!.topAnchor, constant: 24),
            content.bottomAnchor.constraint(equalTo: window.contentView!.bottomAnchor, constant: -24)
        ])

        let title = NSTextField(labelWithString: "Auto Click")
        title.font = .boldSystemFont(ofSize: 26)
        content.addArrangedSubview(title)
        let instructions = NSTextField(wrappingLabelWithString:
            "Select a folder of PNG or JPEG button screenshots. Images are matched in filename order. This version keeps the original Retina (2×) display assumption.")
        content.addArrangedSubview(instructions)
        chooseButton.target = self
        chooseButton.action = #selector(chooseFolder)
        content.addArrangedSubview(chooseButton)
        folderLabel.textColor = .secondaryLabelColor
        content.addArrangedSubview(folderLabel)

        interval.widthAnchor.constraint(equalToConstant: 80).isActive = true
        let intervalRow = NSStackView(views: [NSTextField(labelWithString: "Check every"), interval,
                                            NSTextField(labelWithString: "milliseconds (1–5000)")])
        intervalRow.spacing = 8
        content.addArrangedSubview(intervalRow)
        startButton.target = self
        startButton.action = #selector(start)
        stopButton.target = self
        stopButton.action = #selector(stop)
        stopButton.isEnabled = false
        let permissions = NSButton(title: "Permissions…", target: self, action: #selector(showPermissions))
        let controls = NSStackView(views: [startButton, stopButton, permissions])
        controls.spacing = 10
        content.addArrangedSubview(controls)
        content.addArrangedSubview(status)

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        logs.isEditable = false
        logs.isRichText = false
        logs.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        logs.textColor = .textColor
        logs.backgroundColor = .textBackgroundColor
        logs.autoresizingMask = [.width]
        logs.isVerticallyResizable = true
        logs.textContainer?.widthTracksTextView = true
        scroll.documentView = logs
        content.addArrangedSubview(scroll)
        scroll.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 100).isActive = true
        for label in [instructions, folderLabel, status] {
            label.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        }
        if let path = UserDefaults.standard.string(forKey: "imageFolder") {
            folder = URL(fileURLWithPath: path)
            folderLabel.stringValue = path
        }
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Auto Click", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let item = NSMenuItem()
        item.submenu = appMenu
        menu.addItem(item)
        NSApp.mainMenu = menu
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use this folder"
        if panel.runModal() == .OK, let url = panel.url {
            folder = url
            folderLabel.stringValue = url.path
            UserDefaults.standard.set(url.path, forKey: "imageFolder")
        }
    }

    @objc private func showPermissions() {
        guard !checkingPermissions else { return }
        checkingPermissions = true
        permissionChecks.check(retryScreenRecording: true) { [weak self] state in
            guard let self else { return }
            self.checkingPermissions = false
            if state.ready {
                self.appendLog("Accessibility and Screen Recording are ready.\n")
                if self.worker == nil { self.status.stringValue = "Permissions ready. Click Start." }
                return
            }
            self.permissionChecks.requestAccessibilityIfNeeded(state)
            self.explainMissingPermissions(state)
            let pane = !state.accessibility ? "Privacy_Accessibility" : "Privacy_ScreenCapture"
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func explainMissingPermissions(_ state: PermissionState) {
        status.stringValue = "Waiting for \(state.missingNames). Use Permissions… to check access."
        appendLog("Access unavailable to this running copy: \(state.missingNames).\n")
        appendLog("App location: \(Bundle.main.bundleURL.path)\n")
        appendLog("Quit all Auto Click copies, install this version in Applications, and reopen it there after changing permissions. If Settings already shows access enabled after an update, remove the old Auto Click entry and add the installed app again. Ad-hoc signed updates can require a new macOS grant.\n")
    }

    @objc private func start() {
        guard worker == nil, !checkingPermissions else { return }
        guard let folder else {
            chooseFolder()
            return
        }
        guard let milliseconds = Int(interval.stringValue), (1...5000).contains(milliseconds) else {
            status.stringValue = "Enter an interval between 1 and 5000 milliseconds."
            return
        }
        checkingPermissions = true
        startButton.isEnabled = false
        chooseButton.isEnabled = false
        interval.isEnabled = false
        status.stringValue = "Checking permissions…"
        permissionChecks.check { [weak self] state in
            guard let self else { return }
            self.checkingPermissions = false
            self.startButton.isEnabled = true
            self.chooseButton.isEnabled = true
            self.interval.isEnabled = true
            guard state.ready else {
                self.explainMissingPermissions(state)
                return
            }
            self.startWorker(folder: folder, milliseconds: milliseconds)
        }
    }

    private func startWorker(folder: URL, milliseconds: Int) {
        guard let executable = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("auto-click") else { return }
        let process = Process()
        process.executableURL = executable
        process.arguments = ["--images", folder.path, "--interval", String(milliseconds)]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            logs.string = ""
            try process.run()
            worker = process
            startButton.isEnabled = false
            chooseButton.isEnabled = false
            interval.isEnabled = false
            stopButton.isEnabled = true
            status.stringValue = "Running. Switch to the target window. Click Stop or press ⌘Q to stop."
            // Drain output before reporting exit so startup errors remain visible.
            DispatchQueue.global(qos: .utility).async { [weak self] in
                while true {
                    let data = pipe.fileHandleForReading.availableData
                    if data.isEmpty { break }
                    let text = String(decoding: data, as: UTF8.self)
                    DispatchQueue.main.async { self?.appendLog(text) }
                }
                process.waitUntilExit()
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.worker = nil
                    self.startButton.isEnabled = true
                    self.chooseButton.isEnabled = true
                    self.interval.isEnabled = true
                    self.stopButton.isEnabled = false
                    self.status.stringValue = process.terminationStatus == 0 || self.stopping
                        ? "Stopped" : "Stopped with an error. See the log below."
                    self.stopping = false
                }
            }
        } catch {
            status.stringValue = "Could not start: \(error.localizedDescription)"
        }
    }

    private func appendLog(_ text: String) {
        logs.textStorage?.append(NSAttributedString(string: text, attributes: [
            .foregroundColor: NSColor.textColor,
            .font: logs.font ?? NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        ]))
        if logs.string.utf16.count > 60000 {
            logs.textStorage?.deleteCharacters(in: NSRange(location: 0, length: logs.string.utf16.count - 40000))
        }
        logs.scrollToEndOfDocument(nil)
    }

    @objc private func stop() {
        stopping = true
        worker?.terminate()
        status.stringValue = "Stopping…"
        stopButton.isEnabled = false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        worker?.terminate()
        worker?.waitUntilExit()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
