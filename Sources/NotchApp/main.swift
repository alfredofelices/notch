import AppKit

let app = NSApplication.shared
#if DEBUG
// Draws every state of the views to PNG files, and quits.
if let flag = CommandLine.arguments.firstIndex(of: "--snapshots"), CommandLine.arguments.indices.contains(flag + 1) {
    try Snapshots.write(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]))
    exit(0)
}
#endif
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
