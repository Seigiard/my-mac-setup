func requests(_ angles: [Int], asleep: Bool = true, mirrored: Bool = true) -> [Int] {
    var trigger = WakeTrigger()
    trigger.setScreensAsleep(asleep, mirrored: mirrored)
    return angles.filter { trigger.shouldWake(angle: $0) }
}

// #given
let closing = [93, 70, 69, 68, 0]
// #when
let events = [
    requests(closing),
    requests(closing, asleep: false),
    requests(closing, mirrored: false),
    requests([0, 30, 65, 93]),
    requests([90, 0]),
    requests([72, 69]),
    requests([90, 69, 71, 68, 81, 60]),
    requests([53, 1]),
    requests([53, 52, 50, 48, 30, 1, 0]),
    requests([53, 54, 52, 53, 54, 55]),
    requests([53, 0]),
    requests([53, 48, 52, 47, 81, 65]),
]
// #then
print(events)

// #when
let keepAwake = [
    shouldKeepDisplaysAwake(angle: 7, lidClosed: false, mirrored: true),
    shouldKeepDisplaysAwake(angle: 29, lidClosed: false, mirrored: true),
    shouldKeepDisplaysAwake(angle: 30, lidClosed: false, mirrored: true),
    shouldKeepDisplaysAwake(angle: 7, lidClosed: false, mirrored: false),
    shouldKeepDisplaysAwake(angle: 0, lidClosed: true, mirrored: true),
    shouldKeepDisplaysAwake(angle: nil, lidClosed: false, mirrored: true),
]
// #then
print(keepAwake)
