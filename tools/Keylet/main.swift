import AppKit

let application = NSApplication.shared
let delegate = App()
application.delegate = delegate
application.setActivationPolicy(.accessory)
if CommandLine.arguments.contains("--check") {
    delegate.loadLayouts()
    let view = SettingsView(app: delegate)
    print("Settings size", view.bounds.size)
    print("Layouts", delegate.layouts.map(\.name))
    print("Active layout", Layout.current)
    do { print("Keyboard services", try Devices().inspect()) }
    catch {
        print(error.localizedDescription)
        exit(1)
    }
    exit(0)
}
application.run()
