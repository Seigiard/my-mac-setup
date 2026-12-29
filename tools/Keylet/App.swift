import SwiftUI
import Carbon
import ServiceManagement

final class App: NSObject, NSApplicationDelegate, ObservableObject {
    private let monitor = Monitor()
    private var item: NSStatusItem?
    private var window: NSWindow?
    private var timer: Timer?
    @Published var active = false
    @Published var message = ""
    @Published var layouts = Layout.available()
    @Published var login = SMAppService.mainApp.status
    @Published var prefs = UserDefaults.standard.data(forKey: "settings")
        .flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences() {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(prefs), forKey: "settings")
            monitor.preferences = prefs
            refresh()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        monitor.failed = { [weak self] reason in self?.pause(reason) }
        monitor.preferences = prefs
        for name in [kTISNotifySelectedKeyboardInputSourceChanged, kTISNotifyEnabledKeyboardInputSourcesChanged] {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(sourcesChanged),
                name: Notification.Name(name! as String), object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(sourcesChanged),
            name: NSWorkspace.didWakeNotification, object: nil)
        if UserDefaults.standard.bool(forKey: "enabled") { toggle() }
        updateMenu()
        if !active { settings() }
    }

    @objc func sourcesChanged() {
        layouts = Layout.available()
        monitor.layouts = layouts
        refresh()
    }

    func refresh() {
        guard active else { return }
        do { try monitor.refresh() }
        catch { pause(error.localizedDescription) }
    }

    @objc func toggle() {
        if active { pause(""); return }
        message = ""
        do {
            try monitor.start()
            active = true
            UserDefaults.standard.set(true, forKey: "enabled")
            timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
            updateMenu()
        } catch { pause(error.localizedDescription) }
    }

    func pause(_ reason: String) {
        timer?.invalidate()
        active = false
        UserDefaults.standard.set(false, forKey: "enabled")
        message = reason
        do { try monitor.stop() }
        catch { message = error.localizedDescription }
        updateMenu()
        if !message.isEmpty { settings() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if active { try? monitor.stop() }
    }

    func updateMenu() {
        if item == nil { item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength) }
        item?.button?.image = NSImage(systemSymbolName: active ? "keyboard.fill" : "keyboard",
                                     accessibilityDescription: "Keylet")
        item?.button?.image?.isTemplate = true
        item?.button?.toolTip = active ? "Keylet" : "Keylet paused"
        let menu = NSMenu()
        for (title, action, key) in [
            (active ? "Pause Keylet" : "Enable Keylet", #selector(toggle), ""),
            ("Settings…", #selector(settings), ","), ("Quit Keylet", #selector(quit), "q")
        ] {
            if key == "q" { menu.addItem(.separator()) }
            menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = self
        }
        item?.menu = menu
    }

    @objc func quit() { NSApp.terminate(nil) }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            message = ""
        } catch { message = error.localizedDescription }
        login = SMAppService.mainApp.status
    }

    @objc func settings() {
        if window == nil {
            let panel = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(app: self)))
            panel.title = "Keylet"
            panel.styleMask = [.titled, .closable, .miniaturizable]
            panel.isReleasedWhenClosed = false
            panel.center()
            window = panel
        }
        login = SMAppService.mainApp.status
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings()
        return true
    }
}

struct SettingsView: View {
    @ObservedObject var app: App

    func picker(_ label: String, _ id: Binding<String>) -> some View {
        Picker(label, selection: id) {
            Text("Keep current").tag("")
            ForEach(app.layouts) { Text($0.name).tag($0.id) }
            if !id.wrappedValue.isEmpty && !app.layouts.contains(where: { $0.id == id.wrappedValue }) {
                Text("Unavailable").tag(id.wrappedValue)
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "keyboard").font(.title)
                Text(app.active ? "Keylet is active" : "Keylet is paused").font(.headline)
                Spacer()
                Button(app.active ? "Pause" : "Enable", action: app.toggle)
                    .buttonStyle(.borderedProminent)
            }.padding()
            Divider()
            Form {
                if !app.message.isEmpty { Text(app.message).foregroundStyle(.red) }
                if !app.active {
                    Section {
                        Text("Pause Karabiner before enabling Keylet. Allow Keylet in Accessibility and Input Monitoring.")
                        HStack {
                            Button("Accessibility…") {
                                _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                                openPrivacy("Accessibility")
                            }
                            Button("Input Monitoring…") {
                                _ = CGRequestListenEventAccess()
                                openPrivacy("ListenEvent")
                            }
                        }
                    }
                }
                Section("Keyboard layouts") {
                    picker("Left ⌘ tap", $app.prefs.left)
                    picker("Right ⌘ tap", $app.prefs.right)
                    picker("⌘ Space", $app.prefs.space)
                    Stepper("Tap timeout  ·  \(app.prefs.tap) ms", value: $app.prefs.tap, in: 100...800, step: 25)
                    Toggle("Swap § and ` for Seigiard Cyrillic", isOn: $app.prefs.swap)
                }
                Section("Caps Lock") {
                    Toggle("Hold for Hyper (⌃⇧⌘)", isOn: $app.prefs.hyper)
                    Toggle("Navigate with H J K L", isOn: $app.prefs.navigation).disabled(!app.prefs.hyper)
                    Text("H J K L  →  ← ↓ ↑ →     D  →  Shift     F  →  Option\nU O  →  ⌘↑ ⌘↓     Semicolon  →  ⌘→")
                        .foregroundStyle(.secondary).font(.callout)
                    Toggle("Double-tap right Shift for Caps Lock", isOn: $app.prefs.capsToggle)
                    Stepper("Double tap  ·  \(app.prefs.doubleTap) ms", value: $app.prefs.doubleTap,
                            in: 100...500, step: 25).disabled(!app.prefs.capsToggle)
                }
                Section("General") {
                    Toggle("Open at login", isOn: Binding(get: { app.login == .enabled || app.login == .requiresApproval },
                                                         set: app.setLogin))
                    if app.login == .requiresApproval {
                        Button("Review Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    Button("Quit Keylet", action: app.quit)
                }
            }.formStyle(.grouped)
        }.frame(width: 500, height: 660)
    }

    func openPrivacy(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
