import SwiftUI

/// The outline of the brand: a soft shield, wide at the shoulders.
struct ShieldShape: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: point(0.5, 0))
        path.addCurve(to: point(0.94, 0.15), control1: point(0.62, 0.09), control2: point(0.78, 0.14))
        path.addCurve(to: point(1, 0.22), control1: point(0.98, 0.155), control2: point(1, 0.18))
        path.addCurve(to: point(0.5, 1), control1: point(1.01, 0.62), control2: point(0.82, 0.88))
        path.addCurve(to: point(0, 0.22), control1: point(0.18, 0.88), control2: point(-0.01, 0.62))
        path.addCurve(to: point(0.06, 0.15), control1: point(0, 0.18), control2: point(0.02, 0.155))
        path.addCurve(to: point(0.5, 0), control1: point(0.22, 0.14), control2: point(0.38, 0.09))
        path.closeSubpath()
        return path
    }
}

/// The filled mark. The big and the small dot stand for a grown-up and a child under the same roof.
struct ShieldMark: View {
    var fill = 1.0

    var body: some View {
        GeometryReader { proxy in
            let side = proxy.size.width
            ZStack {
                ShieldShape().fill(Theme.brandGradient).opacity(fill)
                ShieldShape().fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center)).opacity(fill)
                FamilyGlyph().fill(Theme.cream).frame(width: side * 0.62, height: side * 0.62).offset(y: side * 0.02).opacity(fill)
            }
        }
        .aspectRatio(0.88, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct FamilyGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGRect {
            CGRect(x: rect.minX + (x - r) * rect.width, y: rect.minY + (y - r) * rect.height, width: 2 * r * rect.width, height: 2 * r * rect.height)
        }
        func body(_ x: CGFloat, _ top: CGFloat, _ half: CGFloat, _ bottom: CGFloat) -> Path {
            let frame = CGRect(x: rect.minX + (x - half) * rect.width, y: rect.minY + top * rect.height,
                               width: 2 * half * rect.width, height: (bottom - top) * rect.height)
            return Path(UnevenRoundedRectangle(topLeadingRadius: frame.width / 2, bottomLeadingRadius: frame.width * 0.22,
                                               bottomTrailingRadius: frame.width * 0.22, topTrailingRadius: frame.width / 2).path(in: frame).cgPath)
        }
        var path = Path()
        path.addEllipse(in: circle(0.34, 0.22, 0.155))
        path.addPath(body(0.34, 0.42, 0.23, 0.9))
        path.addEllipse(in: circle(0.76, 0.46, 0.115))
        path.addPath(body(0.76, 0.61, 0.165, 0.9))
        return path
    }
}
