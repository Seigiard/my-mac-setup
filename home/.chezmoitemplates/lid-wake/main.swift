import AppKit
import IOKit.hid
import IOKit.pwr_mgt
import OSLog

let log = Logger(subsystem: "com.andrew.lid-wake", category: "display")

struct LidSensor {
    let device: IOHIDDevice

    init?() {
        let manager = IOHIDManagerCreate(nil, 0)
        IOHIDManagerSetDeviceMatching(manager, [
            "PrimaryUsagePage": 32, "PrimaryUsage": 138, "Product": "las",
        ] as CFDictionary)
        guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>,
              let device = devices.first, IOHIDDeviceOpen(device, 0) == kIOReturnSuccess
        else { return nil }
        self.device = device
    }

    func angle() -> Int? {
        // Report 1 carries whole degrees in two little-endian bytes after the report ID.
        var bytes = [UInt8](repeating: 0, count: 3)
        var size = bytes.count
        guard IOHIDDeviceGetReport(device, kIOHIDReportTypeInput, 1, &bytes, &size) == kIOReturnSuccess,
              size == 3, bytes[0] == 1 else { return nil }
        let degrees = Int(bytes[1]) | (Int(bytes[2]) << 8)
        return degrees <= 360 ? degrees : nil
    }
}

func mirroredDisplay() -> CGDirectDisplayID? {
    // NSScreen lists only the primary display of a hardware mirror set.
    var ids = [CGDirectDisplayID](repeating: 0, count: 32)
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(32, &ids, &count) == .success else { return nil }
    let displays = ids.prefix(Int(count))
    guard let panel = displays.first(where: { CGDisplayIsBuiltin($0) != 0 }) else { return nil }
    return displays.first { display in
        guard CGDisplayIsBuiltin(display) == 0 else { return false }
        if CGDisplayMirrorsDisplay(display) == panel { return true }
        // During sleep both displays can report a null primary. With only two
        // online displays, hardware mirror membership identifies the pair.
        return count == 2 && CGDisplayIsInHWMirrorSet(panel) != 0
            && CGDisplayIsInHWMirrorSet(display) != 0
    }
}

func lidClosed() -> Bool {
    let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
    guard root != 0 else { return false }
    defer { IOObjectRelease(root) }
    let state = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, nil, 0)
    return state?.takeRetainedValue() as? Bool ?? false
}

final class LowLidGuard {
    let sensor: LidSensor
    private var assertion: IOPMAssertionID?
    private var timer: DispatchSourceTimer?

    init(sensor: LidSensor) {
        self.sensor = sensor
    }

    func start() {
        let poller = DispatchSource.makeTimerSource(queue: .main)
        poller.schedule(deadline: .now(), repeating: .seconds(1))
        poller.setEventHandler { [weak self] in self?.check() }
        timer = poller
        poller.activate()
    }

    private func check() {
        let angle = sensor.angle()
        let keep = shouldKeepDisplaysAwake(
            angle: angle, lidClosed: lidClosed(), mirrored: mirroredDisplay() != nil)
        if keep, assertion == nil {
            var id = IOPMAssertionID(0)
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "lid-wake: lid is nearly closed over a mirrored display" as CFString, &id)
            guard result == kIOReturnSuccess else {
                log.error("Display sleep assertion failed code=\(result)")
                return
            }
            assertion = id
            log.notice("Keeping displays awake angle=\(angle ?? -1)")
        } else if !keep, let id = assertion {
            IOPMAssertionRelease(id)
            assertion = nil
            log.notice("Display sleep allowed angle=\(angle ?? -1)")
        }
    }
}

func describe(_ id: CGDirectDisplayID?) -> String {
    guard let id else { return "mirror=none" }
    return "mirror=\(id) vendor=\(CGDisplayVendorNumber(id)) model=\(CGDisplayModelNumber(id))"
}

func wakeDisplay() {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
    task.arguments = ["-u", "-t", "5"]
    task.terminationHandler = { process in
        log.notice("caffeinate exit=\(process.terminationStatus)")
    }
    do {
        try task.run()
        log.notice("caffeinate started pid=\(task.processIdentifier)")
    } catch {
        log.error("caffeinate failed: \(error.localizedDescription, privacy: .public)")
    }
}

final class Monitor {
    let sensor: LidSensor
    private var timer: DispatchSourceTimer?
    private var lastSample: DispatchTime?
    private var trigger = WakeTrigger()
    private var lastAngle: Int?
    private var failures = 0

    init(sensor: LidSensor) {
        self.sensor = sensor
    }

    func stop(_ event: String) {
        timer?.cancel()
        lastSample = nil
        timer = nil
        trigger.setScreensAsleep(false, mirrored: false)
        log.notice("\(event, privacy: .public) lastAngle=\(self.lastAngle ?? -1)")
        lastAngle = nil
    }

    func start() {
        guard timer == nil else { return }
        let display = mirroredDisplay()
        log.notice("screens asleep \(describe(display), privacy: .public)")
        trigger.setScreensAsleep(true, mirrored: display != nil)
        guard trigger.monitoring else { return }
        failures = 0
        let sampler = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        sampler.schedule(deadline: .now(), repeating: .milliseconds(50))
        sampler.setEventHandler { [weak self] in self?.sample() }
        timer = sampler
        sampler.activate()
    }

    private func sample() {
        guard let angle = sensor.angle() else {
            failures += 1
            if failures == 1 { log.error("Angle read failed") }
            if failures == 20 { exit(1) }
            return
        }
        failures = 0
        let now = DispatchTime.now()
        let gap = lastSample.map { (now.uptimeNanoseconds - $0.uptimeNanoseconds) / 1_000_000 } ?? 0
        lastSample = now
        let prior = lastAngle ?? -1
        if lastAngle == nil { log.notice("Monitoring from angle=\(angle)") }
        if angle <= 5, prior > 5 {
            log.notice("Lid nearly closed angle=\(angle) previous=\(prior) gapMs=\(gap)")
        }
        lastAngle = angle
        guard trigger.shouldWake(angle: angle) else { return }
        // Recheck the topology at the crossing in case the cable was removed during sleep.
        guard let display = mirroredDisplay() else {
            stop("Mirror disconnected")
            return
        }
        log.notice("Closing angle=\(angle) previous=\(prior) gapMs=\(gap) \(describe(display), privacy: .public)")
        wakeDisplay()
    }
}

guard let sensor = LidSensor() else {
    log.error("Lid angle sensor unavailable")
    exit(1)
}
let display = mirroredDisplay()
let asleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
let angle = sensor.angle()
let state = "\(describe(display)) asleep=\(asleep) angle=\(angle ?? -1)"
if CommandLine.arguments.contains("--status") {
    print(state)
    exit(angle == nil ? 1 : 0)
}
log.notice("Started \(state, privacy: .public)")

// A bare RunLoop misses NSWorkspace screen sleep and wake events on macOS 27.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let monitor = Monitor(sensor: sensor)
let center = NSWorkspace.shared.notificationCenter
center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { _ in
    monitor.start()
}
center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in
    monitor.stop("Screens awake")
}
center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
    monitor.stop("System sleeping")
}
if asleep { monitor.start() }
let lowLidGuard = LowLidGuard(sensor: sensor)
lowLidGuard.start()
app.run()
