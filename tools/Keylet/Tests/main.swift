import Carbon
import CoreGraphics

struct Stroke: Equatable {
    let code: Int
    let flags: CGEventFlags
    let action: Keyboard.Action

    init(_ code: Int, _ flags: CGEventFlags = [], _ action: Keyboard.Action = .pass) {
        self.code = code
        self.flags = flags
        self.action = action
    }
}

var keys = Keyboard()
var settings = Preferences()
@discardableResult
func send(_ code: Int, _ type: CGEventType, _ flags: CGEventFlags = [], at ms: UInt64 = 0) -> Stroke {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: type == .keyDown)!
    event.type = type
    event.timestamp = ms * 1_000_000
    event.flags = flags
    let action = keys.process(event, settings)
    return Stroke(Int(event.getIntegerValueField(.keyboardEventKeycode)), event.flags, action)
}

func expect<T: Equatable>(_ result: T, _ expected: T, line: Int = #line) {
    if result != expected {
        print("Line \(line): expected \(expected), got \(result)")
        exit(1)
    }
}

// #given
settings.left = "A"
settings.right = "B"
// #when
send(kVK_Command, .flagsChanged, .maskCommand)
let left = send(kVK_Command, .flagsChanged, at: 299)
send(kVK_RightCommand, .flagsChanged, .maskCommand)
let right = send(kVK_RightCommand, .flagsChanged, at: 100)
send(kVK_Command, .flagsChanged, .maskCommand)
let long = send(kVK_Command, .flagsChanged, at: 301)
// #then
expect([left.action, right.action, long.action], [.select("A"), .select("B"), .pass])

// #given
send(kVK_Command, .flagsChanged, .maskCommand)
// #when
let copy = send(kVK_ANSI_C, .keyDown, .maskCommand)
let release = send(kVK_Command, .flagsChanged, at: 50)
// #then
expect([copy, release], [Stroke(kVK_ANSI_C, .maskCommand), Stroke(kVK_Command)])

// #given
settings.space = "A"
send(kVK_RightCommand, .flagsChanged, .maskCommand)
// #when
let search = send(kVK_Space, .keyDown, .maskCommand)
let end = send(kVK_RightCommand, .flagsChanged, at: 80)
// #then
expect([search, end], [Stroke(kVK_Space, .maskCommand, .select("A")), Stroke(kVK_RightCommand)])

// #given
let shift: CGEventFlags = [.maskShift, CGEventFlags(rawValue: UInt64(NX_DEVICERSHIFTKEYMASK))]
// #when
send(kVK_RightShift, .flagsChanged, shift)
send(kVK_RightShift, .flagsChanged, at: 30)
let second = send(kVK_RightShift, .flagsChanged, shift, at: 140)
// #then
expect(second.action, .toggleCaps)

// #given
let arrowFlags: CGEventFlags = [.maskNumericPad, .maskSecondaryFn]
send(kVK_F18, .keyDown)
send(kVK_ANSI_D, .keyDown)
send(kVK_ANSI_F, .keyDown)
// #when
let selection = send(kVK_ANSI_H, .keyDown)
send(kVK_F18, .keyUp)
let up = send(kVK_ANSI_H, .keyUp)
// #then
expect([selection, up], Array(repeating: Stroke(kVK_LeftArrow, [arrowFlags, .maskShift, .maskAlternate]), count: 2))

// #given
keys = Keyboard()
send(kVK_F18, .keyDown)
// #when
let window = send(kVK_LeftArrow, .keyDown, arrowFlags)
let bottom = send(kVK_ANSI_O, .keyDown)
// #then
expect([window, bottom], [Stroke(kVK_LeftArrow, [arrowFlags, .maskControl, .maskCommand, .maskShift]),
                          Stroke(kVK_DownArrow, [arrowFlags, .maskCommand])])
// #given
keys = Keyboard()
let leftKey: CGEventFlags = [.maskCommand, CGEventFlags(rawValue: UInt64(NX_DEVICELCMDKEYMASK))]
let rightKey: CGEventFlags = [.maskCommand, CGEventFlags(rawValue: UInt64(NX_DEVICERCMDKEYMASK))]
// #when
send(kVK_Command, .flagsChanged, leftKey)
send(kVK_RightCommand, .flagsChanged, [leftKey, rightKey], at: 20)
let firstRelease = send(kVK_Command, .flagsChanged, rightKey, at: 40)
let lastRelease = send(kVK_RightCommand, .flagsChanged, at: 60)
// #then
expect([firstRelease.action, lastRelease.action], [.pass, .pass])

// #given
keys = Keyboard()
send(kVK_F18, .keyDown)
send(kVK_ANSI_H, .keyDown)
send(kVK_ANSI_D, .keyDown)
send(kVK_F18, .keyUp)
// #when
let freshH = send(kVK_ANSI_H, .keyDown)
let freshD = send(kVK_ANSI_D, .keyDown)
// #then
expect([freshH, freshD], [Stroke(kVK_ANSI_H), Stroke(kVK_ANSI_D)])

// #given
keys = Keyboard()
send(kVK_F18, .keyDown)
// #when
settings.hyper = false
let plainA = send(kVK_ANSI_A, .keyDown)
// #then
expect(plainA, Stroke(kVK_ANSI_A))

func checkRestoration() throws {
    // #given
    let suite = "KeyletTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let original: Devices.Map = [["HIDKeyboardModifierMappingSrc": 0x700000004,
                                  "HIDKeyboardModifierMappingDst": 0x700000005]]
    var current = original
    let device = Devices.Device(id: 1, read: { current }, write: { current = $0; return true })
    var available = true
    let devices = Devices(defaults: defaults) { available ? [device] : nil }
    try devices.update(Preferences(), layout: Preferences.english)
    expect(current, original + [["HIDKeyboardModifierMappingSrc": 0x700000039,
                                 "HIDKeyboardModifierMappingDst": 0x70000006d]])
    // #when
    available = false
    do {
        try devices.update(Preferences(), layout: Preferences.english)
        fatalError("A failed keyboard scan must not look like a successful update")
    } catch is Failure {}
    let restarted = Devices(defaults: defaults) {
        defer { available = true }
        return available ? [device] : nil
    }
    try restarted.restore()
    // #then
    expect(current, original)
}
try checkRestoration()
print("Keyboard scenarios passed")
