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
]
// #then
print(events)
