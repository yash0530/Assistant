import Cocoa
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private let store = TelemetryStore()
    private let macCleanerServer = MacCleanerServer()
    private lazy var mainWindowController = MainWindowController(
        telemetryStore: store,
        macCleanerServer: macCleanerServer
    )

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu bar accessory by default; elevates to .regular when desktop window is open
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: 14.0, weight: .regular)
            if let image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Assistant")?.withSymbolConfiguration(symbolConfig) {
                image.isTemplate = true
                button.image = image
            }
            button.target = self
            button.action = #selector(statusBarButtonClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        let hostingController = NSHostingController(rootView: PopoverHUDView(
            store: store,
            onOpenAssistant: { [weak self] in
                self?.openAssistantWindow()
            },
            onViewUsage: { [weak self] in
                self?.openUsageDashboard()
            },
            onOpenMacCleaner: { [weak self] in
                self?.openMacCleaner()
            }
        ))
        hostingController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hostingController

        // Pre-warm SQLite analytics & Python Mac Cleaner service in parallel
        Task.detached(priority: .userInitiated) {
            _ = UsageAnalyticsEngine.shared.query(start: nil, end: nil, forceRefresh: false)
        }
        Task.detached(priority: .userInitiated) { [macCleanerServer] in
            _ = macCleanerServer.ensureRunning()
        }

        if CommandLine.arguments.contains("--open") {
            DispatchQueue.main.async { [weak self] in
                self?.mainWindowController.show(route: .usage)
            }
        }
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            mainWindowController.show(route: nil)
        }
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        macCleanerServer.stop()
    }

    @objc private func statusBarButtonClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }

        if event.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(NSMenuItem(title: "Open Assistant", action: #selector(openAssistantWindow), keyEquivalent: "o"))
            menu.addItem(NSMenuItem.separator())
            menu.addItem(NSMenuItem(title: "Usage & ROI", action: #selector(openUsageDashboard), keyEquivalent: "1"))
            menu.addItem(NSMenuItem(title: "Mac Cleaner", action: #selector(openMacCleaner), keyEquivalent: "2"))
            menu.addItem(NSMenuItem(title: "Space Explorer", action: #selector(openSpaceExplorer), keyEquivalent: "3"))
            menu.addItem(NSMenuItem(title: "Refresh Telemetry", action: #selector(refreshNow), keyEquivalent: "r"))
            menu.addItem(NSMenuItem.separator())
            menu.addItem(NSMenuItem(title: "Quit Assistant", action: #selector(quitApp), keyEquivalent: "q"))
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            togglePopover()
        }
    }

    @objc public func openAssistantWindow() {
        popover.performClose(nil)
        mainWindowController.show(route: nil)
    }

    @objc public func openUsageDashboard() {
        popover.performClose(nil)
        mainWindowController.show(route: .usage)
    }

    @objc public func openMacCleaner() {
        popover.performClose(nil)
        mainWindowController.show(route: .cleanerOverview)
    }

    @objc public func openSpaceExplorer() {
        popover.performClose(nil)
        mainWindowController.show(route: .cleanerScan(.homeBreakdown))
    }

    @objc public func reloadCurrentTab() {
        mainWindowController.reloadCurrentTab()
    }

    @objc public func togglePopover() {
        guard let button = statusItem.button else { return }

        if popover.isShown {
            popover.performClose(nil)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    @objc private func refreshNow() {
        store.refresh(force: true)
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Assistant")
        appMenu.addItem(withTitle: "Open Assistant", action: #selector(openAssistantWindow), keyEquivalent: "o")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit Assistant", action: #selector(quitApp), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "Usage & ROI", action: #selector(openUsageDashboard), keyEquivalent: "1")
        viewMenu.addItem(withTitle: "Disk Overview", action: #selector(openMacCleaner), keyEquivalent: "2")
        viewMenu.addItem(withTitle: "Space Explorer", action: #selector(openSpaceExplorer), keyEquivalent: "3")
        viewMenu.addItem(NSMenuItem.separator())
        viewMenu.addItem(withTitle: "Refresh", action: #selector(reloadCurrentTab), keyEquivalent: "r")
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }
}
