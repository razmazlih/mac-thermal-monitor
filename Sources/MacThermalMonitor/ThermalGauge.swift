import SwiftUI

struct ThermalGauge: View {
    let level: ThermalLevel

    private let scale: [ThermalLevel] = [.nominal, .fair, .serious, .critical]

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .top) {
                Canvas { context, size in
                    drawScale(in: context, size: size)
                }
                .frame(width: 260, height: 145)
                .accessibilityHidden(true)

                VStack(spacing: 5) {
                    Text(level.title)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(accent(for: level))
                        .accessibilityIdentifier("thermalState")
                    Text("עומס תרמי לפי macOS")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color(red: 0.62, green: 0.71, blue: 0.81))
                }
                .padding(.top, 72)
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 4) {
                ForEach(scale, id: \.self) { step in
                    VStack(spacing: 6) {
                        Capsule()
                            .fill(accent(for: step).opacity(step == level ? 1 : 0.34))
                            .frame(width: step == level ? 18 : 9, height: 3)
                        Text(step.title)
                            .font(.system(size: 10, weight: step == level ? .bold : .medium))
                            .foregroundStyle(step == level ? accent(for: step) : Color(red: 0.62, green: 0.71, blue: 0.81))
                            .lineLimit(1)
                    }
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(accent(for: step).opacity(step == level ? 0.10 : 0),
                                in: RoundedRectangle(cornerRadius: 7))
                }
            }
            .accessibilityHidden(true)
        }
    }

    private func accent(for level: ThermalLevel) -> Color {
        switch level {
        case .nominal: Color(red: 0.36, green: 0.94, blue: 0.75)
        case .fair: Color(red: 1, green: 0.84, blue: 0.43)
        case .serious: Color(red: 1, green: 0.60, blue: 0.37)
        case .critical: Color(red: 1, green: 0.43, blue: 0.52)
        case .unknown: Color(red: 0.76, green: 0.82, blue: 0.89)
        }
    }

    private func drawScale(in context: GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: 119)
        let radius: CGFloat = 103
        let step: Double = 49
        let firstAngle: Double = -188

        func point(_ angle: Double, radius: CGFloat) -> CGPoint {
            let radians = angle * .pi / 180
            return CGPoint(x: center.x + cos(radians) * radius, y: center.y + sin(radians) * radius)
        }

        for tick in 0...28 {
            let angle = firstAngle + Double(tick) * step / 7
            var mark = Path()
            mark.move(to: point(angle, radius: radius - 15))
            mark.addLine(to: point(angle, radius: radius - (tick.isMultiple(of: 7) ? 23 : 19)))
            context.stroke(mark, with: .color(.white.opacity(tick.isMultiple(of: 7) ? 0.26 : 0.12)), lineWidth: 1)
        }

        // Canvas coordinates are physical. The rightmost segment is the start of the RTL scale.
        for (index, stage) in scale.reversed().enumerated() {
            let start = firstAngle + Double(index) * step
            let tint = accent(for: stage)
            var arc = Path()
            arc.addArc(center: center, radius: radius, startAngle: .degrees(start + 3),
                       endAngle: .degrees(start + step - 3), clockwise: false)

            if stage == level {
                context.drawLayer { glow in
                    glow.addFilter(.blur(radius: 7))
                    glow.stroke(arc, with: .color(tint.opacity(0.65)), lineWidth: 12)
                }
            }
            context.stroke(arc, with: .color(tint.opacity(stage == level ? 1 : 0.32)),
                           style: StrokeStyle(lineWidth: 9, lineCap: .round))

            if stage == level {
                let position = point(start + step / 2, radius: radius + 14)
                let marker = CGRect(x: position.x - 2.5, y: position.y - 2.5, width: 5, height: 5)
                context.fill(Path(ellipseIn: marker), with: .color(tint))
            }
        }
    }
}
