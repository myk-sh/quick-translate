import AppKit
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = item.button else { return }
        button.image = NSImage(systemSymbolName: "translate", accessibilityDescription: "Quick Translate")
            ?? NSImage(systemSymbolName: "character.bubble", accessibilityDescription: "Quick Translate")
        button.toolTip = "Translate clipboard to English"
        button.target = self
        button.action = #selector(toggle)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        popover.behavior = .transient
        popover.delegate = self
    }

    @objc private func toggle() {
        guard let button = item.button else { return }
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            popover.close()
            let menu = NSMenu()
            menu.addItem(withTitle: "Translate Clipboard", action: #selector(translateClipboard), keyEquivalent: "").target = self
            let learn = menu.addItem(withTitle: "Learn Thai", action: #selector(toggleLearning), keyEquivalent: "")
            learn.target = self
            learn.state = UserDefaults.standard.bool(forKey: "learnThai") ? .on : .off
            let due = Deck.shared.due().count
            let review = due == 0 ? "Review Thai Words" : "Review Thai Words (\(due) due)"
            menu.addItem(withTitle: review, action: #selector(reviewWords), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Show in Finder", action: #selector(revealApp), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit Quick Translate", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
            return
        }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        translateClipboard()
    }

    @objc private func toggleLearning() {
        let settings = UserDefaults.standard
        settings.set(!settings.bool(forKey: "learnThai"), forKey: "learnThai")
    }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    @objc private func translateClipboard() {
        NSApp.activate(ignoringOtherApps: true)
        show(Panel(ClipboardInput.read()))
    }

    @objc private func reviewWords() {
        NSApp.activate(ignoringOtherApps: true)
        show(Review(deck: Deck.shared))
    }

    private func show<Content: View>(_ content: Content) {
        guard let button = item.button else { return }
        popover.contentViewController = NSHostingController(rootView: content)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
    }
}
