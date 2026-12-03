import Foundation

func runPetMotionSmokeTest() {
    var pen = TabletPenPose()
    precondition(!pen.active(at: 0))
    precondition(pen.point(device: 1, at: .zero, pressure: 0, time: 1) == .zero)
    precondition(pen.pressure == 0 && pen.active(at: 1.34) && !pen.active(at: 1.36))
    let delta = pen.point(device: 1, at: CGPoint(x: 20, y: 20), pressure: 0.75, time: 2)
    precondition(delta == CGPoint(x: 20, y: 20) && pen.pressure == 0.75 && abs(pen.angle + 23.4) < 0.001)
    precondition(pen.point(device: 2, at: CGPoint(x: 300, y: 80), pressure: 2, time: 3) == .zero)
    pen.leave(1)
    precondition(pen.pressure == 1 && pen.active(at: 3))
    pen.leave(2)
    precondition(!pen.active(at: 3))

    var letters = SleepLetters()
    func glyphs(_ now: Double, last: Double = 0, delay: Double? = 30) -> [(CGPoint, Int, Double)] {
        var result: [(CGPoint, Int, Double)] = []
        letters.draw(at: now, lastInput: last, delay: delay, anchor: CGPoint(x: 100, y: 50)) {
            result.append(($0, $1, $2))
        }
        return result
    }
    precondition(glyphs(30.69).isEmpty && glyphs(50, delay: nil).isEmpty)
    let start = glyphs(30.7), later = glyphs(31.4)
    precondition(start.map { $0.1 } == [2, 2, 3] && start[0].0 == CGPoint(x: 100, y: 40))
    precondition(later[0].0.x > start[0].0.x && later[0].0.y < start[0].0.y && later[0].2 > 0)
    let expected = glyphs(32.21)
    letters.recordActivity(at: 32, lastInput: 0, delay: 30)
    letters.recordActivity(at: 32.1, lastInput: 32, delay: 30)
    let fading = glyphs(32.21, last: 32.1)
    precondition(fading.count == 3 && abs(fading[0].2 - expected[0].2 / 2) < 0.0001)
    precondition(glyphs(32.43, last: 32.1).isEmpty)
}
