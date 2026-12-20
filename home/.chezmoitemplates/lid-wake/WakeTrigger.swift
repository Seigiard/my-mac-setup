struct WakeTrigger {
    private var armed = false
    private var armAt = 70
    private(set) var monitoring = false

    mutating func setScreensAsleep(_ asleep: Bool, mirrored: Bool) {
        monitoring = asleep && mirrored
        armAt = 70
        armed = false
    }

    mutating func shouldWake(angle: Int) -> Bool {
        guard monitoring, (1...360).contains(angle) else {
            armed = false
            return false
        }
        // Require a wider opening to rearm so jitter at 70° cannot repeat a wake.
        if angle >= armAt { armed = true }
        guard armed, angle < 70 else { return false }
        armed = false
        armAt = 80
        return true
    }
}
