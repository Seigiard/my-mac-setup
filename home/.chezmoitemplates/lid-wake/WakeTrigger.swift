struct WakeTrigger {
    private var widestAngle = 0
    private var waitingForReopen = false
    private(set) var monitoring = false

    mutating func setScreensAsleep(_ asleep: Bool, mirrored: Bool) {
        monitoring = asleep && mirrored
        widestAngle = 0
        waitingForReopen = false
    }

    mutating func shouldWake(angle: Int) -> Bool {
        guard monitoring, (1...360).contains(angle) else {
            widestAngle = 0
            return false
        }
        if waitingForReopen {
            guard angle >= 80 else { return false }
            waitingForReopen = false
        }

        widestAngle = max(widestAngle, angle)
        // Sleep can start below 70°. Allow a small margin for sensor jitter.
        guard angle < 70, widestAngle >= 70 || widestAngle - angle >= 5 else { return false }
        waitingForReopen = true
        widestAngle = 0
        return true
    }
}
