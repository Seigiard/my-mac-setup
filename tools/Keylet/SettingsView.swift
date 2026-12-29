import AppKit
import ServiceManagement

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
    private var fields = [NSTextField]()
    private let stack = NSStackView()
    private let dot = NSImageView()
    private let guide = NSStackView()
    private let width: CGFloat = 440

    required init?(coder: NSCoder) { nil }

    init(app: App) {
        self.app = app
        super.init(frame: NSRect(x: 0, y: 0, width: 484, height: 550))
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            stack.widthAnchor.constraint(equalToConstant: width),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 16)
        ])

        dot.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)
        dot.symbolConfiguration = .init(pointSize: 8, weight: .regular)
        state.font = .systemFont(ofSize: 13, weight: .semibold)
        action.bezelStyle = .rounded
        action.target = app
        action.action = #selector(App.toggle)
        append(row(dot, state, NSView(), action))
        notice.preferredMaxLayoutWidth = width
        append(notice)
        permissions.addArrangedSubview(NSButton(title: "Accessibility…", target: self, action: #selector(accessibility)))
        permissions.addArrangedSubview(NSButton(title: "Input Monitoring…", target: self, action: #selector(input)))
        permissions.addArrangedSubview(NSView())
        append(permissions)

        var layouts = [NSView]()
        for title in ["Left ⌘", "Right ⌘", "⌘ Space"] {
            let picker = NSPopUpButton()
            picker.tag = pickers.count
            picker.target = self
            picker.action = #selector(changeLayout)
            picker.setAccessibilityLabel(title)
            picker.widthAnchor.constraint(equalToConstant: 254).isActive = true
            pickers.append(picker)
            layouts.append(row(NSTextField(labelWithString: title), NSView(), picker))
        }
        layouts.append(row(NSTextField(labelWithString: "Tap timeout"), NSView(), delay("Tap timeout")))
        layouts.append(row(checkbox("Swap § and ` for Seigiard Cyrillic"), NSView()))
        section("Keyboard layouts", layouts)

        let hyper = NSTextField(labelWithString: "⌃⇧⌘")
        hyper.textColor = .secondaryLabelColor
        hyper.font = .systemFont(ofSize: 15)
        let hold = checkbox("Hold Caps Lock for Hyper")
        buildGuide()
        let navigation = NSStackView(views: [
            row(checkbox("Navigate while holding Caps Lock"), NSView()), guide
        ])
        navigation.orientation = .vertical
        navigation.alignment = .width
        navigation.spacing = 0
        section("Caps Lock", [
            row(hold, NSView(), hyper),
            navigation,
            row(checkbox("Double-tap right Shift for Caps Lock"), NSView(), delay("Double-tap interval"))
        ])

        login.target = self
        login.action = #selector(changeLogin)
        approval.title = "Review Login Items…"
        approval.bezelStyle = .rounded
        approval.target = self
        approval.action = #selector(reviewLogin)
        append(separator())
        append(row(login, NSView(), approval, NSButton(title: "Quit Keylet", target: app, action: #selector(App.quit))))
        updateLayouts()
        update()
    }

    private func append(_ view: NSView) {
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalToConstant: width).isActive = true
    }

    private func row(_ views: NSView...) -> NSStackView {
        let line = NSStackView(views: views)
        line.alignment = .centerY
        line.spacing = 6
        line.heightAnchor.constraint(equalToConstant: 34).isActive = true
        return line
    }

    private func separator() -> NSBox {
        let rule = NSBox()
        rule.boxType = .separator
        return rule
    }

    private func section(_ title: String, _ rows: [NSView]) {
        let heading = NSTextField(labelWithString: title)
        heading.font = .systemFont(ofSize: 13, weight: .semibold)
        append(heading)
        stack.setCustomSpacing(6, after: heading)
        let box = NSBox()
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.cornerRadius = 9
        box.borderColor = .separatorColor
        box.fillColor = NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return .white.withAlphaComponent(dark ? 0.06 : 0.55)
        }
        box.contentViewMargins = .zero
        let group = NSStackView()
        group.orientation = .vertical
        group.alignment = .width
        group.spacing = 0
        group.edgeInsets = NSEdgeInsets(top: 3, left: 12, bottom: 3, right: 12)
        for (index, line) in rows.enumerated() {
            if index > 0 { group.addArrangedSubview(separator()) }
            group.addArrangedSubview(line)
        }
        box.contentView = group
        box.heightAnchor.constraint(equalToConstant: group.fittingSize.height + 2).isActive = true
        append(box)
        stack.setCustomSpacing(17, after: box)
    }

    private func buildGuide() {
        guide.alignment = .centerY
        guide.spacing = 0
        guide.heightAnchor.constraint(equalToConstant: 50).isActive = true
        let bindings = [("H","←"), ("J","↓"), ("K","↑"), ("L","→"), ("D","Shift"),
                        ("F","Option"), ("U","⌘↑"), ("O","⌘↓"), (";","⌘→")]
        for (index, binding) in bindings.enumerated() {
            if index == 4 || index == 6 {
                let rule = separator()
                rule.widthAnchor.constraint(equalToConstant: 1).isActive = true
                rule.heightAnchor.constraint(equalToConstant: 34).isActive = true
                guide.addArrangedSubview(rule)
            }
            let key = NSTextField(labelWithString: binding.0)
            key.font = .systemFont(ofSize: 12, weight: .semibold)
            let value = NSTextField(labelWithString: binding.1)
            value.font = .systemFont(ofSize: 12)
            value.textColor = .secondaryLabelColor
            let column = NSStackView(views: [key, value])
            column.orientation = .vertical
            column.alignment = .centerX
            column.spacing = 4
            column.widthAnchor.constraint(equalToConstant: index == 4 || index == 5 ? 66 : 40).isActive = true
            guide.addArrangedSubview(column)
        }
    }

    private func checkbox(_ title: String) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: self, action: #selector(changeSwitch))
        button.tag = checks.count
        checks.append(button)
        return button
    }

    private func delay(_ title: String) -> NSStackView {
        let field = NSTextField(string: "")
        field.tag = fields.count
        field.bezelStyle = .roundedBezel
        field.alignment = .right
        field.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        field.widthAnchor.constraint(equalToConstant: 66).isActive = true
        field.setAccessibilityLabel(title + " in milliseconds")
        field.toolTip = field.tag == 0 ? "100–800 ms, in steps of 25 ms" : "100–500 ms, in steps of 25 ms"
        field.target = self
        field.action = #selector(changeDelay)
        field.cell?.sendsActionOnEndEditing = true
        fields.append(field)
        let unit = NSStackView(views: [field, NSTextField(labelWithString: "ms")])
        unit.alignment = .centerY
        unit.spacing = 5
        return unit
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
        dot.contentTintColor = app.active ? .systemGreen : .secondaryLabelColor
        action.bezelColor = app.active ? nil : .controlAccentColor
        let needsAccess = !app.active && (!AXIsProcessTrusted() || !CGPreflightListenEventAccess())
        notice.stringValue = app.message.isEmpty
            ? "Allow Keylet in Accessibility and Input Monitoring before enabling shortcuts."
            : app.message
        notice.textColor = app.message.isEmpty ? .secondaryLabelColor : .systemRed
        notice.isHidden = !needsAccess && app.message.isEmpty
        permissions.isHidden = !needsAccess
        for button in checks { button.state = app.prefs[keyPath: switches[button.tag]] ? .on : .off }
        checks[2].isEnabled = app.prefs.hyper
        guide.alphaValue = app.prefs.hyper && app.prefs.navigation ? 1 : 0.45
        for field in fields {
            if field.currentEditor() == nil { field.integerValue = app.prefs[keyPath: delays[field.tag]] }
            field.isEnabled = field.tag == 0 || app.prefs.capsToggle
        }
        login.state = app.login == .enabled || app.login == .requiresApproval ? .on : .off
        approval.isHidden = app.login != .requiresApproval
        let size = NSSize(width: width + 44, height: ceil(stack.fittingSize.height) + 32)
        if let window {
            if bounds.size != size { window.setContentSize(size) }
        } else { setFrameSize(size) }
    }

    @objc private func changeLayout(_ sender: NSPopUpButton) {
        app.prefs[keyPath: sources[sender.tag]] = sender.selectedItem?.representedObject as? String ?? ""
    }

    @objc private func changeSwitch(_ sender: NSButton) {
        app.prefs[keyPath: switches[sender.tag]] = sender.state == .on
        update()
    }

    @objc private func changeDelay(_ sender: NSTextField) {
        let key = delays[sender.tag]
        let text = sender.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let input = Int(text) {
            let bounded = max(100, min(input, sender.tag == 0 ? 800 : 500))
            let value = ((bounded + 12) / 25) * 25
            if value != app.prefs[keyPath: key] { app.prefs[keyPath: key] = value }
        }
        sender.integerValue = app.prefs[keyPath: key]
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
