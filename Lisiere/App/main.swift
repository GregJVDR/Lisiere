import AppKit

let app = NSApplication.shared
#if DEBUG
if let index = CommandLine.arguments.firstIndex(of: "--render"), CommandLine.arguments.count > index + 1 {
    PreviewRenderer.run(directory: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
    exit(0)
}
if let index = CommandLine.arguments.firstIndex(of: "--demo"), CommandLine.arguments.count > index + 1 {
    MainActor.assumeIsolated { DemoRenderer.run(directory: URL(fileURLWithPath: CommandLine.arguments[index + 1])) }
    exit(0)
}
#endif
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
