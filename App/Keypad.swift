import SwiftUI
import UIKit

let skinNames = ["Noel", "Tết cổ truyền", "Mùa xuân", "Mùa hè", "Mùa thu"]

enum SkinArtwork {
    static let images: [UIImage?] = skinNames.indices.map { index in
        Bundle.main.url(forResource: "board" + String(index), withExtension: "png")
            .flatMap { UIImage(contentsOfFile: $0.path) }
    }
    static func image(_ index: Int) -> UIImage? {
        images.indices.contains(index) ? images[index] : nil
    }
}

struct Keypad: UIViewRepresentable {
    let skin: Int
    let numeric: Bool
    var enabled: Bool
    let send: (Int32, Bool) -> Void
    func makeUIView(context: Context) -> PadView { PadView() }
    func updateUIView(_ view: PadView, context: Context) {
        view.send = send
        view.setNumeric(numeric)
        if skin != view.skin { view.skin = skin; view.setNeedsDisplay() }
        if !enabled { view.clear() }
        view.isUserInteractionEnabled = enabled
    }
    static func dismantleUIView(_ uiView: PadView, coordinator: ()) { uiView.clear() }
}

final class PadView: UIView {
    var skin = -1
    var send: (Int32, Bool) -> Void = { _,_ in }
    private var held = HeldKeys<ObjectIdentifier>()
    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isOpaque = false
        contentMode = .redraw
        NotificationCenter.default.addObserver(self, selector: #selector(clear),
            name: UIApplication.willResignActiveNotification, object: nil)
    }
    required init?(coder: NSCoder) { nil }
    func setNumeric(_ value: Bool) {
        guard held.numeric != value else { return }
        clear()
        held.numeric = value
    }
    @objc func clear() { held.releaseAll(send: send); setNeedsDisplay() }
    override func draw(_ rect: CGRect) {
        let dst = PadLayout.imageRect(in: bounds)
        SkinArtwork.image(skin)?.draw(in: dst)
        let scale = dst.width / PadLayout.size.width
        if held.numeric {
            for i in 2...10 {
                let r = PadLayout.keys[i].rect
                let label = String(i - 1) as NSString
                let font = UIFont.boldSystemFont(ofSize: max(10, 24 * scale))
                label.draw(at: CGPoint(x: dst.minX + (r.minX+8)*scale, y: dst.minY+r.minY*scale),
                           withAttributes: [.font: font, .foregroundColor: UIColor.black, .backgroundColor: UIColor.white])
            }
        }
        UIColor.white.withAlphaComponent(0.40).setFill()
        for index in Set(held.touches.values) {
            let r = PadLayout.keys[index].rect
            let pressed = CGRect(x: dst.minX + r.minX*scale, y: dst.minY + r.minY*scale,
                                 width: r.width*scale, height: r.height*scale)
            UIBezierPath(roundedRect: pressed, cornerRadius: 3).fill()
        }
    }
    private func update(_ touches: Set<UITouch>, end: Bool = false) {
        for touch in touches {
            let hit = end ? nil : PadLayout.key(at: touch.location(in: self), in: bounds)
            held.move(ObjectIdentifier(touch), to: hit, send: send)
        }
        setNeedsDisplay()
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { update(touches) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { update(touches) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { update(touches, end: true) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { update(touches, end: true) }
}
