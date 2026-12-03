import AppKit

final class PetView: NSView {
    private static let californianAccent = NSColor(calibratedRed: 215/255, green: 167/255, blue: 151/255, alpha: 1)
    static let deskSkins: [(id: String, name: String, mouseGlow: NSColor)] = [
        ("meadow", "牧草奶酪", NSColor(srgbRed: 241/255, green: 180/255, blue: 151/255, alpha: 1)),
        ("peach", "蜜桃奶盖", NSColor(srgbRed: 244/255, green: 140/255, blue: 164/255, alpha: 1)),
        ("mocha", "可可黑金", NSColor(srgbRed: 224/255, green: 166/255, blue: 75/255, alpha: 1)),
        ("californian", "白加州", californianAccent),
    ]
    private static let settleTime: TimeInterval = 0.285
    private static let bubbleTime: TimeInterval = 0.395
    private static let bubbleFontSize: CGFloat = 16
    private static let minimumBubbleFontSize: CGFloat = 11
    static let idleDelay: TimeInterval = 30
    struct DozeFrame {
        let duration: TimeInterval
        let eyes, mouth, nod: Int
    }
    private static let dozeFrames: [DozeFrame] = {
        guard let url = Bundle.main.url(forResource: "doze", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { fatalError("缺少 doze.txt") }
        return text.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("#") }.map { line in
            let values = line.split(separator: " ").compactMap { Int($0) }
            precondition(values.count == 4 && values[0] > 0, "无效的瞌睡帧")
            return DozeFrame(duration: Double(values[0]) / 1000, eyes: values[1], mouth: values[2], nod: values[3])
        }
    }()
    static func dozePose(idle: TimeInterval, delay: TimeInterval = idleDelay) -> (frame: DozeFrame, remaining: TimeInterval)? {
        guard idle >= delay else { return nil }
        let cycle = dozeFrames.reduce(0) { $0 + $1.duration }
        var phase = (idle - delay).truncatingRemainder(dividingBy: cycle)
        for frame in dozeFrames {
            if phase < frame.duration { return (frame, frame.duration - phase) }
            phase -= frame.duration
        }
        return (dozeFrames[0], dozeFrames[0].duration)
    }
    var onOpenSettings: (() -> Void)?
    var onPetHead: (() -> Void)?
    var actionTodoID: UUID?
    var onCompleteTodo: ((UUID) -> Void)?
    private var pressedTodo: UUID?
    var onPoseChanged: (() -> Void)?
    var deskSkinID = "meadow" { didSet { if deskSkinID != oldValue { needsDisplay = true } } }
    var signText = "" {
        didSet {
            guard signText != oldValue else { return }
            sign = signText.isEmpty ? nil : NoticeSign(signText)
            needsDisplay = true
        }
    }
    private var sign: NoticeSign?
    var sceneWidth: CGFloat { max(400, (sign?.plate.maxX ?? 0) + 10) }
    func windowSize(forPetSize size: NSSize) -> NSSize {
        NSSize(width: size.width * (sceneWidth / 400), height: size.height)
    }
    var accessories: PetAccessories = [] { didSet { if oldValue != accessories { needsDisplay = true } } }
    var sleepDelay: TimeInterval? = 30 {
        didSet {
            guard oldValue != sleepDelay else { return }
            blinkTimer?.invalidate()
            blinkTimer = nil
            doze = nil
            lastInput = ProcessInfo.processInfo.systemUptime
            letters = SleepLetters()
            scheduleBlink()
            needsDisplay = true
        }
    }
    private var celebrationStarted: TimeInterval = -.infinity
    private var celebrationText = ""
    private var celebrationBounces = true
    func celebrate(_ message: String = "♥") {
        let now = ProcessInfo.processInfo.systemUptime
        celebrationText = message
        celebrationBounces = true
        celebrationStarted = now
        noteInput(now, twitch: true)
        wake(now)
    }
    func showInteractionFailure() {
        let now = ProcessInfo.processInfo.systemUptime
        celebrationText = "发送失败，请稍后重试"
        celebrationBounces = false
        celebrationStarted = now
        wake(now)
    }
    override func mouseDown(with event: NSEvent) {
        pressedTodo = nil
        if let id = actionTodoID, !event.modifierFlags.contains(.option), hitsSign(event) {
            if event.clickCount == 1 { pressedTodo = id }
            return
        }
        if event.clickCount == 2, let onPetHead = onPetHead {
            let point = convert(event.locationInWindow, from: nil)
            let scale = min(bounds.width / sceneWidth, bounds.height / 308)
            let p = CGPoint(x: (point.x - (bounds.width - sceneWidth * scale) / 2) / scale - 9,
                            y: (point.y - (bounds.height - 308 * scale) / 2) / scale)
            if currentPose(ProcessInfo.processInfo.systemUptime).body.contains(p) { onPetHead(); return }
        }
        super.mouseDown(with: event)
    }

    override func rightMouseDown(with event: NSEvent) {
        onOpenSettings?()
    }

    private func hitsSign(_ event: NSEvent) -> Bool {
        let scale = min(bounds.width / sceneWidth, bounds.height / 308)
        guard let sign, scale > 0 else { return false }
        let point = convert(event.locationInWindow, from: nil)
        return sign.plate.contains(CGPoint(x: (point.x - (bounds.width - sceneWidth * scale) / 2) / scale,
                                           y: (point.y - (bounds.height - 308 * scale) / 2) / scale))
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        if actionTodoID != nil, let event, hitsSign(event) { return true }
        return super.acceptsFirstMouse(for: event)
    }

    override func mouseUp(with event: NSEvent) {
        if let id = pressedTodo {
            pressedTodo = nil
            if id == actionTodoID, !event.modifierFlags.contains(.option), hitsSign(event) { onCompleteTodo?(id) }
            return
        }
        super.mouseUp(with: event)
    }

    private struct Key {
        let code: UInt16
        let label: String
        let center: CGPoint
        let bounds: CGRect
        let right: Bool
    }
    private final class Stroke {
        var rest: CGPoint
        var start: CGPoint
        var target: CGPoint
        var started: TimeInterval = 0
        var code: UInt16 = 0
        var bubbleLabel = ""
        var active = false
        init(_ point: CGPoint) {
            rest = point
            start = point
            target = point
        }
        func restWeight(_ now: TimeInterval) -> CGFloat {
            guard active else { return 1 }
            let age = max(0, now - started)
            return smooth(max(0, min(1, (age - 0.102) / (PetView.settleTime - 0.102))))
        }
        func position(_ now: TimeInterval) -> CGPoint {
            guard active else { return rest }
            let age = max(0, now - started)
            if age < 0.052 {
                let t = age / 0.052
                var p = mix(start, target, smooth(t))
                p.y -= 9 * sin(t * .pi)
                return p
            }
            if age < 0.102 { return target }
            if age >= PetView.settleTime { return rest }
            let t = (age - 0.102) / (PetView.settleTime - 0.102)
            var p = mix(target, rest, smooth(t))
            p.y -= 5 * sin(t * .pi)
            return p
        }
    }
    private static let keyboardBounds = CGRect(x: 64, y: 199, width: 318, height: 88)
    private static func makeKeys() -> [Key] {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("keyboard-layout.txt") else {
            fatalError("缺少 keyboard-layout.txt 资源。")
        }
        guard let artwork = Bundle.main.url(forResource: "keyboard", withExtension: "png"),
              let atlas = NSImage(contentsOf: artwork)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              atlas.width > 0, atlas.height >= 2, atlas.height.isMultiple(of: 2) else {
            fatalError("无法读取键盘双帧图集。")
        }
        let frameHeight = atlas.height / 2
        let sx = keyboardBounds.width / CGFloat(atlas.width), sy = keyboardBounds.height / CGFloat(frameHeight)
        let contents: String
        do { contents = try String(contentsOf: url, encoding: .utf8).replacingOccurrences(of: "\u{feff}", with: "") }
        catch { fatalError("无法读取 keyboard-layout.txt：\(error)") }
        var result: [Key] = []
        for (index, line) in contents.components(separatedBy: .newlines).enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            let fields = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
            guard fields.count == 8,
                  let code = UInt16(fields[1]),
                  fields[3] == "L" || fields[3] == "R",
                  let x = Int(fields[4]), let y = Int(fields[5]), let width = Int(fields[6]), let labelX = Int(fields[7]),
                  x >= 0, y >= 0, width > 0, width <= atlas.width - x, y <= frameHeight - 15,
                  labelX >= x, labelX < x + width else {
                fatalError("keyboard-layout.txt 第 \(index + 1) 行格式无效。")
            }
            let label = fields[2] == "Win" ? "⌘" : fields[2] == "Alt" ? "Option" : fields[2]
            let bounds = CGRect(x: keyboardBounds.minX + CGFloat(x) * sx, y: keyboardBounds.minY + CGFloat(y) * sy,
                                width: CGFloat(width) * sx, height: 15 * sy)
            result.append(Key(code: code, label: label,
                              center: CGPoint(x: keyboardBounds.minX + (CGFloat(labelX) + 0.5) * sx, y: bounds.midY),
                              bounds: bounds, right: fields[3] == "R"))
        }
        guard !result.isEmpty else { fatalError("keyboard-layout.txt 中没有键位数据。") }
        return result
    }
    private static let keys = makeKeys()
    private static let anonymousTapKeys: [UInt16] = [3, 38, 14, 31, 7, 46]
    private var nextAnonymousTap = 0
    private static let keyLookup = Dictionary(uniqueKeysWithValues: keys.map { ($0.code, $0) })
    private static let aliases: [UInt16: (UInt16, String)] = [76: (36, "Enter")]
    private static let extraLabels: [UInt16: String] = [
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End",
        116: "PgUp", 121: "PgDn", 117: "Del", 122: "F1", 120: "F2",
        99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12"
    ]
    private static let bubbleAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.boldSystemFont(ofSize: bubbleFontSize),
        .foregroundColor: NSColor(calibratedRed: 78/255, green: 53/255, blue: 30/255, alpha: 1)
    ]
    private let left = Stroke(CGPoint(x: 172, y: 215))
    private let right = Stroke(CGPoint(x: 215, y: 213))
    private let rearLeft = Stroke(CGPoint(x: 223, y: 210))
    private let rearRight = Stroke(CGPoint(x: 233, y: 210))
    private var skin = PetSkin.all[0]
    private var images: [String: CGImage] = [:]
    private var timer: Timer?
    private var blinkTimer: Timer?
    private var blinkStarted: TimeInterval?
    private var gazeFrame = 0
    private var lastGazeMove: TimeInterval = -.infinity
    private var lastEyeSample: TimeInterval = -.infinity
    private var gazeDX: Double = 0
    private var gazeDY: Double = 0
    private var lastFrame: TimeInterval = 0
    private var lastInput = ProcessInfo.processInfo.systemUptime
    private var mouthStarted: TimeInterval = -.infinity
    var isDozing: Bool { doze != nil }
    private var doze: DozeFrame?
    private var lastMouseUse: TimeInterval = -.infinity
    private var lastClick: TimeInterval = -.infinity
    private var lastScroll: TimeInterval = -.infinity
    private var scrollDirection: CGFloat = 0
    private var mousePosition = CGPoint(x: 31, y: 243)
    private var mouseDestination = CGPoint(x: 31, y: 243)
    private var pen = TabletPenPose()
    private var letters = SleepLetters()
    private var mouseGrip: CGFloat = 0
    private var rightButton = false
    var showKeyLabels = true { didSet { needsDisplay = true } }
    private var shakeDistance = CGPoint.zero
    private var shakeDirection = CGPoint.zero
    private var shakeTurns = 0
    private var shakeWindow: TimeInterval = -.infinity
    private var lastMotion: TimeInterval = -.infinity
    private var popcornStarted: TimeInterval = -.infinity
    private var backspaces = 0
    private var panicUntil: TimeInterval = -.infinity
    private var lastLocalKey: TimeInterval = -.infinity

    func localKeyDown(_ code: UInt16?) {
        let now = ProcessInfo.processInfo.systemUptime
        let interval = now - lastLocalKey
        backspaces = code == 51 ? (interval <= 0.400 ? backspaces + 1 : 1) : 0
        if backspaces == 4 { panicUntil = now + 1.250; backspaces = 0 }
        lastLocalKey = now
        if now < panicUntil { wake(now) }
    }
    func tabletPoint(device: Int64, at point: CGPoint, pressure: Double) {
        let now = ProcessInfo.processInfo.systemUptime
        let delta = pen.point(device: device, at: point, pressure: pressure, time: now)
        if delta != .zero { moveMouse(dx: delta.x, dy: delta.y) } else { noteInput(now) }
        lastMouseUse = now
        wake(now)
    }
    func tabletLeft(_ device: Int64) {
        pen.leave(device)
        needsDisplay = true
    }
    func resetTablet() {
        pen = TabletPenPose()
        needsDisplay = true
    }
    func localMouseMove(dx: Double, dy: Double) {
        guard !pen.active(at: ProcessInfo.processInfo.systemUptime) else { return }
        moveMouse(dx: dx, dy: dy)
        guard dx.isFinite, dy.isFinite else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - popcornStarted >= 2.5 else { return }
        if now - lastMotion > 0.250 || now - shakeWindow > 0.650 {
            shakeDistance = .zero; shakeDirection = .zero; shakeTurns = 0; shakeWindow = now
        }
        lastMotion = now
        shakeDistance.x += dx; shakeDistance.y += dy
        let length = hypot(shakeDistance.x, shakeDistance.y)
        guard length >= 18 else { return }
        let direction = CGPoint(x: shakeDistance.x / length, y: shakeDistance.y / length)
        if shakeDirection.x * direction.x + shakeDirection.y * direction.y < -0.55 {
            shakeTurns += 1
            if shakeTurns >= 3 { popcornStarted = now; wake(now) }
        }
        shakeDirection = direction; shakeDistance = .zero
    }
    private static func popcornPose(_ age: TimeInterval) -> (offset: CGPoint, angle: CGFloat) {
        guard age >= 0 && age < 0.840 else { return (.zero, 0) }
        if age < 0.080 { return (CGPoint(x: 0, y: 4 * sin(.pi * age / 0.080)), 0) }
        let second = age >= 0.490
        let p = second ? (age - 0.490) / 0.350 : (age - 0.080) / 0.410
        let lift = sin(.pi * p), sign: Double = second ? -1 : 1
        return (CGPoint(x: sign * 5 * lift, y: -(second ? 16 : 21) * lift),
                CGFloat(sign * 12 * sin(2 * .pi * p) * lift * .pi / 180))
    }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    override init(frame frameRect: NSRect) { super.init(frame: frameRect) }
    required init?(coder: NSCoder) { super.init(coder: coder) }
    deinit {
        timer?.invalidate()
        blinkTimer?.invalidate()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            timer?.invalidate()
            timer = nil
            blinkTimer?.invalidate()
            blinkTimer = nil
            blinkStarted = nil
            doze = nil
            pen = TabletPenPose()
            letters = SleepLetters()
            gazeFrame = 0
            gazeDX = 0
            gazeDY = 0
        } else {
            lastInput = ProcessInfo.processInfo.systemUptime
            scheduleBlink()
        }
    }
    static func blinkFrame(elapsed: TimeInterval) -> Int? {
        guard elapsed >= 0, elapsed < 0.20 else { return nil }
        return [9, 10, 11, 10, 9][min(4, Int(elapsed / 0.04))]
    }
    private func scheduleBlink() {
        guard window != nil, blinkTimer == nil, blinkStarted == nil else { return }
        let idle = ProcessInfo.processInfo.systemUptime - lastInput
        let pose = sleepDelay.flatMap { Self.dozePose(idle: idle, delay: $0) }
        doze = pose?.frame
        let frameTime = window?.isVisible == true ? 0.08 : Double.infinity
        let delay = pose.map { min($0.remaining, frameTime) } ?? min(Double.random(in: 3...6), max(0.01, (sleepDelay ?? .infinity) - idle))
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.blinkTimer = nil
            let now = ProcessInfo.processInfo.systemUptime
            if let delay = self.sleepDelay, now - self.lastInput >= delay {
                self.scheduleBlink()
                self.needsDisplay = true
                return
            }
            self.blinkStarted = now
            self.wake(now)
        }
        blinkTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    func noteInput(_ now: TimeInterval, twitch: Bool = false) {
        letters.recordActivity(at: now, lastInput: lastInput, delay: sleepDelay)
        lastInput = now
        if twitch && now - mouthStarted >= 0.270 { mouthStarted = now }
        if doze != nil {
            doze = nil
            blinkTimer?.invalidate()
            blinkTimer = nil
            scheduleBlink()
            wake(now)
        }
    }
    func selectSkin(_ id: String) {
        skin = PetSkin.named(id)
        left.rest = skin.usesDrawnArt ? CGPoint(x: 159, y: 210) : CGPoint(x: 172, y: 215)
        right.rest = skin.usesDrawnArt ? CGPoint(x: 150, y: 210) : CGPoint(x: 215, y: 213)
        rearLeft.rest = CGPoint(x: 223, y: 210)
        rearRight.rest = CGPoint(x: 233, y: 210)
        needsDisplay = true
    }
    func pressAnonymousKey(showBubble: Bool = false) {
        let code = Self.anonymousTapKeys[nextAnonymousTap]
        nextAnonymousTap = (nextAnonymousTap + 1) % Self.anonymousTapKeys.count
        pressKey(code, bubbleLabel: showBubble ? nil : "")
    }

    func pressFriendKey(_ code: UInt16) {
        if keyInfo(code).label.isEmpty { pressAnonymousKey(showBubble: true) }
        else { pressKey(code) }
    }

    func pressKey(_ keyCode: UInt16, bubbleLabel: String? = nil) {
        let key = keyInfo(keyCode)
        let hand: Stroke = skin.usesDrawnArt ? (key.center.x >= 223 ? (key.center.y < 244 ? rearRight : rearLeft) : right) : (key.right ? left : right)
        let now = ProcessInfo.processInfo.systemUptime
        noteInput(now, twitch: true)
        let pose = currentPose(now)
        let start = skin.usesDrawnArt ? hand.position(now) : (key.right ? pose.leftTip : pose.rightTip)
        let other = hand === left ? right : left
        var when = now
        if other.active && other.started <= now && abs(key.center.x - other.target.x) > 140 {
            when = max(now, other.started + 0.130)
        }
        lastMouseUse = -.infinity
        lastClick = -.infinity
        lastScroll = -.infinity
        hand.start = start
        hand.target = key.center
        hand.started = when
        hand.code = keyCode
        hand.bubbleLabel = bubbleLabel ?? (keyCode == 49 ? "Space" : key.label)
        hand.active = true
        wake(now)
    }
    func moveMouse(dx: Double, dy: Double) {
        guard dx.isFinite, dy.isFinite, dx != 0 || dy != 0 else { return }
        let drawn = skin.usesDrawnArt
        let gain = drawn ? 0.055 : 0.12
        mouseDestination.x = max(drawn ? 22 : 10, min(drawn ? 39 : 46, mouseDestination.x + dx * gain))
        mouseDestination.y = max(drawn ? 235 : 210, min(drawn ? 249 : 270, mouseDestination.y + dy * gain))
        let now = ProcessInfo.processInfo.systemUptime
        noteInput(now)
        lastMouseUse = now
        updateGaze(dx: dx, dy: dy, now: now)
        wake(now)
    }
    private func updateGaze(dx: Double, dy: Double, now: TimeInterval) {
        if now - lastEyeSample > 0.4 {
            gazeDX = 0
            gazeDY = 0
        }
        lastEyeSample = now
        gazeDX = gazeDX * 0.65 + dx
        gazeDY = gazeDY * 0.65 + dy
        let magnitude = hypot(gazeDX, gazeDY)
        guard magnitude >= 2 else { return }
        let horizontal = abs(gazeDX) >= magnitude * 0.38 ? (gazeDX < 0 ? -1 : 1) : 0
        let vertical = abs(gazeDY) >= magnitude * 0.38 ? (gazeDY < 0 ? -1 : 1) : 0
        switch (horizontal, vertical) {
        case (-1, 0): gazeFrame = 1
        case (1, 0): gazeFrame = 2
        case (0, -1): gazeFrame = 3
        case (0, 1): gazeFrame = 4
        case (-1, -1): gazeFrame = 5
        case (1, -1): gazeFrame = 6
        case (-1, 1): gazeFrame = 7
        case (1, 1): gazeFrame = 8
        default: gazeFrame = 0
        }
        lastGazeMove = now
    }
    func clickMouse(right: Bool) {
        rightButton = right
        let now = ProcessInfo.processInfo.systemUptime
        noteInput(now, twitch: true)
        lastMouseUse = now
        lastClick = now + (1 - mouseGrip) * 0.110
        wake(now)
    }
    func scrollMouse(_ delta: Int64) {
        guard delta != 0 else { return }
        let now = ProcessInfo.processInfo.systemUptime
        noteInput(now)
        scrollDirection = delta > 0 ? 1 : -1
        lastScroll = now
        lastMouseUse = now
        wake(now)
    }
    private func wake(_ now: TimeInterval) {
        guard window != nil else { needsDisplay = true; return }
        if timer == nil {
            lastFrame = now
            let t = Timer(timeInterval: 0.024, repeats: true) { [weak self] _ in self?.tick() }
            timer = t
            RunLoop.main.add(t, forMode: .common)
        }
        needsDisplay = true
    }
    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        if let started = blinkStarted, Self.blinkFrame(elapsed: now - started) == nil {
            blinkStarted = nil
            scheduleBlink()
        }
        if gazeFrame != 0 && now - lastGazeMove >= 0.4 {
            gazeFrame = 0
            gazeDX = 0
            gazeDY = 0
        }
        for hand in [left, right, rearLeft, rearRight] where hand.active && now - hand.started >= Self.bubbleTime { hand.active = false }
        advanceMouse(now)
        if !left.active && !right.active && !rearLeft.active && !rearRight.active && mouseGrip == 0 && mousePosition == mouseDestination
            && now - lastMouseUse > 0.250 && blinkStarted == nil && gazeFrame == 0
            && !letters.fading(at: now) && !pen.active(at: now)
            && now - celebrationStarted > 1.6 && now - popcornStarted >= 0.840 && now >= panicUntil {
            timer?.invalidate()
            timer = nil
        }
        needsDisplay = true
    }
    private func advanceMouse(_ now: TimeInterval) {
        let elapsed = max(0, now - lastFrame)
        lastFrame = now
        let holding = now - lastMouseUse < 0.520
        let typing = lastMouseUse.isInfinite && lastMouseUse < 0
        mouseGrip = holding ? min(1, mouseGrip + elapsed / 0.145)
            : max(0, mouseGrip - elapsed / (typing ? 0.055 : 0.195))
        let traction = smooth(max(0, (mouseGrip - 0.64) / 0.36))
        let follow = (1 - exp(-elapsed / 0.048)) * traction
        mousePosition.x += (mouseDestination.x - mousePosition.x) * follow
        mousePosition.y += (mouseDestination.y - mousePosition.y) * follow
        if hypot(mousePosition.x - mouseDestination.x, mousePosition.y - mouseDestination.y) < 0.1 {
            mousePosition = mouseDestination
        }
        if !holding && mouseGrip == 0 { mouseDestination = mousePosition }
    }

    private struct Pose {
        let body: CGRect
        let leftTip: CGPoint
        let rightTip: CGPoint
    }

    private func currentPose(_ now: TimeInterval) -> Pose {
        var lp = left.position(now), rp = right.position(now)
        let grip = smooth(mouseGrip)
        let rearLP = rearLeft.position(now), rearRP = rearRight.position(now)
        let rearTravel = skin.usesDrawnArt ? (rearLP.x - rearLeft.rest.x) + (rearRP.x - rearRight.rest.x) : 0
        let maxLean: CGFloat = skin.usesDrawnArt ? 115 : 90
        var lean = max(-78, min(maxLean, ((lp.x - left.rest.x) + (rp.x - right.rest.x) + rearTravel) * 0.84))
        lean += (mousePosition.x - 8 - 135 - lean) * grip
        let rearReach = skin.usesDrawnArt ? max(rearLP.y - rearLeft.rest.y, rearRP.y - rearRight.rest.y) : 0
        let reachY = max(0, max(max(lp.y - left.rest.y, rp.y - right.rest.y), rearReach))
        let dip = (skin.usesDrawnArt ? min(55, reachY * 0.95) : min(19, reachY * 0.42)) * (1 - grip)
            + ((skin.usesDrawnArt ? 30 : 12) + (mousePosition.y - 235) * 0.45) * grip
        lp.x += lean * left.restWeight(now)
        lp.y += dip * 0.68 * left.restWeight(now)
        rp.x += lean * right.restWeight(now)
        rp.y += dip * 0.68 * right.restWeight(now)

        let brace = CGPoint(x: mousePosition.x + 79, y: mousePosition.y - 7)
        rp = mix(rp, brace, grip * right.restWeight(now))
        let press = contact(now - lastClick)
        let scroll = CGFloat(max(0, 1 - (now - lastScroll) / 0.245))
        let palm = CGPoint(x: mousePosition.x + 3, y: mousePosition.y - 2)
        var mouseTip = mix(palm, mouseButtonPoint, press)
        mouseTip.y -= 11 * scrollDirection * scroll
        lp = mix(lp, mouseTip, grip)
        lp.y -= sin(grip * .pi) * 5
        let nod = CGFloat((doze?.nod ?? 0) * 2)
        var body = skin.usesDrawnArt ? CGRect(x: 135, y: 133, width: 129, height: 75)
                                : skin.isProne ? CGRect(x: 151, y: 135, width: 118, height: 69)
                                : CGRect(x: 126, y: 39, width: 174, height: 181)
        body = body.offsetBy(dx: lean.rounded(), dy: dip.rounded() + nod)
        body.size.height -= nod
        return Pose(body: body,
                    leftTip: lp, rightTip: rp)
    }
    func headTop() -> NSPoint {
        let body = currentPose(ProcessInfo.processInfo.systemUptime).body
        let clearance: CGFloat = accessories.contains(.headphones) && !skin.isProne ? body.height * 12 / 104 : 8
        let scale = min(bounds.width / sceneWidth, bounds.height / 308)
        return NSPoint(x: (bounds.width - sceneWidth * scale) / 2 + (body.midX + 9) * scale,
                       y: (bounds.height - 308 * scale) / 2 + (body.minY - clearance) * scale)
    }
    private func keyInfo(_ code: UInt16) -> Key {
        if let key = Self.keyLookup[code] { return key }
        if let (alias, label) = Self.aliases[code], let key = Self.keyLookup[alias] {
            return Key(code: code, label: label,
                       center: key.center, bounds: key.bounds, right: true)
        }
        let isRight = [123, 124, 125, 126, 115, 119, 116, 121, 117, 76].contains(Int(code))
            || (65...92).contains(Int(code))
        let fallback = Self.keyLookup[isRight ? 38 : 3]!
        return Key(code: code, label: Self.extraLabels[code] ?? "", center: fallback.center,
                   bounds: fallback.bounds, right: isRight)
    }
    private func image(_ name: String) -> CGImage? {
        if let cached = images[name] { return cached }
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(name), let image = NSImage(contentsOf: url), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        images[name] = cg
        return cg
    }
    private func sprite(_ name: String, _ rect: CGRect, _ ctx: CGContext) {
        guard let image = image(name) else { return }
        drawImage(image, rect, ctx)
    }
    private func drawImage(_ image: CGImage, _ rect: CGRect, _ ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
    private func deskImage(_ kind: String) -> CGImage? {
        image(deskSkinID == "meadow" ? "\(kind).png" : "\(kind)-\(deskSkinID).png")
    }

    private var mouseButtonPoint: CGPoint {
        CGPoint(x: mousePosition.x + (rightButton ? -6 : 6), y: mousePosition.y + 11)
    }

    private func drawPen(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: (mousePosition.x + 3).rounded(), y: (mousePosition.y - 2).rounded())
        let press = pen.pressure
        ctx.rotate(by: (pen.angle + press * 8) * .pi / 180)
        ctx.translateBy(x: 0, y: press * 2)
        ctx.setFillColor(red: 77/255, green: 72/255, blue: 91/255, alpha: 1)
        ctx.addPath(CGPath(roundedRect: CGRect(x: -3, y: -24, width: 6, height: 29), cornerWidth: 2, cornerHeight: 2, transform: nil))
        ctx.fillPath()
        ctx.setFillColor(red: 187/255, green: 174/255, blue: 185/255, alpha: 1)
        ctx.fill(CGRect(x: -2, y: -19, width: 1, height: 17))
        ctx.setFillColor(red: 43/255, green: 37/255, blue: 50/255, alpha: 1)
        ctx.move(to: CGPoint(x: -3, y: 4))
        ctx.addLine(to: CGPoint(x: 3, y: 4))
        ctx.addLine(to: CGPoint(x: 0, y: 10))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
    }
    private func drawMouse(_ ctx: CGContext, press: CGFloat) {
        guard let mouse = deskImage("mouse") else { return }
        let down = press.rounded()
        ctx.saveGState()
        ctx.translateBy(x: mousePosition.x.rounded(), y: mousePosition.y.rounded())
        ctx.scaleBy(x: -1, y: -1)
        drawImage(mouse, CGRect(x: -17, y: -24 + down, width: 34, height: 48 - down), ctx)
        ctx.restoreGState()
        if press > 0, let theme = Self.deskSkins.first(where: { $0.id == deskSkinID }) {
            let button = mouseButtonPoint
            ctx.saveGState()
            ctx.setAlpha(press * 0.38)
            ctx.setFillColor(theme.mouseGlow.cgColor)
            ctx.fillEllipse(in: CGRect(x: button.x - 4.5, y: button.y - 6.2, width: 9, height: 12.4))
            ctx.restoreGState()
        }
    }
    private func drawKeyboard(_ ctx: CGContext, at now: TimeInterval) {
        guard let atlas = deskImage("keyboard") else { return }
        let bounds = Self.keyboardBounds
        let frames = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: bounds.height * 2)
        ctx.saveGState()
        ctx.clip(to: bounds)
        drawImage(atlas, frames, ctx)
        for hand in [left, right, rearLeft, rearRight] where hand.active && contact(now - hand.started) > 0.25 {
            ctx.saveGState()
            ctx.clip(to: keyInfo(hand.code).bounds)
            drawImage(atlas, frames.offsetBy(dx: 0, dy: -bounds.height), ctx)
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }
    private func drawAccessories(in body: CGRect, _ ctx: CGContext) {
        guard !accessories.isEmpty else { return }
        let frame: CGRect
        if skin.usesDrawnArt {
            frame = CGRect(x: body.minX + body.width * 0.50, y: body.minY + body.height * 0.06,
                           width: body.width * 0.48, height: body.height * 0.536)
        } else {
            let sx = body.width / 100, sy = body.height / (skin.isProne ? 58 : 104)
            frame = skin.isProne
                ? CGRect(x: body.minX + 38 * sx, y: body.minY - 5 * sy, width: 64 * sx, height: 40 * sy)
                : CGRect(x: body.minX, y: body.minY - 8 * sy, width: body.width, height: 56 * sy)
        }
        let pose = skin.isProne ? "side" : "front"
        ctx.saveGState()
        if skin.usesDrawnArt { ctx.interpolationQuality = .high }
        if accessories.contains(.sunglasses) { sprite("accessory-\(pose)-sunglasses.png", frame, ctx) }
        if accessories.contains(.headphones) { sprite("accessory-\(pose)-headphones.png", frame, ctx) }
        ctx.restoreGState()
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        onPoseChanged?()
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let scale = min(bounds.width / sceneWidth, bounds.height / 308)
        guard scale > 0 else { return }
        ctx.saveGState()
        ctx.translateBy(x: (bounds.width - sceneWidth * scale) / 2, y: (bounds.height - 308 * scale) / 2)
        ctx.scaleBy(x: scale, y: scale)
        sign?.draw(in: ctx)
        ctx.translateBy(x: 9, y: 0)
        ctx.interpolationQuality = .none
        let now = ProcessInfo.processInfo.systemUptime
        let pose = currentPose(now)
        let l = left.active ? contact(now - left.started) : 0
        let r = right.active ? contact(now - right.started) : 0
        let press = contact(now - lastClick)
        let awakeEyes = blinkStarted.flatMap { Self.blinkFrame(elapsed: now - $0) } ?? (max(l, r) > 0.45 ? 10 : gazeFrame)
        let eyeFrame = now < panicUntil ? 0 : (doze.map { $0.eyes == 2 ? 11 : 10 } ?? awakeEyes)
        let mouth = doze?.mouth ?? (now - mouthStarted < 0.145 ? 1 : 0)
        let bounce = CGFloat(celebrationBounces && now - celebrationStarted < 0.8 ? abs(sin((now - celebrationStarted) * .pi * 3)) * 12 : 0)
        let pop = Self.popcornPose(now - popcornStarted)
        let bodyRect = pose.body
        let motion = CGPoint(x: pop.offset.x, y: pop.offset.y - bounce)
        ctx.saveGState()
        ctx.translateBy(x: bodyRect.midX + motion.x, y: bodyRect.midY + motion.y)
        ctx.rotate(by: pop.angle)
        ctx.translateBy(x: -bodyRect.midX, y: -bodyRect.midY)
        if skin.usesDrawnArt {
            let coat = String(skin.id.dropFirst("prone-".count))
            ctx.saveGState()
            ctx.translateBy(x: bodyRect.midX * 2, y: 0); ctx.scaleBy(x: -1, y: 1)
            sprite("drawn-\(coat)-body.png", bodyRect, ctx)
            if let feet = skin.drawnLimb("drawn-tricolor-feet") {
                let parts: [(Int, Int, Stroke)] = [(366, 52, left), (414, 38, right), (135, 47, rearLeft), (102, 35, rearRight)]
                for (x, width, hand) in parts where !hand.active && !(hand === left && mouseGrip > 0) {
                    if let foot = feet.cropping(to: CGRect(x: x - 102, y: 0, width: width, height: 58)) {
                        drawImage(foot, CGRect(x: bodyRect.minX + bodyRect.width * CGFloat(x) / 492,
                            y: bodyRect.minY + bodyRect.height * 221 / 286,
                            width: bodyRect.width * CGFloat(width) / 492, height: bodyRect.height * 58 / 286), ctx)
                    }
                }
            }
            if let atlas = image("drawn-tricolor-eyes.png") {
                let mirrored = [0, 2, 1, 3, 4, 6, 5, 8, 7]
                let frame = eyeFrame < 9 ? mirrored[eyeFrame] : eyeFrame
                let w = atlas.width / 4, h = atlas.height / 3
                if let eye = atlas.cropping(to: CGRect(x: frame % 4 * w, y: frame / 4 * h, width: w, height: h)) {
                    var eyeRect = CGRect(x: bodyRect.minX + bodyRect.width * 0.67600677,
                        y: bodyRect.minY + bodyRect.height * 0.26405,
                        width: bodyRect.width * 0.22300079, height: bodyRect.height * 0.31329)
                    if now < panicUntil { eyeRect = eyeRect.insetBy(dx: 0, dy: -eyeRect.height * 0.16) }
                    drawImage(eye, eyeRect, ctx)
                }
            }
            drawAccessories(in: bodyRect, ctx)
            ctx.restoreGState()
        } else if let custom = skin.bodyImage {
            drawImage(custom, bodyRect, ctx)
        } else { sprite(skin.body, bodyRect, ctx) }
        if mouth > 0 && skin.usesDrawnArt {
            sprite(mouth == 1 ? "mouth-peep.png" : "mouth-yawn.png",
                   CGRect(x: bodyRect.minX + bodyRect.width * 0.10, y: bodyRect.minY + bodyRect.height * 0.62,
                          width: bodyRect.width * 0.08, height: bodyRect.height * 0.08), ctx)
        }
        if mouth > 0 && !skin.usesDrawnArt && !(mouth == 1 && skin.mouthImage != nil) {
            let sx = bodyRect.width / 100, sy = bodyRect.height / (skin.isProne ? 58 : 104)
            let x: CGFloat = skin.isProne ? 87 : 45
            let y: CGFloat = skin.isProne ? 39 : 49
            sprite(mouth == 1 ? "mouth-peep.png" : "mouth-yawn.png",
                   CGRect(x: bodyRect.minX + x * sx, y: bodyRect.minY + y * sy,
                          width: (skin.isProne ? 9 : 11) * sx, height: (mouth == 1 ? 5 : (skin.isProne ? 6 : 11)) * sy), ctx)
        }
        if let custom = skin.mouthImage, mouth == 1 {
            let sx = bodyRect.width / 100, sy = bodyRect.height / (skin.isProne ? 58 : 104)
            drawImage(custom, CGRect(x: bodyRect.minX + (skin.isProne ? 87 : 42) * sx,
                y: bodyRect.minY + 49 * sy - (skin.isProne ? 10 * sy : 0),
                width: CGFloat(custom.width) * sx, height: CGFloat(custom.height) * sy), ctx)
        }
        if !skin.usesDrawnArt {
            if now < panicUntil {
                let eyeY = bodyRect.minY + bodyRect.height * (skin.isProne ? 22.0 / 58 : 33.0 / 104)
                ctx.saveGState(); ctx.translateBy(x: 0, y: eyeY)
                ctx.scaleBy(x: 1, y: 1.32); ctx.translateBy(x: 0, y: -eyeY)
                skin.drawEyes(in: bodyRect, frame: eyeFrame, context: ctx); ctx.restoreGState()
            } else { skin.drawEyes(in: bodyRect, frame: eyeFrame, context: ctx) }
            drawAccessories(in: bodyRect, ctx)
        }
        if now < panicUntil {
            ("!" as NSString).draw(at: CGPoint(x: bodyRect.maxX - 8, y: bodyRect.minY - 20),
                withAttributes: [.font: NSFont.boldSystemFont(ofSize: 20), .foregroundColor: NSColor.systemOrange])
        }
        ctx.restoreGState()
        drawDeskAndPaws(pose, at: now, mousePress: press, offset: motion, angle: pop.angle, ctx)
        if showKeyLabels {
            drawBubble(left, now, false, bodyRect, scale, ctx)
            drawBubble(right, now, true, bodyRect, scale, ctx)
            if skin.usesDrawnArt { drawBubble(rearLeft, now, true, bodyRect, scale, ctx); drawBubble(rearRight, now, true, bodyRect, scale, ctx) }
        }
        letters.draw(at: now, lastInput: lastInput, delay: sleepDelay,
                     anchor: CGPoint(x: bodyRect.maxX + 5, y: bodyRect.minY + 32)) { point, cell, opacity in
            ctx.setFillColor(red: 130/255, green: 105/255, blue: 85/255, alpha: opacity)
            let unit = CGFloat(cell)
            ctx.fill(CGRect(x: point.x, y: point.y, width: 5 * unit, height: unit))
            ctx.fill(CGRect(x: point.x, y: point.y + 4 * unit, width: 5 * unit, height: unit))
            for row in 1...3 {
                ctx.fill(CGRect(x: point.x + CGFloat(4 - row) * unit, y: point.y + CGFloat(row) * unit, width: unit, height: unit))
            }
        }
        if now - celebrationStarted < 1.6 {
            let text = celebrationText as NSString
            let style: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 17), .foregroundColor: NSColor.systemPink]
            let size = text.size(withAttributes: style)
            let x = max(2, min(384 - size.width, bodyRect.midX - size.width / 2))
            let y = max(4, bodyRect.minY - size.height - 4)
            NSColor(calibratedWhite: 1, alpha: 0.92).setFill()
            NSBezierPath(roundedRect: CGRect(origin: CGPoint(x: x - 4, y: y - 1),
                size: CGSize(width: size.width + 8, height: size.height + 2)), xRadius: 8, yRadius: 8).fill()
            text.draw(at: CGPoint(x: x, y: y), withAttributes: style)
        }
        ctx.restoreGState()
    }
    private func drawDeskAndPaws(_ pose: Pose, at now: TimeInterval, mousePress: CGFloat, offset: CGPoint, angle: CGFloat, _ ctx: CGContext) {
        drawKeyboard(ctx, at: now)
        if pen.active(at: now) { drawPen(ctx) } else { drawMouse(ctx, press: mousePress) }
        ctx.saveGState()
        ctx.translateBy(x: pose.body.midX + offset.x, y: pose.body.midY + offset.y)
        ctx.rotate(by: angle)
        ctx.translateBy(x: -pose.body.midX, y: -pose.body.midY)
        if !skin.usesDrawnArt || right.active { drawPaw(pose.rightTip, pose.body, true, ctx) }
        if !skin.usesDrawnArt || left.active || mouseGrip > 0 { drawPaw(pose.leftTip, pose.body, false, ctx) }
        if skin.usesDrawnArt {
            if rearLeft.active { drawPaw(rearLeft.position(now), pose.body, false, ctx, anchor: rearLeft.rest.x) }
            if rearRight.active { drawPaw(rearRight.position(now), pose.body, true, ctx, anchor: rearRight.rest.x) }
        }
        ctx.restoreGState()
    }
    private func drawPaw(_ tip: CGPoint, _ chest: CGRect, _ far: Bool, _ ctx: CGContext, anchor: CGFloat? = nil) {
        let grip = far ? CGFloat(0) : smooth(mouseGrip)
        let anchorX = anchor.map { $0 + chest.minX - 135 } ?? (chest.minX + (skin.isProne ? (far ? 15 : 24) : (far ? 89 : 46)))
        let shoulder = CGPoint(x: anchorX + max(-13, min(13, (tip.x - anchorX) * 0.30)),
                               y: chest.minY + chest.height * (153.0 / 181.0))
        let reachX = tip.x - shoulder.x, reachY = tip.y - shoulder.y
        var angle = max(-0.58, min(0.58, -atan2(reachX, reachY)))
        angle += (0.52 - angle) * grip
        let down = CGPoint(x: -sin(angle), y: cos(angle))
        let joint = CGPoint(x: tip.x - down.x * 6.8, y: tip.y - down.y * 6.8)
        let axis = CGPoint(x: joint.x - shoulder.x, y: joint.y - shoulder.y)
        let length = hypot(axis.x, axis.y)
        if length > 1 {
            let normal = CGPoint(x: axis.y / length, y: -axis.x / length)
            let bend = CGPoint(x: shoulder.x + axis.x * 0.55 + (far ? 2.6 : -3.2),
                               y: shoulder.y + axis.y * 0.55 - 2.0)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: shoulder.x - normal.x * 6.2, y: shoulder.y - normal.y * 6.2))
            path.addQuadCurve(to: CGPoint(x: joint.x - normal.x * 4.5, y: joint.y - normal.y * 4.5),
                              control: CGPoint(x: bend.x - normal.x * 5.5, y: bend.y - normal.y * 5.5))
            path.addLine(to: CGPoint(x: joint.x + normal.x * 4.5, y: joint.y + normal.y * 4.5))
            path.addQuadCurve(to: CGPoint(x: shoulder.x + normal.x * 6.2, y: shoulder.y + normal.y * 6.2),
                              control: CGPoint(x: bend.x + normal.x * 5.5, y: bend.y + normal.y * 5.5))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.setFillColor(skin.furColor)
            ctx.setStrokeColor(skin.inkColor)
            ctx.setLineWidth(1.05)
            ctx.drawPath(using: .fillStroke)
        }
        guard let paw = skin.pawImage ?? (skin.usesDrawnArt ? skin.drawnLimb("drawn-paw") : image(skin.paw)) else { return }
        let sideScale = far ? CGFloat(0) : grip
        let width = (skin.isProne ? 20 : 17) - 2.2 * sideScale
        let height = (skin.isProne ? 19 : 15.4) - 2 * sideScale
        ctx.saveGState()
        ctx.translateBy(x: tip.x, y: tip.y)
        ctx.rotate(by: angle)
        if far { ctx.scaleBy(x: -1, y: 1) }
        ctx.interpolationQuality = .none
        drawImage(paw, CGRect(x: -width / 2, y: -15 + sideScale * 2,
                              width: width, height: height), ctx)
        ctx.restoreGState()
    }
    private func drawBubble(_ hand: Stroke, _ now: TimeInterval, _ onRight: Bool, _ bodyRect: CGRect, _ scale: CGFloat, _ ctx: CGContext) {
        guard hand.active else { return }
        let label = hand.bubbleLabel
        let age = now - hand.started
        guard !label.isEmpty, age >= 0.022, age < Self.bubbleTime else { return }
        let t = (age - 0.022) / (Self.bubbleTime - 0.022), opacity = min(1, min(t * 9, (1 - t) * 3.8))
        let zoom = max(1, min(2, Self.minimumBubbleFontSize / (Self.bubbleFontSize * scale)))
        let attrs = Self.bubbleAttributes
        let text = label as NSString, size = text.size(withAttributes: attrs), width = max(29, size.width + 13)
        let margin = (width / 2 + 4) * zoom
        let x = min(391 - margin, max(margin, onRight ? max(300, hand.target.x + 6) : min(90, hand.target.x - 6)))
        var y = 173 - 34 * t
        if x + margin > bodyRect.minX - 5 && x - margin < bodyRect.maxX + 5 {
            y = max(20 * zoom, min(y, bodyRect.minY - 18 * zoom))
        }
        ctx.saveGState()
        ctx.setAlpha(opacity)
        ctx.translateBy(x: x, y: y)
        ctx.scaleBy(x: zoom, y: zoom)
        ctx.rotate(by: (onRight ? 7 : -7) * .pi / 180)
        ctx.setStrokeColor(NSColor(calibratedRed: 78/255, green: 53/255, blue: 30/255, alpha: 1).cgColor)
        ctx.setLineWidth(max(1.55, min(2.5, 1 / (scale * zoom))))
        let californian = deskSkinID == "californian"
        let accent = californian ? Self.californianAccent : NSColor(calibratedRed: 229/255, green: 188/255, blue: 97/255, alpha: 1)
        let paper = californian ? NSColor(calibratedRed: 1, green: 250/255, blue: 241/255, alpha: 1)
            : NSColor(calibratedRed: 1, green: 243/255, blue: 216/255, alpha: 1)
        for (offset, color) in [(CGFloat(-11), accent), (CGFloat(-14), paper)] {
            ctx.setFillColor(color.cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: -width/2, y: offset, width: width, height: 24), cornerWidth: 5, cornerHeight: 5, transform: nil))
            ctx.drawPath(using: .fillStroke)
        }
        text.draw(at: CGPoint(x: -size.width/2, y: -2 - size.height/2), withAttributes: attrs)
        ctx.restoreGState()
    }
}

@MainActor private struct NoticeSign {
    private static let frameImage: NSImage? = {
        guard let url = Bundle.main.url(forResource: "carrot-lamp-frame", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }()
    let plate: CGRect
    private let caption: NSAttributedString
    private let textSize: CGSize

    init(_ text: String) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byCharWrapping
        caption = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 22, weight: .bold),
            .foregroundColor: NSColor(calibratedRed: 105/255, green: 62/255, blue: 39/255, alpha: 1),
            .paragraphStyle: paragraph
        ])
        let naturalWidth = caption.size().width
        let width = min(208, max(35, ceil(naturalWidth) + 1))
        textSize = caption.boundingRect(with: NSSize(width: width, height: 200), options: [.usesLineFragmentOrigin, .usesFontLeading]).size
        let height = max(58, ceil(textSize.height) + 32)
        plate = CGRect(x: 399, y: 269 - height, width: max(146, width + 60), height: height)
    }

    func draw(in ctx: CGContext) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.interpolationQuality = .none
        let green = NSColor(calibratedRed: 113/255, green: 195/255, blue: 157/255, alpha: 1)
        ctx.setFillColor(green.cgColor)
        ctx.fill(CGRect(x: plate.midX - 4, y: plate.maxY - 4, width: 8, height: 16))
        ctx.fill(CGRect(x: plate.midX - 14, y: 279, width: 28, height: 5))
        if let image = Self.frameImage {
            let sx: [CGFloat] = [0, 20, 54, 72], sy: [CGFloat] = [0, 14, 26, 34]
            let dx: [CGFloat] = [plate.minX, plate.minX + 32, plate.maxX - 28, plate.maxX]
            let dy: [CGFloat] = [plate.minY, plate.minY + 22, plate.maxY - 13, plate.maxY]
            for row in 0..<3 { for col in 0..<3 {
                let source = NSRect(x: sx[col], y: 34 - sy[row + 1], width: sx[col + 1] - sx[col], height: sy[row + 1] - sy[row])
                let destination = NSRect(x: dx[col], y: dy[row], width: dx[col + 1] - dx[col], height: dy[row + 1] - dy[row])
                image.draw(in: destination, from: source, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            } }
        }
        caption.draw(with: NSRect(x: plate.minX + 32, y: plate.midY + 7 - ceil(textSize.height) / 2, width: plate.width - 60, height: ceil(textSize.height)), options: [.usesLineFragmentOrigin, .usesFontLeading])
    }
}

private func smooth(_ t: CGFloat) -> CGFloat { t * t * (3 - 2 * t) }
private func mix(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
private func contact(_ age: TimeInterval) -> CGFloat {
    guard age >= 0.035, age <= 0.155 else { return 0 }
    return min(1, min((age - 0.035) / 0.017, (0.155 - age) / 0.053))
}
