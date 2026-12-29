import Carbon
import IOKit.hid
import IOKit.hidsystem

struct Layout: Identifiable {
    let source: TISInputSource
    let id: String
    let name: String

    static func property(_ source: TISInputSource, _ key: CFString) -> String {
        guard let value = TISGetInputSourceProperty(source, key) else { return "" }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
    }

    static var current: String {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return "" }
        return property(source, kTISPropertyInputSourceID)
    }

    static func available() -> [Layout] {
        let filter: [String: Any] = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as Any,
            kTISPropertyInputSourceIsSelectCapable as String: true,
            kTISPropertyInputSourceIsEnabled as String: true
        ]
        let sources = TISCreateInputSourceList(filter as CFDictionary, false).takeRetainedValue()
        return (sources as? [TISInputSource] ?? []).map {
            Layout(source: $0, id: property($0, kTISPropertyInputSourceID),
                   name: property($0, kTISPropertyLocalizedName))
        }
    }
}

final class Devices {
    private let client = IOHIDEventSystemClientCreateSimpleClient(nil)
    private let key = "UserKeyMapping" as CFString
    private typealias Map = [[String: UInt64]]
    private let src = "HIDKeyboardModifierMappingSrc"
    private let dst = "HIDKeyboardModifierMappingDst"
    private let caps: UInt64 = 0x700000039
    private let f18: UInt64 = 0x70000006d
    private let grave: UInt64 = 0x700000035
    private let iso: UInt64 = 0x700000064
    private struct Snapshot: Codable, Equatable {
        let original: Map
        let applied: Map
    }

    // A force quit leaves mappings on the keyboard until it disconnects.
    private var saved = UserDefaults.standard.data(forKey: "keyboards")
        .flatMap { try? JSONDecoder().decode([UInt64: Snapshot].self, from: $0) } ?? [:]

    private func remember(_ value: Snapshot?, for id: UInt64) {
        guard saved[id] != value else { return }
        saved[id] = value
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: "keyboards")
    }

    private var keyboards: [IOHIDServiceClient] {
        let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []
        return services.filter { IOHIDServiceClientConformsTo($0, 1, 6) != 0 }
    }

    func inspect() throws -> Int {
        let services = keyboards
        for service in services { _ = try mapping(service) }
        return services.count
    }

    private func mapping(_ service: IOHIDServiceClient) throws -> Map {
        guard let raw = IOHIDServiceClientCopyProperty(service, key) else { return [] }
        guard let value = raw as? Map else { throw Failure("Unknown keyboard mapping format.") }
        return value
    }

    func update(_ prefs: Preferences?, layout: String) throws {
        var failure: Error?
        var connected = Set<UInt64>()
        for service in keyboards {
            guard let id = IOHIDServiceClientGetRegistryID(service) as? UInt64 else { continue }
            connected.insert(id)
            do {
                try configure(service, id: id, prefs: prefs, layout: layout)
            } catch { failure = error }
        }
        for id in saved.keys where !connected.contains(id) { remember(nil, for: id) }
        if let failure { throw failure }
    }

    private func configure(_ service: IOHIDServiceClient, id: UInt64, prefs: Preferences?, layout: String) throws {
        func property(_ name: String) -> Int? {
            IOHIDServiceClientCopyProperty(service, name as CFString) as? Int
        }
        if property("VendorID") == 1452 && property("ProductID") == 34304 { return }
        let current = try mapping(service)
        if let previous = saved[id], current == previous.original {
            remember(nil, for: id)
        } else if let previous = saved[id], current != previous.applied {
            remember(nil, for: id)
            if prefs != nil { throw Failure("Another app changed the keyboard mapping. Pause it and retry.") }
            return
        }
        let original = saved[id]?.original ?? current
        var target = original
        if let prefs {
            if prefs.hyper {
                guard !target.contains(where: { $0[src] == caps || $0[dst] == f18 }) else {
                    throw Failure("Caps Lock or F18 is already remapped. Disable Hyper or remove the conflict.")
                }
                target.append([src: caps, dst: f18])
            }
            if prefs.swap {
                target.removeAll { ($0[src] == grave && $0[dst] == iso) || ($0[src] == iso && $0[dst] == grave) }
                if layout == Preferences.cyrillic {
                    guard !target.contains(where: { $0[src] == grave || $0[src] == iso }) else {
                        throw Failure("The ISO keys already have a mapping.")
                    }
                    target += [[src: grave, dst: iso], [src: iso, dst: grave]]
                }
            }
        }
        if target != current {
            guard IOHIDServiceClientSetProperty(service, key, target as CFArray) else {
                throw Failure("macOS denied keyboard mapping. Check Input Monitoring and Accessibility.")
            }
        }
        remember(prefs == nil ? nil : Snapshot(original: original, applied: target), for: id)
    }

    func toggleCaps() throws {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != 0 else { throw Failure("Keyboard service unavailable.") }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connection) == KERN_SUCCESS
        else { throw Failure("Cannot access Caps Lock.") }
        defer { IOServiceClose(connection) }
        var enabled = false
        guard IOHIDGetModifierLockState(connection, Int32(kIOHIDCapsLockState), &enabled) == KERN_SUCCESS,
              IOHIDSetModifierLockState(connection, Int32(kIOHIDCapsLockState), !enabled) == KERN_SUCCESS
        else { throw Failure("Cannot toggle Caps Lock.") }
    }
}

struct Failure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
