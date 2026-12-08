import AppKit

// `Bao --snapshot <dir>` renders preview PNGs of every weather outfit and edge pose, then exits.
// Handy for checking the look without screen-recording permission.
if let i = CommandLine.arguments.firstIndex(of: "--snapshot") {
    let dir = CommandLine.arguments.count > i + 1 ? CommandLine.arguments[i + 1] : "snapshots"
    renderSnapshots(to: dir)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // no Dock icon, lives in the menu bar
app.run()
