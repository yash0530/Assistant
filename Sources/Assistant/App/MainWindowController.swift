import Cocoa
import SwiftUI

@MainActor
public final class MainWindowController: NSObject, NSWindowDelegate {
    private let telemetryStore: TelemetryStore
    private let macCleanerServer: MacCleanerServer
    public let navState = AssistantNavigationState(initialRoute: .usage)
    public let usageViewModel = UsageViewModel()
    public lazy var cleanerStore = MacCleanerStore(server: macCleanerServer)

    private var window: NSWindow?

    public init(telemetryStore: TelemetryStore, macCleanerServer: MacCleanerServer) {
        self.telemetryStore = telemetryStore
        self.macCleanerServer = macCleanerServer
        super.init()
    }

    public func show(route: AssistantRoute? = nil) {
        if let route {
            navState.selectedRoute = route
        }

        if navState.selectedRoute.isCleanerRoute {
            cleanerStore.connectIfNeeded()
        } else if usageViewModel.report == nil && !usageViewModel.isLoading {
            usageViewModel.load(forceRefresh: false)
        }

        let win = ensureWindow()
        NSApp.setActivationPolicy(.regular)
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func reloadCurrentTab() {
        switch navState.selectedRoute {
        case .usage:
            usageViewModel.load(forceRefresh: true)
        case .cleanerOverview:
            cleanerStore.connectIfNeeded(force: true)
        case .cleanerScan(let scanType):
            if scanType == .homeBreakdown {
                let target = cleanerStore.currentSpacePath.isEmpty ? cleanerStore.homePath : cleanerStore.currentSpacePath
                cleanerStore.navigateSpace(to: target)
            } else {
                cleanerStore.runScan(scanType)
            }
        }
    }

    private func ensureWindow() -> NSWindow {
        if let existing = window {
            return existing
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.titleVisibility = .visible
        win.toolbarStyle = .unifiedCompact
        win.titlebarSeparatorStyle = .none
        win.titlebarAppearsTransparent = true
        win.isReleasedWhenClosed = false
        win.minSize = NSSize(width: 940, height: 640)
        win.delegate = self

        let rootView = AssistantRootView(
            navState: navState,
            usageViewModel: usageViewModel,
            telemetryStore: telemetryStore,
            cleanerStore: cleanerStore
        )
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = []
        win.contentViewController = hostingController
        win.setContentSize(NSSize(width: 1200, height: 780))
        win.center()
        win.setFrameAutosaveName("AssistantMainWindowV4")

        self.window = win
        return win
    }

    public func windowDidBecomeKey(_ notification: Notification) {
        if cleanerStore.isConnected {
            cleanerStore.refreshDiskAndTrash()
        }
    }

    public func windowWillClose(_ notification: Notification) {
        // Tuck back cleanly into the menu bar when the desktop window closes
        DispatchQueue.main.async {
            let hasOtherVisibleWindow = NSApp.windows.contains { win in
                win != self.window && win.isVisible && !win.className.contains("NSPopover")
            }
            if !hasOtherVisibleWindow {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }
}
