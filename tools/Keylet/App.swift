import AppKit
import Carbon
import ServiceManagement

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let monitor = Monitor()
    private var item: NSStatusItem?
    private var window: NSWindow?
    private var timer: Timer?
    private var signals = [DispatchSourceSignal]()
    var active = false
    var message = ""
    var layouts: [Layout] { monitor.layouts }
    lazy var login = SMAppService.mainApp.status
    var prefs = UserDefaults.standard.data(forKey: "settings")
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
        for number in [SIGTERM, SIGINT] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            signals.append(source)
            source.resume()
        }
        let notifications = DistributedNotificationCenter.default()
        notifications.addObserver(self, selector: #selector(selectionChanged),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil)
        notifications.addObserver(self, selector: #selector(sourcesChanged),
            name: Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String), object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake),
            name: NSWorkspace.didWakeNotification, object: nil)
        if UserDefaults.standard.bool(forKey: "enabled") { toggle() }
        updateMenu()
        if !active && !UserDefaults.standard.bool(forKey: "hasShownSettings") { settings() }
    }

    @objc func wake() {
        monitor.resetKeys()
        sourcesChanged()
    }

    @objc func selectionChanged() { refresh(layoutOnly: true) }

    @objc func sourcesChanged() {
        if active || window != nil { loadLayouts() }
        refresh()
    }

    func loadLayouts() {
        monitor.layouts = Layout.available()
        controls?.updateLayouts()
    }

    func refresh(layoutOnly: Bool = false) {
        guard active else { return }
        do { try monitor.refresh(layoutOnly: layoutOnly) }
        catch { pause(error.localizedDescription) }
    }

    @objc func toggle() {
        if active { pause(""); return }
        message = ""
        do {
            loadLayouts()
            try monitor.start()
            active = true
            UserDefaults.standard.set(true, forKey: "enabled")
            timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
            timer?.tolerance = 1
            updateMenu()
        } catch { pause(error.localizedDescription) }
    }

    func pause(_ reason: String) {
        timer?.invalidate()
        timer = nil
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
        if item?.menu == nil {
            let menu = NSMenu()
            menu.addItem(withTitle: "", action: #selector(toggle), keyEquivalent: "").target = self
            menu.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit Keylet", action: #selector(quit), keyEquivalent: "q").target = self
            item?.menu = menu
        }
        item?.menu?.item(at: 0)?.title = active ? "Pause Keylet" : "Enable Keylet"
        controls?.update()
    }

    @objc func quit() { NSApp.terminate(nil) }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            message = ""
        } catch { message = error.localizedDescription }
        login = SMAppService.mainApp.status
        controls?.update()
    }

    private var controls: SettingsView? { window?.contentView as? SettingsView }

    func windowWillClose(_ notification: Notification) {
        window?.makeFirstResponder(nil)
        window = nil
    }

    @objc func settings() {
        if window == nil {
            loadLayouts()
            let view = SettingsView(app: self)
            let panel = NSWindow(contentRect: view.bounds, styleMask: [.titled, .closable, .miniaturizable],
                                 backing: .buffered, defer: false)
            panel.title = "Keylet"
            panel.delegate = self
            panel.contentView = view
            panel.isReleasedWhenClosed = false
            panel.center()
            window = panel
        }
        login = SMAppService.mainApp.status
        controls?.update()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        UserDefaults.standard.set(true, forKey: "hasShownSettings")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings()
        return true
    }
}
