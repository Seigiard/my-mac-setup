import SwiftUI

let application = NSApplication.shared
let delegate = App()
application.delegate = delegate
application.setActivationPolicy(.accessory)
if CommandLine.arguments.contains("--check") {
    let view = NSHostingController(rootView: SettingsView(app: delegate))
    print("Settings size", view.view.fittingSize)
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
