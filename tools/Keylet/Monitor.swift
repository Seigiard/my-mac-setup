import AppKit
import Carbon

final class Monitor {
    private var port: CFMachPort?
    private var keyboard = Keyboard()
    private let devices = Devices()
    var preferences = Preferences()
    var layouts = Layout.available()
    var failed: (String) -> Void = { _ in }

    func start() throws {
        guard AXIsProcessTrusted() else {
            throw Failure("Allow Keylet in Accessibility, then try again.")
        }
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, context in
                let monitor = Unmanaged<Monitor>.fromOpaque(context!).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    monitor.keyboard = Keyboard()
                    if let port = monitor.port { CGEvent.tapEnable(tap: port, enable: true) }
                } else if monitor.handle(event) { return nil }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
                throw Failure("Cannot monitor keys. Check Accessibility and Input Monitoring, then reopen Keylet.")
            }
        port = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        try refresh()
    }

    func refresh() throws {
        guard port != nil else { return }
        try devices.update(preferences, layout: Layout.current)
    }

    func stop() throws {
        if let port { CFMachPortInvalidate(port) }
        port = nil
        keyboard = Keyboard()
        try devices.update(nil, layout: "")
    }

    private func handle(_ event: CGEvent) -> Bool {
        do {
            switch keyboard.process(event, preferences) {
            case .consume: return true
            case .pass: break
            case .select(let id):
                guard let target = layouts.first(where: { $0.id == id }),
                      TISSelectInputSource(target.source) == noErr else {
                    throw Failure("Layout unavailable. Choose another keyboard layout.")
                }
                try refresh()
            case .toggleCaps:
                try devices.toggleCaps()
            }
        } catch {
            DispatchQueue.main.async { self.failed(error.localizedDescription) }
        }
        return false
    }
}
