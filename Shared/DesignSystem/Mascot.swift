import SwiftUI

/// The little guardian: a round amber sentinel with a hood, a plume and its own small shield.
struct Mascot: View {
    enum Mood { case happy, asleep, alert, party }

    var mood: Mood = .happy
    var showsShield = true

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 200
            context.translateBy(x: (size.width - 200 * scale) / 2, y: (size.height - 200 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            draw(in: &context)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext) {
        let ink = Color(hex: 0x3A2015)
        func ellipse(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)) }
        func stroke(_ path: Path, _ width: CGFloat, _ color: Color, _ context: inout GraphicsContext) {
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }

        context.fill(ellipse(100, 188, 104, 12), with: .color(.black.opacity(0.12)))

        // Feet
        for x in [78.0, 122.0] { context.fill(ellipse(x, 181, 34, 17), with: .color(Color(hex: 0x8F3D07))) }

        // Plume
        var plume = Path()
        plume.move(to: CGPoint(x: 98, y: 42))
        plume.addCurve(to: CGPoint(x: 140, y: 12), control1: CGPoint(x: 98, y: 14), control2: CGPoint(x: 118, y: 2))
        plume.addCurve(to: CGPoint(x: 108, y: 44), control1: CGPoint(x: 134, y: 26), control2: CGPoint(x: 126, y: 40))
        plume.closeSubpath()
        context.fill(plume, with: .linearGradient(Gradient(colors: [Color(hex: 0x3E8FE0), Color(hex: 0x1F5AA8)]),
                                                  startPoint: CGPoint(x: 130, y: 8), endPoint: CGPoint(x: 100, y: 44)))

        // Arms behind the body
        let lifted = mood == .party
        for side in [-1.0, 1.0] {
            var arm = Path()
            arm.move(to: CGPoint(x: 100 + side * 56, y: 122))
            arm.addQuadCurve(to: CGPoint(x: 100 + side * (lifted ? 86 : 74), y: lifted ? 74 : 150),
                             control: CGPoint(x: 100 + side * (lifted ? 84 : 82), y: lifted ? 108 : 128))
            stroke(arm, 19, Theme.flame, &context)
        }

        // Body and hood
        var body = Path()
        body.move(to: CGPoint(x: 100, y: 36))
        body.addCurve(to: CGPoint(x: 166, y: 116), control1: CGPoint(x: 142, y: 36), control2: CGPoint(x: 166, y: 74))
        body.addCurve(to: CGPoint(x: 100, y: 184), control1: CGPoint(x: 166, y: 162), control2: CGPoint(x: 140, y: 184))
        body.addCurve(to: CGPoint(x: 34, y: 116), control1: CGPoint(x: 60, y: 184), control2: CGPoint(x: 34, y: 162))
        body.addCurve(to: CGPoint(x: 100, y: 36), control1: CGPoint(x: 34, y: 74), control2: CGPoint(x: 58, y: 36))
        context.fill(body, with: .linearGradient(Gradient(colors: [Theme.amber, Theme.flame, Theme.ember]),
                                                 startPoint: CGPoint(x: 60, y: 36), endPoint: CGPoint(x: 140, y: 186)))

        // Face
        context.fill(ellipse(100, 98, 104, 78), with: .color(Color(hex: 0xFFF3DF)))
        for x in [64.0, 136.0] { context.fill(ellipse(x, 113, 17, 11), with: .color(Color(hex: 0xFF9E7A).opacity(0.75))) }

        switch mood {
        case .asleep:
            for x in [80.0, 120.0] {
                var lid = Path()
                lid.move(to: CGPoint(x: x - 10, y: 95))
                lid.addQuadCurve(to: CGPoint(x: x + 10, y: 95), control: CGPoint(x: x, y: 105))
                stroke(lid, 4.5, ink, &context)
            }
            context.fill(ellipse(100, 115, 9, 10), with: .color(ink))
            for (index, spot) in [(150.0, 48.0, 15.0), (168.0, 28.0, 20.0)].enumerated() {
                context.draw(Text(verbatim: "z").font(.system(size: spot.2 + 6, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hex: 0x5D8FD0).opacity(index == 0 ? 0.7 : 1)), at: CGPoint(x: spot.0, y: spot.1))
            }
        case .happy, .alert, .party:
            let wide: CGFloat = mood == .alert ? 21 : 17
            for x in [80.0, 120.0] {
                if mood == .party {
                    var eye = Path()
                    eye.move(to: CGPoint(x: x - 10, y: 100))
                    eye.addQuadCurve(to: CGPoint(x: x + 10, y: 100), control: CGPoint(x: x, y: 82))
                    stroke(eye, 5, ink, &context)
                } else {
                    context.fill(ellipse(x, 95, wide, wide * 1.2), with: .color(ink))
                    context.fill(ellipse(x + 3, 90, 6, 7), with: .color(.white))
                }
            }
            if mood == .alert {
                for side in [-1.0, 1.0] {
                    var brow = Path()
                    // Raised in the middle: attentive, never cross.
                    brow.move(to: CGPoint(x: 100 + side * 13, y: 70))
                    brow.addLine(to: CGPoint(x: 100 + side * 28, y: 75))
                    stroke(brow, 4, ink, &context)
                }
                stroke(Path { $0.move(to: CGPoint(x: 91, y: 115)); $0.addQuadCurve(to: CGPoint(x: 109, y: 115), control: CGPoint(x: 100, y: 120)) }, 4.5, ink, &context)
            } else {
                var smile = Path()
                smile.move(to: CGPoint(x: 86, y: 109))
                smile.addQuadCurve(to: CGPoint(x: 114, y: 109), control: CGPoint(x: 100, y: mood == .party ? 136 : 126))
                if mood == .party {
                    smile.closeSubpath()
                    context.fill(smile, with: .color(ink))
                } else {
                    stroke(smile, 4.5, ink, &context)
                }
            }
        }

        // Small shield in front
        guard showsShield else { return }
        let shield = ShieldShape().path(in: CGRect(x: 79, y: 137, width: 42, height: 46))
        context.fill(shield, with: .color(Theme.cream))
        context.fill(ShieldShape().path(in: CGRect(x: 84, y: 142.5, width: 32, height: 35)), with: .color(Color(hex: 0x1F5AA8)))
        context.fill(FamilyGlyph().path(in: CGRect(x: 90, y: 149, width: 20, height: 20)), with: .color(Theme.cream))
    }
}
