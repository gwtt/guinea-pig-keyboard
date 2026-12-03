import AppKit

struct TabletInput {
    enum Sample {
        case point(Int64, CGPoint, Double)
        case proximity(Int64)
    }
    private var tabletMice = Set<Int64>()

    mutating func sample(_ type: CGEventType, _ event: CGEvent) -> Sample? {
        let proximity: Bool
        switch type {
        case .tabletProximity: proximity = true
        case .tabletPointer: proximity = false
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
             .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseUp, .rightMouseUp, .otherMouseUp:
            let subtype = event.getIntegerValueField(.mouseEventSubtype)
            proximity = subtype == Int64(CGEventMouseSubtype.tabletProximity.rawValue)
            guard proximity || subtype == Int64(CGEventMouseSubtype.tabletPoint.rawValue) else { return nil }
        default: return nil
        }
        if proximity {
            let id = event.getIntegerValueField(.tabletProximityEventDeviceID)
            tabletMice.remove(id)
            if event.getIntegerValueField(.tabletProximityEventEnterProximity) != 0,
               event.getIntegerValueField(.tabletProximityEventPointerType) == Int64(NSEvent.PointingDeviceType.cursor.rawValue) {
                tabletMice.insert(id)
            }
            return .proximity(id)
        }
        let id = event.getIntegerValueField(.tabletEventDeviceID)
        guard !tabletMice.contains(id) else { return nil }
        var pressure = event.getDoubleValueField(.tabletEventPointPressure)
        if pressure == 0 && (type == .leftMouseDown || type == .leftMouseDragged) {
            pressure = event.getDoubleValueField(.mouseEventPressure)
        }
        return .point(id, event.location, type == .leftMouseUp ? 0 : pressure)
    }
}
