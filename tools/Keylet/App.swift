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

final class SettingsView: NSView {
    private unowned let app: App
    private let state = NSTextField(labelWithString: "")
    private let notice = NSTextField(wrappingLabelWithString: "")
    private let action = NSButton()
    private let permissions = NSStackView()
    private let approval = NSButton()
    private let login = NSButton(checkboxWithTitle: "Open at login", target: nil, action: nil)
    private let sources: [WritableKeyPath<Preferences, String>] = [\.left, \.right, \.space]
    private let switches: [WritableKeyPath<Preferences, Bool>] = [\.swap, \.hyper, \.navigation, \.capsToggle]
    private let delays: [WritableKeyPath<Preferences, Int>] = [\.tap, \.doubleTap]
    private var pickers = [NSPopUpButton]()
    private var checks = [NSButton]()
    private var timers = [(NSStepper, NSTextField)]()

    required init?(coder: NSCoder) { nil }

    init(app: App) {
        self.app = app
        super.init(frame: NSRect(x: 0, y: 0, width: 470, height: 554))
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 18)
        ])
        func row(_ views: NSView...) {
            let line = NSStackView(views: views)
            line.alignment = .centerY
            stack.addArrangedSubview(line)
            line.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        func section(_ title: String) {
            let rule = NSBox()
            rule.boxType = .separator
            stack.addArrangedSubview(rule)
            rule.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            let label = NSTextField(labelWithString: title)
            label.font = .boldSystemFont(ofSize: 13)
            stack.addArrangedSubview(label)
        }
        func checkbox(_ title: String) {
            let button = NSButton(checkboxWithTitle: title, target: self, action: #selector(changeSwitch))
            button.tag = checks.count
            checks.append(button)
            stack.addArrangedSubview(button)
        }
        func delay(_ title: String, maximum: Int) {
            let step = NSStepper()
            step.setAccessibilityLabel(title)
            step.minValue = 100
            step.maxValue = Double(maximum)
            step.increment = 25
            step.tag = timers.count
            step.target = self
            step.action = #selector(changeDelay)
            let value = NSTextField(labelWithString: "")
            timers.append((step, value))
            row(NSTextField(labelWithString: title), NSView(), value, step)
        }
        state.font = .boldSystemFont(ofSize: 16)
        action.bezelStyle = .rounded
        action.target = app
        action.action = #selector(App.toggle)
        row(state, NSView(), action)
        notice.widthAnchor.constraint(equalToConstant: 426).isActive = true
        stack.addArrangedSubview(notice)
        permissions.addArrangedSubview(NSButton(title: "Accessibility…", target: self, action: #selector(accessibility)))
        permissions.addArrangedSubview(NSButton(title: "Input Monitoring…", target: self, action: #selector(input)))
        stack.addArrangedSubview(permissions)
        section("Keyboard layouts")
        for title in ["Left ⌘ tap", "Right ⌘ tap", "⌘ Space"] {
            let picker = NSPopUpButton()
            picker.tag = pickers.count
            picker.target = self
            picker.action = #selector(changeLayout)
            picker.setAccessibilityLabel(title)
            picker.widthAnchor.constraint(equalToConstant: 290).isActive = true
            pickers.append(picker)
            row(NSTextField(labelWithString: title), NSView(), picker)
        }
        delay("Tap timeout", maximum: 800)
        checkbox("Swap § and ` for Seigiard Cyrillic")
        section("Caps Lock")
        checkbox("Hold for Hyper (⌃⇧⌘)")
        checkbox("Navigate with H J K L")
        let hint = NSTextField(labelWithString: "H J K L  →  ← ↓ ↑ →     D  →  Shift     F  →  Option\nU O  →  ⌘↑ ⌘↓     Semicolon  →  ⌘→")
        hint.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: 12)
        stack.addArrangedSubview(hint)
        checkbox("Double-tap right Shift for Caps Lock")
        delay("Double tap", maximum: 500)
        section("General")
        login.target = self
        login.action = #selector(changeLogin)
        approval.title = "Review Login Items…"
        approval.bezelStyle = .rounded
        approval.target = self
        approval.action = #selector(reviewLogin)
        row(login, approval, NSView(), NSButton(title: "Quit Keylet", target: app, action: #selector(App.quit)))
        updateLayouts()
        update()
    }

    func updateLayouts() {
        for picker in pickers {
            let id = app.prefs[keyPath: sources[picker.tag]]
            picker.removeAllItems()
            picker.addItem(withTitle: "Keep current")
            for layout in app.layouts {
                let item = NSMenuItem(title: layout.name, action: nil, keyEquivalent: "")
                item.representedObject = layout.id
                picker.menu?.addItem(item)
            }
            if id.isEmpty { picker.selectItem(at: 0) }
            else if let item = picker.itemArray.first(where: { $0.representedObject as? String == id }) {
                picker.select(item)
            } else {
                picker.addItem(withTitle: "Unavailable")
                picker.select(picker.lastItem)
            }
        }
    }

    func update() {
        state.stringValue = app.active ? "Keylet is active" : "Keylet is paused"
        action.title = app.active ? "Pause" : "Enable"
        notice.stringValue = app.message.isEmpty
            ? "Pause Karabiner before enabling Keylet. Allow Keylet in Accessibility and Input Monitoring."
            : app.message
        notice.textColor = app.message.isEmpty ? .secondaryLabelColor : .systemRed
        notice.isHidden = app.active && app.message.isEmpty
        permissions.isHidden = app.active
        for button in checks { button.state = app.prefs[keyPath: switches[button.tag]] ? .on : .off }
        checks[2].isEnabled = app.prefs.hyper
        for (step, value) in timers {
            step.integerValue = app.prefs[keyPath: delays[step.tag]]
            value.stringValue = "\(step.integerValue) ms"
            step.setAccessibilityValueDescription(value.stringValue)
            step.isEnabled = step.tag == 0 || app.prefs.capsToggle
        }
        login.state = app.login == .enabled || app.login == .requiresApproval ? .on : .off
        approval.isHidden = app.login != .requiresApproval
    }

    @objc private func changeLayout(_ sender: NSPopUpButton) {
        app.prefs[keyPath: sources[sender.tag]] = sender.selectedItem?.representedObject as? String ?? ""
    }

    @objc private func changeSwitch(_ sender: NSButton) {
        app.prefs[keyPath: switches[sender.tag]] = sender.state == .on
        update()
    }

    @objc private func changeDelay(_ sender: NSStepper) {
        app.prefs[keyPath: delays[sender.tag]] = sender.integerValue
        update()
    }

    @objc private func changeLogin() { app.setLogin(login.state == .on) }
    @objc private func reviewLogin() { SMAppService.openSystemSettingsLoginItems() }
    @objc private func accessibility() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        openPrivacy("Accessibility")
    }
    @objc private func input() {
        _ = CGRequestListenEventAccess()
        openPrivacy("ListenEvent")
    }
    private func openPrivacy(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
