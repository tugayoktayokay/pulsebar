import AppKit
import SwiftUI
import Carbon
import PulseBarCore

@main
struct PulseBarMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover?
    private var state: AppState!
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        state = AppState()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.action = #selector(togglePopover(_:))
            button.target = self
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
            button.imagePosition = .imageLeading
            button.image = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "PulseBar")
            button.image?.isTemplate = true
        }

        state.onStatusBarUpdate = { [weak self] in
            self?.updateStatusButton()
        }
        updateStatusButton()

        // Global shortcut: Option + Shift + A (keyCode 0 = 'A') -> Toggle Keep Awake with HUD
        GlobalHotKeyManager.shared.register(
            keyCode: 0,
            modifiers: UInt32(optionKey | shiftKey)
        ) { [weak self] in
            self?.state.toggleAwakeWithHUD()
        }
    }

    private func updateStatusButton() {
        guard let button = statusItem.button else { return }
        let title = state.menuBarTitle()
        button.title = title.isEmpty ? "" : " \(title)"
    }

    @objc private func togglePopover(_ sender: Any?) {
        if let pop = popover, pop.isShown {
            closePopover()
            return
        }

        let pop = ensurePopover()
        guard let button = statusItem.button else { return }
        state.setPopoverOpen(true)
        pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApplication.shared.activate(ignoringOtherApps: true)

        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closePopover()
        }
    }

    private func ensurePopover() -> NSPopover {
        if let existing = popover { return existing }
        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = false
        pop.delegate = self
        pop.contentSize = NSSize(width: 360, height: 470)
        let host = NSHostingController(rootView: PopoverView(state: state))
        host.sizingOptions = .preferredContentSize
        pop.contentViewController = host
        popover = pop
        return pop
    }

    private func closePopover() {
        popover?.performClose(nil)
        state.setPopoverOpen(false)
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    func popoverDidClose(_ notification: Notification) {
        state.setPopoverOpen(false)
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
}
