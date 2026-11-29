import AppKit
import os
import OverviewIPC
import ServiceManagement

@MainActor
final class AppControls: NSObject, NSMenuDelegate {
    private static let logger = Logger(subsystem: OverviewIPC.bundleIdentifier, category: "Setup")
    private static let welcomeKey = "DidShowWelcome"
    private static let repository = URL(string: "https://github.com/HariohmBhatt/AeroOverview")!
    private static let aeroSpace = URL(string: "https://github.com/nikitabobko/AeroSpace")!
    private static let trackpadSettings = URL(string: "x-apple.systempreferences:com.apple.Trackpad-Settings.extension?MoreGestures")!
    private static let recordingSettings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!

    private let registration = HelperRegistration.embedded
    private let showOverview: () -> Void
    private let chooseDesign: (OverviewDesign) -> Void
    private var statusItem: NSStatusItem?
    private var welcome: NSWindow?
    private var helperTask: Task<Void, Never>?
    private var helperRetry: Task<Void, Never>?
    private var helperError: String?
    private var migrated = false
    private var waitingForApproval = false

    init(showOverview: @escaping () -> Void, chooseDesign: @escaping (OverviewDesign) -> Void) {
        self.showOverview = showOverview
        self.chooseDesign = chooseDesign
    }

    func start(showMenu: Bool) {
        guard Bundle.main.bundleIdentifier == OverviewIPC.bundleIdentifier else { return }
        if showMenu {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let image = NSImage(systemSymbolName: "rectangle.grid.2x2", accessibilityDescription: "AeroOverview")
            image?.isTemplate = true
            item.button?.image = image
            item.button?.toolTip = "AeroOverview"
            let menu = NSMenu()
            menu.delegate = self
            menu.autoenablesItems = false
            item.menu = menu
            statusItem = item
        }
        setUpHelper(showFirstWelcome: !UserDefaults.standard.bool(forKey: Self.welcomeKey))
    }

    private func setUpHelper(showFirstWelcome: Bool = false, retryOnDenial: Bool = true) {
        guard helperTask == nil else { return }
        helperRetry?.cancel()
        helperError = nil
        helperTask = Task {
            defer { helperTask = nil }
            do {
                if try LegacySwipeHelper().remove() {
                    migrated = true
                    Self.logger.notice("Removed the previous standalone swipe helper")
                }
                let stamp = try HelperRegistration.stamp(for: Bundle.main.bundleURL)
                waitingForApproval = try await registration.registerIfNeeded(stamp: stamp) == .requiresApproval
            } catch {
                reportHelperError(error)
                let failure = error as NSError
                // macOS can keep a removed legacy item in its background-item database for about a minute.
                if retryOnDenial, registration.service.status == .notRegistered,
                   failure.code == Int(EPERM), [NSPOSIXErrorDomain, "SMAppServiceErrorDomain"].contains(failure.domain) {
                    helperRetry = Task {
                        try? await Task.sleep(for: .seconds(70))
                        if !Task.isCancelled { setUpHelper(retryOnDenial: false) }
                    }
                }
            }
            if showFirstWelcome {
                showWelcome()
                UserDefaults.standard.set(true, forKey: Self.welcomeKey)
            }
        }
    }

    func checkApproval() {
        if waitingForApproval, registration.service.status == .enabled { setUpHelper() }
    }

    private func helperStatus(_ status: SMAppService.Status) -> String {
        if helperTask != nil { return "Background helper: setting up…" }
        switch status {
        case .enabled: return "Background helper: enabled"
        case .requiresApproval: return "Background helper: approval needed"
        case .notRegistered: return "Background helper: not registered"
        case .notFound: return "Background helper: unavailable"
        @unknown default: return "Background helper: unknown status"
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let status = registration.service.status
        if waitingForApproval, status == .enabled { setUpHelper() }
        menu.removeAllItems()
        menu.addItem(item("Show Overview", #selector(openOverview)))

        let designItem = NSMenuItem(title: "Design", action: nil, keyEquivalent: "")
        let designs = NSMenu(title: "Design")
        designs.autoenablesItems = false
        let selected = OverviewSettings.load(styleOverride: nil, debugLatency: false).design
        for design in OverviewDesign.allCases {
            let choice = item(design.rawValue.capitalized, #selector(selectDesign(_:)))
            choice.representedObject = design.rawValue
            choice.state = design == selected ? .on : .off
            designs.addItem(choice)
        }
        designItem.submenu = designs
        menu.addItem(designItem)
        menu.addItem(item("Open Settings File", #selector(openSettingsFile)))
        menu.addItem(item("Trackpad Settings…", #selector(openTrackpadSettings)))
        menu.addItem(item("Screen Recording Settings…", #selector(openRecordingSettings)))

        menu.addItem(.separator())
        if let helperError {
            let failure = item("Background Helper Error…", #selector(showHelperError))
            failure.toolTip = helperError
            menu.addItem(failure)
        } else {
            menu.addItem(item(helperStatus(status), nil))
        }
        if status == .requiresApproval {
            menu.addItem(item("Allow in Login Items…", #selector(openLoginItems)))
        } else if helperTask == nil, helperError != nil || status != .enabled {
            menu.addItem(item("Retry Background Helper", #selector(retryHelper)))
        }
        if migrated { menu.addItem(item("Previous swipe helper removed", nil)) }

        menu.addItem(.separator())
        menu.addItem(item("Welcome…", #selector(showWelcome)))
        menu.addItem(item("About AeroOverview", #selector(showAbout)))
        menu.addItem(item("Quit", #selector(quit), key: "q"))
        menu.addItem(item("Uninstall Helper & Quit", #selector(uninstallHelper)))
    }

    private func item(_ title: String, _ action: Selector?, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.isEnabled = action != nil
        return item
    }

    @objc private func openOverview() { showOverview() }
    @objc private func selectDesign(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let design = OverviewDesign(rawValue: name) else { return }
        chooseDesign(design)
    }

    @objc private func openSettingsFile() {
        do {
            try OverviewSettings.createFileIfMissing()
            guard let editor = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit") else {
                NSWorkspace.shared.open(OverviewSettings.fileURL)
                return
            }
            NSWorkspace.shared.open([OverviewSettings.fileURL], withApplicationAt: editor,
                                    configuration: NSWorkspace.OpenConfiguration()) { _, error in
                if let error { Task { @MainActor in NSApp.presentError(error) } }
            }
        } catch {
            NSApp.presentError(error)
        }
    }

    @objc private func openTrackpadSettings() { NSWorkspace.shared.open(Self.trackpadSettings) }
    @objc private func openRecordingSettings() { NSWorkspace.shared.open(Self.recordingSettings) }
    @objc private func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }
    @objc private func openAeroSpace() { NSWorkspace.shared.open(Self.aeroSpace) }
    @objc private func retryHelper() { setUpHelper() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func showHelperError() {
        guard let helperError else { return }
        let alert = NSAlert()
        alert.messageText = "Could not set up the background helper"
        alert.informativeText = helperError
        NSApp.activate()
        alert.runModal()
    }

    @objc private func uninstallHelper() {
        guard helperTask == nil else { return }
        helperRetry?.cancel()
        do {
            try registration.unregister()
            quit()
        } catch {
            reportHelperError(error)
        }
    }

    private func reportHelperError(_ error: Error) {
        Self.logger.error("Background helper setup failed. \(String(reflecting: error), privacy: .public)")
        helperError = error.localizedDescription
    }

    @objc private func showAbout() {
        NSApp.activate()
        let credits = NSAttributedString(string: "AeroOverview on GitHub", attributes: [.link: Self.repository])
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    @objc private func showWelcome() {
        let window = welcome ?? NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Welcome to AeroOverview"
        window.isReleasedWhenClosed = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)

        func section(_ title: String, _ message: String, button: String? = nil, action: Selector? = nil) {
            let heading = NSTextField(labelWithString: title)
            heading.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
            if let previous = stack.arrangedSubviews.last { stack.setCustomSpacing(16, after: previous) }
            stack.addArrangedSubview(heading)
            let body = NSTextField(wrappingLabelWithString: message)
            body.preferredMaxLayoutWidth = 385
            stack.addArrangedSubview(body)
            body.widthAnchor.constraint(lessThanOrEqualToConstant: 385).isActive = true
            if let button, let action {
                stack.addArrangedSubview(NSButton(title: button, target: self, action: action))
            }
        }

        if (try? AeroSpaceClient.resolveBinary()) != nil {
            section("AeroSpace", "AeroSpace command-line tool found.")
        } else {
            section("AeroSpace", "Install AeroSpace so AeroOverview can read your workspaces.",
                    button: "Get AeroSpace…", action: #selector(openAeroSpace))
        }
        if CGPreflightScreenCaptureAccess() {
            section("Screen Recording", "AeroOverview can capture window thumbnails.")
        } else {
            section("Screen Recording", "Allow AeroOverview to capture window thumbnails. Then quit and reopen the app.",
                    button: "Allow Screen Recording…", action: #selector(requestScreenRecording))
        }
        section("Trackpad", "In Trackpad → More Gestures, turn off Mission Control and App Exposé (three- or four-finger vertical swipes). Turn off Swipe between full-screen applications (three- or four-finger horizontal swipes).",
                button: "Open Trackpad Settings…", action: #selector(openTrackpadSettings))
        if registration.service.status == .requiresApproval {
            section("Background helper", "Allow AeroOverview under Login Items to enable four-finger swipes.",
                    button: "Allow in Login Items…", action: #selector(openLoginItems))
        } else if let helperError {
            section("Background helper", helperError, button: "Retry Background Helper", action: #selector(retryHelper))
        }

        window.contentView = stack
        window.setContentSize(stack.fittingSize)
        if welcome == nil || !window.isVisible { window.center() }
        welcome = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func requestScreenRecording() {
        Task {
            if !CGPreflightScreenCaptureAccess() {
                let allowed = await Task.detached { CGRequestScreenCaptureAccess() }.value
                if !allowed { openRecordingSettings() }
            }
        }
    }
}
