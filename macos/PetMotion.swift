import Foundation

struct TabletPenPose {
    private(set) var device: Int64?
    private var position = CGPoint.zero
    private var updated = -Double.infinity
    private(set) var pressure = 0.0
    private(set) var angle = -25.0

    mutating func point(device id: Int64, at point: CGPoint, pressure raw: Double, time: TimeInterval) -> CGPoint {
        let delta = device == id ? CGPoint(x: point.x - position.x, y: point.y - position.y) : .zero
        position = point
        device = id
        updated = time
        pressure = raw.isFinite ? max(0, min(1, raw)) : 0
        if abs(delta.x) + abs(delta.y) > 0.01 {
            angle = max(-42, min(12, -25 + delta.x * 0.08))
        }
        return delta
    }

    mutating func leave(_ id: Int64) {
        if device == id { self = TabletPenPose() }
    }

    func active(at time: TimeInterval) -> Bool { device != nil && time - updated <= 0.350 }
}

struct SleepLetters {
    private var wakeStart = -Double.infinity
    private var previousCycle = 0.0
    static let fadeTime = 0.420

    mutating func recordActivity(at now: TimeInterval, lastInput: TimeInterval, delay: TimeInterval?) {
        guard let delay else { return }
        let start = lastInput + delay + 0.700
        if now >= start { wakeStart = now; previousCycle = start }
    }

    func fading(at now: TimeInterval) -> Bool { now - wakeStart < Self.fadeTime }

    func draw(at now: TimeInterval, lastInput: TimeInterval, delay: TimeInterval?,
              anchor: CGPoint, letter: (CGPoint, Int, Double) -> Void) {
        guard let delay else { return }
        var start = lastInput + delay + 0.700, opacity = 1.0
        if now < start {
            guard fading(at: now) else { return }
            start = previousCycle
            let t = (now - wakeStart) / Self.fadeTime
            opacity -= t * t * (3 - 2 * t)
        }
        for i in 0..<3 {
            let phase = ((now - start) / 2.8 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let cell = i == 2 ? 3 : 2
            let point = CGPoint(x: (anchor.x + phase * 20).rounded(),
                                y: (anchor.y - phase * 18 - Double(cell * 5)).rounded())
            letter(point, cell, sin(phase * .pi) * 0.86 * opacity)
        }
    }
}
