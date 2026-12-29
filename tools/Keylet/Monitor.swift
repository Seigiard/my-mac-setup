import AppKit
import Carbon
import os.signpost

final class Monitor {
    private var port: CFMachPort?
    private var keyboard = Keyboard()
    private let devices = Devices()
    private let timing = OSLog(subsystem: "dev.seigiard.Keylet", category: .pointsOfInterest)
    private var appliedSwap: Bool?
    var preferences = Preferences() {
        didSet {
            if oldValue.hyper != preferences.hyper || oldValue.navigation != preferences.navigation {
                resetKeys()
            }
        }
    }

    var layouts: [Layout] = []
    var failed: (String) -> Void = { _ in }

    func resetKeys() { keyboard = Keyboard() }

    func start() throws {
        guard port == nil else { return }
        guard AXIsProcessTrusted() else {
            throw Failure("Allow Keylet in Accessibility, then try again.")
        }
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, context in
                let monitor = Unmanaged<Monitor>.fromOpaque(context!).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    monitor.resetKeys()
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

    func refresh(layoutOnly: Bool = false) throws {
        guard port != nil else { return }
        let layout = preferences.swap ? Layout.current : ""
        let swap = preferences.swap && layout == Preferences.cyrillic
        if layoutOnly && appliedSwap == swap { return }
        try devices.update(preferences, layout: layout)
        appliedSwap = swap
    }

    func stop() throws {
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        port = nil
        appliedSwap = nil
        resetKeys()
        try devices.restore()
    }

    private func handle(_ event: CGEvent) -> Bool {
        do {
            switch keyboard.process(event, preferences) {
            case .consume: return true
            case .pass: break
            case .select(let id):
                let span = OSSignpostID(log: timing)
                os_signpost(.begin, log: timing, name: "Select layout", signpostID: span)
                defer { os_signpost(.end, log: timing, name: "Select layout", signpostID: span) }
                guard let target = layouts.first(where: { $0.id == id }),
                      TISSelectInputSource(target.source) == noErr else {
                    throw Failure("Layout unavailable. Choose another keyboard layout.")
                }
                try refresh(layoutOnly: true)
            case .toggleCaps:
                try devices.toggleCaps()
            }
        } catch {
            DispatchQueue.main.async { self.failed(error.localizedDescription) }
        }
        return false
    }
}
