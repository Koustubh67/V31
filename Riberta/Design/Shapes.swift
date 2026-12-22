import SwiftUI

/// Draws any `ShapeKind` in a rectangle. Also used to crop photos.
struct DesignShape: Shape {
    let kind: ShapeKind
    /// For rectangles, in points.
    var cornerRadius: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        switch kind {
        case .rectangle:
            return RoundedRectangle(cornerRadius: min(cornerRadius, min(rect.width, rect.height) / 2), style: .continuous).path(in: rect)
        case .ellipse:
            return Ellipse().path(in: rect)
        case .line:
            return Capsule().path(in: rect)
        case .triangle:
            return Path { p in
                p.move(to: CGPoint(x: rect.midX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                p.closeSubpath()
            }
        case .diamond:
            return Path { p in
                p.move(to: CGPoint(x: rect.midX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
                p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
                p.closeSubpath()
            }
        case .star:
            return Self.star(in: rect, points: 5, innerRatio: 0.45)
        case .burst:
            return Self.star(in: rect, points: 20, innerRatio: 0.84)
        case .ribbon:
            // A banner with notched ends.
            let notch = min(rect.width * 0.08, rect.height * 0.5)
            return Path { p in
                p.move(to: CGPoint(x: rect.minX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX - notch, y: rect.midY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.minX + notch, y: rect.midY))
                p.closeSubpath()
            }
        case .heart:
            let w = rect.width, h = rect.height, x = rect.minX, y = rect.minY
            // Two round lobes (drawn over the top) meeting in a point at the bottom.
            let lobe = h * 0.27
            return Path { p in
                p.move(to: CGPoint(x: x + w * 0.5, y: y + h))
                p.addCurve(to: CGPoint(x: x, y: y + lobe),
                           control1: CGPoint(x: x + w * 0.42, y: y + h * 0.8),
                           control2: CGPoint(x: x, y: y + h * 0.55))
                p.addArc(center: CGPoint(x: x + w * 0.25, y: y + lobe), radius: w * 0.25,
                         startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                p.addArc(center: CGPoint(x: x + w * 0.75, y: y + lobe), radius: w * 0.25,
                         startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                p.addCurve(to: CGPoint(x: x + w * 0.5, y: y + h),
                           control1: CGPoint(x: x + w, y: y + h * 0.55),
                           control2: CGPoint(x: x + w * 0.58, y: y + h * 0.8))
                p.closeSubpath()
            }
        case .arch:
            // A temple-window arch: round top, straight sides.
            let radius = rect.width / 2
            return Path { p in
                p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
                p.addArc(center: CGPoint(x: rect.midX, y: rect.minY + radius), radius: radius,
                         startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                p.closeSubpath()
            }
        }
    }

    private static func star(in rect: CGRect, points: Int, innerRatio: CGFloat) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerX = rect.width / 2, outerY = rect.height / 2
        return Path { p in
            for index in 0..<(points * 2) {
                let angle = (Double(index) * .pi / Double(points)) - .pi / 2
                let ratio = index.isMultiple(of: 2) ? 1 : innerRatio
                let point = CGPoint(x: center.x + CGFloat(cos(angle)) * outerX * ratio,
                                    y: center.y + CGFloat(sin(angle)) * outerY * ratio)
                if index == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
            p.closeSubpath()
        }
    }
}
