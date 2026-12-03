import Foundation

// The shared ANI files contain PNG-backed CUR frames and durations in 1/60-second ticks.
struct CursorAnimation {
    let images: [Data]
    let sequence: [Int]
    let frameDuration: Double

    init?(data: Data) {
        let bytes = [UInt8](data)
        func word(_ i: Int) -> Int { Int(bytes[i]) | Int(bytes[i + 1]) << 8 }
        func dword(_ i: Int) -> Int { word(i) | word(i + 2) << 16 }
        func tag(_ i: Int) -> String { String(decoding: bytes[i..<i+4], as: UTF8.self) }
        guard bytes.count >= 12, tag(0) == "RIFF", tag(8) == "ACON",
              dword(4) == bytes.count - 8 else { return nil }
        func chunks(in range: Range<Int>) -> [(String, Range<Int>)]? {
            var result: [(String, Range<Int>)] = []
            var i = range.lowerBound
            while i < range.upperBound {
                guard i + 8 <= range.upperBound else { return nil }
                let size = dword(i + 4), start = i + 8, end = start + size
                guard end + size % 2 <= range.upperBound else { return nil }
                result.append((tag(i), start..<end))
                i = end + size % 2
            }
            return result
        }
        guard let root = chunks(in: 12..<bytes.count),
              let header = root.first(where: { $0.0 == "anih" })?.1, header.count >= 36,
              let list = root.first(where: { $0.0 == "LIST" && $0.1.count >= 4 && tag($0.1.lowerBound) == "fram" })?.1,
              let icons = chunks(in: (list.lowerBound + 4)..<list.upperBound) else { return nil }
        let count = dword(header.lowerBound + 4), steps = dword(header.lowerBound + 8)
        guard (1...24).contains(count), (1...24).contains(steps) else { return nil }
        var frames: [Data] = []
        for (_, cur) in icons.filter({ $0.0 == "icon" }) {
            let start = cur.lowerBound
            guard cur.count >= 6, word(start + 2) == 2, 6 + word(start + 4) * 16 <= cur.count,
                  let entry = (0..<word(start + 4)).map({ start + 6 + $0 * 16 })
                    .first(where: { bytes[$0] == 64 && bytes[$0 + 1] == 64 }) else { return nil }
            let begin = start + dword(entry + 12), end = begin + dword(entry + 8)
            guard end <= cur.upperBound, end - begin >= 8 else { return nil }
            frames.append(Data(bytes[begin..<end]))
        }
        guard frames.count == count else { return nil }
        func values(_ name: String, fallback: [Int]) -> [Int]? {
            guard let range = root.first(where: { $0.0 == name })?.1 else { return fallback }
            guard range.count == steps * 4 else { return nil }
            return (0..<steps).map { dword(range.lowerBound + $0 * 4) }
        }
        guard let order = values("seq ", fallback: Array(0..<steps)), order.allSatisfy(frames.indices.contains),
              let rates = values("rate", fallback: Array(repeating: dword(header.lowerBound + 28), count: steps)),
              rates.allSatisfy({ (1...3600).contains($0) }) else { return nil }
        // CoreGraphics accepts one duration for up to 24 slots. Keep the cycle and each distinct step.
        let duration = rates.reduce(0, +)
        let slots = rates.dropFirst().allSatisfy({ $0 == rates[0] }) ? steps : 24
        var sequence: [Int] = [], elapsed = 0
        for i in order.indices {
            elapsed += rates[i]
            let boundary = Int((Double(elapsed * slots) / Double(duration)).rounded())
            let end = min(slots - (steps - i - 1), max(sequence.count + 1, boundary))
            sequence += Array(repeating: order[i], count: end - sequence.count)
        }
        images = frames
        self.sequence = sequence
        frameDuration = Double(duration) / (60 * Double(slots))
    }
}
