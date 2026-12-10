import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

var controller: AppController?
if !DebugModes.runIfRequested(CommandLine.arguments) {
    controller = AppController(arguments: CommandLine.arguments)
    controller?.launch()
}
app.run()
