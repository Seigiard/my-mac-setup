import Carbon
import CoreGraphics

struct Preferences: Codable {
    static let english = "org.sil.ukelele.keyboardlayout.seigiardlayout.english-seigiardtypography"
    static let cyrillic = "org.sil.ukelele.keyboardlayout.seigiardlayout.cyrillic-seigiardtypography"
    var left = english
    var right = cyrillic
    var space = english
    var tap = 300
    var doubleTap = 150
    var hyper = true
    var navigation = true
    var capsToggle = true
    var swap = true
}

struct Keyboard {
    private var command: (code: Int, time: UInt64)?
    private var shift: UInt64?
    private var layer = false
    private var held = Set<Int>()
    private var arrows = [Int: (Int, CGEventFlags)]()
    private static let routes: [Int: (Int, CGEventFlags)] = [
        kVK_ANSI_H: (kVK_LeftArrow, []), kVK_ANSI_J: (kVK_DownArrow, []),
        kVK_ANSI_K: (kVK_UpArrow, []), kVK_ANSI_L: (kVK_RightArrow, []),
        kVK_ANSI_Semicolon: (kVK_RightArrow, .maskCommand),
        kVK_ANSI_U: (kVK_UpArrow, .maskCommand), kVK_ANSI_O: (kVK_DownArrow, .maskCommand)
    ]

    enum Action: Equatable {
        case pass, consume, select(String), toggleCaps
    }

    mutating func process(_ event: CGEvent, _ prefs: Preferences) -> Action {
        if !prefs.hyper && layer { self = Keyboard() }
        let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let now = event.timestamp
        let flags = event.flags
        let down = event.type == .keyDown
        let modifiers: CGEventFlags = [.maskCommand, .maskAlternate, .maskShift, .maskControl, .maskSecondaryFn]
        if event.type == .flagsChanged {
            let previous = command
            command = nil
            if code == kVK_RightShift && prefs.capsToggle {
                if flags.rawValue & UInt64(NX_DEVICERSHIFTKEYMASK) != 0 {
                    if let first = shift, now &- first <= UInt64(prefs.doubleTap) * 1_000_000 {
                        shift = nil
                        return .toggleCaps
                    }
                    shift = now
                }
                return .pass
            }
            shift = nil
            if !layer && (code == kVK_Command || code == kVK_RightCommand) {
                if flags.intersection(modifiers) == .maskCommand {
                    command = (code, now)
                } else if flags.intersection(modifiers).isEmpty, previous?.code == code,
                          let start = previous?.time, now &- start <= UInt64(prefs.tap) * 1_000_000 {
                    let id = code == kVK_Command ? prefs.left : prefs.right
                    if !id.isEmpty { return .select(id) }
                }
            }
            return .pass
        }

        command = nil
        shift = nil
        guard down || event.type == .keyUp else { return .pass }
        if prefs.hyper && code == kVK_F18 {
            layer = down
            return .consume
        }
        let fresh = down && event.getIntegerValueField(.keyboardEventAutorepeat) == 0
        if fresh {
            held.remove(code)
            arrows.removeValue(forKey: code)
        }
        if held.contains(code) {
            if !down { held.remove(code) }
            return .consume
        }
        if layer && prefs.navigation && fresh {
            if code == kVK_ANSI_D || code == kVK_ANSI_F {
                held.insert(code)
                return .consume
            }
            arrows[code] = Self.routes[code]
        }
        let route = arrows[code]
        if let (arrow, extra) = route {
            event.setIntegerValueField(.keyboardEventKeycode, value: Int64(arrow))
            event.flags.formUnion([extra, .maskNumericPad, .maskSecondaryFn])
            if !down { arrows.removeValue(forKey: code) }
        } else if layer && held.isEmpty {
            event.flags.formUnion([.maskControl, .maskShift, .maskCommand])
        } else if !layer && fresh && code == kVK_Space && flags.intersection(modifiers) == .maskCommand &&
                    !prefs.space.isEmpty {
            return .select(prefs.space)
        }
        if layer || route != nil {
            if held.contains(kVK_ANSI_D) { event.flags.insert(.maskShift) }
            if held.contains(kVK_ANSI_F) { event.flags.insert(.maskAlternate) }
        }
        return .pass
    }
}
