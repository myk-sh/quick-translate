import AppKit
import SwiftUI

// Exercise AppKit's actual popover sizing. Setting the window size manually
// to the hosting view's fittingSize masks the loading-to-result regression.
@main
struct PopoverCheck {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = item.button else { fatalError("No status bar") }
        button.title = "T"
        let popover = NSPopover()
        popover.animates = false
        popover.behavior = .applicationDefined
        let suite = UUID().uuidString
        let settings = UserDefaults(suiteName: suite)!
        settings.set(true, forKey: "learnThai")
        settings.set(true, forKey: "hideEnglish")
        // Keep this English-dominant to exercise the local passthrough path
        // without requiring a specific language pack or reading the clipboard.
        let sample = "วันนี้\n" + String(repeating: "Today is a wonderful day to practice reading.\n", count: 24)
        precondition(Request(sample).isEnglish)
        let panel = Panel(.text(sample), availableHeight: 800).defaultAppStorage(settings)
        let host = NSHostingController(rootView: panel)
        popover.contentViewController = host
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            try? await Task.sleep(for: .milliseconds(750))
            let compact = host.view.bounds.height
            settings.set(false, forKey: "hideEnglish")
            try? await Task.sleep(for: .milliseconds(750))
            let expanded = host.view.bounds.height
            settings.set(true, forKey: "hideEnglish")
            try? await Task.sleep(for: .milliseconds(750))
            let collapsed = host.view.bounds.height
            print("Popover heights", compact, expanded, collapsed)
            popover.close()
            NSStatusBar.system.removeStatusItem(item)
            settings.removePersistentDomain(forName: suite)
            guard compact > 300, expanded > compact + 130, expanded < 775,
                  abs(compact - collapsed) < 2 else { exit(1) }
            exit(0)
        }
        app.run()
    }
}
