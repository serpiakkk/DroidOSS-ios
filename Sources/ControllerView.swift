// Layout and touch handling adapted from droidOSS PadScreen.kt,
// PadDrawing.kt and LayoutModels.kt.
// Copyright (C) 2026 Ishan
// Copyright (C) 2026 droidOSS contributors
// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UIKit

private enum ControlKind {
    case button(UInt16), trigger(Bool), stick(Bool), dpad
}

private struct Control {
    let x: CGFloat
    let y: CGFloat
    let size: CGFloat
    let label: String
    let kind: ControlKind
    var opacity: CGFloat {
        switch kind {
        case .stick, .dpad: return 0.8
        default: return 0.85
        }
    }
    func centre(_ bounds: CGRect) -> CGPoint {
        CGPoint(x: x * bounds.width, y: y * bounds.height)
    }
    func radius(_ bounds: CGRect) -> CGFloat { size * bounds.width / 2 }
}

// Coordinates and sizes from Android's defaultLayout().
private let controls: [Control] = [
    .init(x: 0.07, y: 0.13, size: 0.10, label: "LT", kind: .trigger(true)),
    .init(x: 0.19, y: 0.11, size: 0.09, label: "LB", kind: .button(0x0100)),
    .init(x: 0.81, y: 0.11, size: 0.09, label: "RB", kind: .button(0x0200)),
    .init(x: 0.93, y: 0.13, size: 0.10, label: "RT", kind: .trigger(false)),
    .init(x: 0.44, y: 0.11, size: 0.06, label: "⧉", kind: .button(0x0020)),
    .init(x: 0.56, y: 0.11, size: 0.06, label: "≡", kind: .button(0x0010)),
    .init(x: 0.14, y: 0.55, size: 0.17, label: "", kind: .stick(true)),
    .init(x: 0.32, y: 0.82, size: 0.17, label: "", kind: .dpad),
    .init(x: 0.05, y: 0.86, size: 0.055, label: "L3", kind: .button(0x0040)),
    .init(x: 0.95, y: 0.86, size: 0.055, label: "R3", kind: .button(0x0080)),
    .init(x: 0.88, y: 0.44, size: 0.085, label: "Y", kind: .button(0x8000)),
    .init(x: 0.81, y: 0.56, size: 0.085, label: "X", kind: .button(0x4000)),
    .init(x: 0.95, y: 0.56, size: 0.085, label: "B", kind: .button(0x2000)),
    .init(x: 0.88, y: 0.68, size: 0.085, label: "A", kind: .button(0x1000)),
    .init(x: 0.68, y: 0.82, size: 0.17, label: "", kind: .stick(false))
]

struct ControllerView: UIViewRepresentable {
    let pad: Pad
    func makeUIView(context: Context) -> ControllerSurface { ControllerSurface(pad: pad) }
    func updateUIView(_ uiView: ControllerSurface, context: Context) {}
    static func dismantleUIView(_ uiView: ControllerSurface, coordinator: ()) {
        uiView.releaseAll()
    }
}

final class ControllerSurface: UIView {
    private let pad: Pad
    private struct Finger {
        var index: Int
        var point: CGPoint
    }
    private var fingers: [ObjectIdentifier: Finger] = [:]

    init(pad: Pad) {
        self.pad = pad
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        isOpaque = true
        backgroundColor = UIColor(red: 16/255, green: 16/255, blue: 20/255, alpha: 1)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func hit(_ point: CGPoint) -> Int? {
        controls.indices.first { i in
            let c = controls[i], p = c.centre(bounds)
            return hypot(point.x - p.x, point.y - p.y) <= c.radius(bounds)
        }
    }
    private func claim(_ touch: UITouch) {
        let id = ObjectIdentifier(touch), p = touch.location(in: self)
        guard let i = hit(p) else { return }
        switch controls[i].kind {
        case .stick, .dpad:
            guard !fingers.values.contains(where: { $0.index == i }) else { return }
        default: break
        }
        fingers[id] = Finger(index: i, point: p)
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { claim(touch) }
        refresh()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch), p = touch.location(in: self)
            guard var finger = fingers[id] else { claim(touch); continue }
            switch controls[finger.index].kind {
            case .button, .trigger:
                if hit(p) != finger.index {
                    fingers.removeValue(forKey: id)
                    claim(touch)
                } else {
                    finger.point = p
                    fingers[id] = finger
                }
            case .stick, .dpad:
                finger.point = p
                fingers[id] = finger
            }
        }
        refresh()
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { fingers.removeValue(forKey: ObjectIdentifier(touch)) }
        refresh()
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { releaseAll() }
    }
    func releaseAll() {
        fingers.removeAll()
        refresh()
    }
    private func delta(_ finger: Finger, clamped: Bool) -> CGPoint {
        let c = controls[finger.index], p = c.centre(bounds)
        let x = finger.point.x - p.x, y = finger.point.y - p.y
        let d = hypot(x, y), r = c.radius(bounds)
        let scale: CGFloat = clamped && d > r && d > 0 ? r / d : 1
        return CGPoint(x: x * scale, y: y * scale)
    }
    private func refresh() {
        pad.buttons = 0
        pad.lt = 0; pad.rt = 0
        pad.lx = 0; pad.ly = 0; pad.rx = 0; pad.ry = 0
        for finger in fingers.values {
            let c = controls[finger.index]
            switch c.kind {
            case .button(let mask): pad.buttons |= mask
            case .trigger(let left):
                if left { pad.lt = 255 } else { pad.rt = 255 }
            case .dpad:
                let d = delta(finger, clamped: false), t = c.radius(bounds) * 0.25
                if d.y < -t { pad.buttons |= 0x0001 }
                if d.y > t { pad.buttons |= 0x0002 }
                if d.x < -t { pad.buttons |= 0x0004 }
                if d.x > t { pad.buttons |= 0x0008 }
            case .stick(let left):
                let d = delta(finger, clamped: true), length = hypot(d.x, d.y)
                let magnitude = min(1, length / max(1, c.radius(bounds)))
                let scaled = max(0, (magnitude - 0.12) / 0.88)
                let x = length > 0 ? Int16(clamping: Int((d.x / length * scaled * 32767).rounded())) : 0
                let y = length > 0 ? Int16(clamping: Int((-d.y / length * scaled * 32767).rounded())) : 0
                if left { pad.lx = x; pad.ly = y } else { pad.rx = x; pad.ry = y }
            }
        }
        setNeedsDisplay()
    }
    override func draw(_ rect: CGRect) {
        let white = UIColor.white
        for (i, c) in controls.enumerated() {
            let p = c.centre(bounds), r = c.radius(bounds), a = c.opacity
            let finger = fingers.values.first { $0.index == i }
            let d = finger.map { delta($0, clamped: true) } ?? .zero
            let circle = CGRect(x: p.x-r, y: p.y-r, width: 2*r, height: 2*r)
            switch c.kind {
            case .stick:
                white.withAlphaComponent(a * 0.10).setFill()
                UIBezierPath(ovalIn: circle).fill()
                white.withAlphaComponent(a * 0.35).setStroke()
                let ring = UIBezierPath(ovalIn: circle); ring.lineWidth = 3; ring.stroke()
                white.withAlphaComponent(a * 0.70).setFill()
                let k = r * 0.42
                UIBezierPath(ovalIn: CGRect(x: p.x+d.x-k, y: p.y+d.y-k, width: 2*k, height: 2*k)).fill()
            case .dpad:
                let arm = r * 0.62, thick = r * 0.52, t = r * 0.25
                let parts: [(CGRect, Bool)] = [
                    (CGRect(x: p.x-thick/2, y: p.y-arm, width: thick, height: arm), d.y < -t),
                    (CGRect(x: p.x-thick/2, y: p.y, width: thick, height: arm), d.y > t),
                    (CGRect(x: p.x-arm, y: p.y-thick/2, width: arm, height: thick), d.x < -t),
                    (CGRect(x: p.x, y: p.y-thick/2, width: arm, height: thick), d.x > t)
                ]
                for (part, down) in parts {
                    white.withAlphaComponent(a * (down ? 0.80 : 0.15)).setFill()
                    UIBezierPath(roundedRect: part, cornerRadius: 8).fill()
                }
                white.withAlphaComponent(a * 0.30).setStroke()
                for box in [CGRect(x: p.x-thick/2, y: p.y-arm, width: thick, height: 2*arm),
                            CGRect(x: p.x-arm, y: p.y-thick/2, width: 2*arm, height: thick)] {
                    let outline = UIBezierPath(roundedRect: box, cornerRadius: 8)
                    outline.lineWidth = 3; outline.stroke()
                }
            default:
                white.withAlphaComponent(a * (finger == nil ? 0.15 : 0.80)).setFill()
                UIBezierPath(ovalIn: circle).fill()
                white.withAlphaComponent(a * 0.5).setStroke()
                let ring = UIBezierPath(ovalIn: circle); ring.lineWidth = 3; ring.stroke()
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: r * 0.62, weight: .medium),
                    .foregroundColor: white.withAlphaComponent(a * (finger == nil ? 0.7 : 0.95))
                ]
                let label = c.label as NSString, size = label.size(withAttributes: attrs)
                label.draw(at: CGPoint(x: p.x-size.width/2, y: p.y-size.height/2), withAttributes: attrs)
            }
        }
    }
}
