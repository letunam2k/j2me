import Foundation

struct PadKey {
    let label: String
    let rect: CGRect
    let codes: [Int32]
}

enum PadLayout {
    static let size = CGSize(width: 945, height: 502)
    // Shared artwork coordinates, inset from the bevels to leave decorative gaps inert.
    static let keys: [PadKey] = {
        func key(_ label: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ codes: [Int32]) -> PadKey {
            PadKey(label: label, rect: CGRect(x: x, y: y, width: w, height: h), codes: codes)
        }
        return [
            key("F1", 42, 44, 167, 52, [-6]), key("F2", 737, 44, 167, 52, [-7]),
            key("↖", 155, 124, 184, 59, [-1,-3]), key("↑", 381, 124, 186, 59, [-1]),
            key("↗", 605, 124, 184, 59, [-1,-4]), key("←", 155, 214, 184, 59, [-3]),
            key("OK", 381, 214, 186, 59, [-5]), key("→", 605, 214, 184, 59, [-4]),
            key("↙", 155, 304, 184, 59, [-2,-3]), key("↓", 381, 304, 186, 59, [-2]),
            key("↘", 605, 304, 184, 59, [-2,-4]),
            key("*", 44, 394, 217, 62, [42]), key("#", 684, 394, 217, 62, [35])
        ]
    }()
    static func imageRect(in bounds: CGRect) -> CGRect {
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let w = size.width * scale, h = size.height * scale
        return CGRect(x: bounds.midX - w/2, y: bounds.midY - h/2, width: w, height: h)
    }
    static func key(at point: CGPoint, in bounds: CGRect) -> Int? {
        let image = imageRect(in: bounds)
        guard image.width > 0, image.contains(point) else { return nil }
        let scale = size.width / image.width
        let local = CGPoint(x: (point.x-image.minX)*scale, y: (point.y-image.minY)*scale)
        return keys.firstIndex { $0.rect.contains(local) }
    }
}

struct HeldKeys<Finger: Hashable> {
    private(set) var touches = [Finger: Int]()
    var numeric = false
    private var codes: Set<Int32> {
        Set(touches.values.flatMap { index -> [Int32] in
            if numeric, (2...10).contains(index) { return [Int32(49 + index - 2)] }
            return PadLayout.keys[index].codes
        })
    }
    mutating func move(_ finger: Finger, to key: Int?, send: (Int32, Bool) -> Void) {
        let old = codes
        touches[finger] = key
        let new = codes
        for code in old.subtracting(new).sorted() { send(code, false) }
        for code in new.subtracting(old).sorted() { send(code, true) }
    }
    mutating func releaseAll(send: (Int32, Bool) -> Void) {
        let old = codes
        touches.removeAll()
        for code in old.sorted() { send(code, false) }
    }
}
