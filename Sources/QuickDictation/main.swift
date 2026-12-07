import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

if !DebugModes.runIfRequested(CommandLine.arguments) {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    statusItem.button?.image = NSImage(systemSymbolName: "mic", accessibilityDescription: "Quick Dictation")
}
app.run()
