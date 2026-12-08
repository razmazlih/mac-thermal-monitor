import SwiftUI

struct ThermalGauge: View {
    let level: ThermalLevel
    let celsius: Double?
    let isOpen: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var previewLevel: ThermalLevel?

    private let scale: [ThermalLevel] = [.nominal, .fair, .serious, .critical]
    private let slate = Color(red: 0.62, green: 0.71, blue: 0.81)

    var body: some View {
        VStack(spacing: 9) {
            ZStack(alignment: .top) {
                dial
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(width: 264, height: 156)
                    .accessibilityHidden(true)
                readout
                    .padding(.top, 54)
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 4) {
                ForEach(scale, id: \.self) { step in
                    levelButton(step)
                }
            }

            ThermalAdvice(level: previewLevel ?? level, isPreview: previewLevel != nil,
                          tint: accent(for: previewLevel ?? level))
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.26), value: level)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: previewLevel)
        .onChange(of: level) { _ in previewLevel = nil }
        .onChange(of: isOpen) { open in
            if !open { previewLevel = nil }
        }
    }

    private var dial: some View {
        ZStack {
            ThermalTicks()

            // The rightmost segment is the start of the RTL scale.
            ForEach(Array(scale.reversed().enumerated()), id: \.element) { index, stage in
                let arc = ThermalArc(index: index)
                let tint = accent(for: stage)
                Canvas { context, size in
                    context.drawLayer { glow in
                        glow.addFilter(.blur(radius: 7))
                        glow.stroke(arc.path(in: CGRect(origin: .zero, size: size)),
                                    with: .color(tint.opacity(0.70)),
                                    style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    }
                }
                .opacity(level == stage ? 1 : 0)
                arc.stroke(tint.opacity(level == stage ? 1 : 0.30),
                           style: StrokeStyle(lineWidth: 8, lineCap: .round))
            }

            if let rank = level.severity {
                let angle = ThermalDial.start + (3.5 - Double(rank)) * ThermalDial.step
                marker(angle: angle, tint: accent(for: level))
            }
        }
    }

    @ViewBuilder
    private func marker(angle: Double, tint: Color) -> some View {
        if isOpen && !reduceMotion && !level.isHot {
            let pulseTime: Double = 3.2
            TimelineView(.animation(minimumInterval: 1.0 / 15)) { timeline in
                let cycle = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: pulseTime)
                let pulse = (1 - cos(cycle / pulseTime * 2 * .pi)) / 2
                ThermalMarker(angle: angle, diameter: 8 + pulse * 6)
                    .stroke(tint.opacity(0.30 - 0.2 * pulse), lineWidth: 1)
            }
        }
        ThermalMarker(angle: angle, diameter: 5.5).fill(tint)
    }

    private var readout: some View {
        VStack(spacing: 3) {
            Group {
                if let celsius {
                    let rounded = celsius.rounded()
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        if #available(macOS 14, *), !reduceMotion {
                            digits(rounded)
                                .contentTransition(.numericText(value: rounded))
                                .animation(.easeOut(duration: 0.28), value: rounded)
                        } else {
                            digits(rounded)
                        }
                        Text("°C")
                            .font(.system(size: 19, weight: .semibold, design: .rounded))
                            .foregroundStyle(slate)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("טמפרטורת המעבד, \(Int(rounded)) מעלות צלזיוס")
                } else {
                    Text("—")
                        .font(.system(size: 39, weight: .semibold, design: .rounded))
                        .foregroundStyle(slate)
                        .accessibilityLabel("טמפרטורת המעבד אינה זמינה")
                }
            }
            .frame(height: 45)
            .accessibilityIdentifier("cpuTemperature")

            Text(celsius == nil ? "חיישני מעבד לא זמינים" : "טמפרטורת המעבד")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(slate)

            Text(level.title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(accent(for: level))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(accent(for: level).opacity(0.11), in: Capsule())
                .accessibilityLabel("עומס תרמי לפי macOS, \(level.title)")
                .accessibilityIdentifier("thermalState")
        }
    }

    private func digits(_ value: Double) -> Text {
        Text(value.formatted(.number.precision(.fractionLength(0))))
            .font(.system(size: 45, weight: .semibold, design: .rounded))
            .monospacedDigit()
    }

    private func levelButton(_ step: ThermalLevel) -> some View {
        let selected = step == (previewLevel ?? level)
        return Button {
            previewLevel = step == level || step == previewLevel ? nil : step
        } label: {
            VStack(spacing: 5) {
                Capsule()
                    .fill(accent(for: step).opacity(step == level ? 1 : 0.5))
                    .frame(width: step == level ? 17 : 8, height: 3)
                Text(step.title)
                    .font(.system(size: 10, weight: selected ? .bold : .medium))
                    .foregroundStyle(selected ? accent(for: step) : slate)
                    .lineLimit(1)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .background(accent(for: step).opacity(selected ? 0.10 : 0.027),
                        in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(accent(for: step).opacity(selected ? 0.27 : 0.07))
            }
        }
        .buttonStyle(ThermalLevelButtonStyle(reduceMotion: reduceMotion))
        .help("המלצת Apple למצב \(step.title)")
        .accessibilityLabel("המלצת Apple למצב \(step.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("thermalAdvice.\(step.rawValue)")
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
}

private struct ThermalLevelButtonStyle: ButtonStyle {
    let reduceMotion: Bool
    @State private var hovering = false
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.white.opacity(hovering ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(focused ? 0.7 : 0))
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hovering)
            .onHover { hovering = $0 }
    }
}

private enum ThermalDial {
    static let start: Double = -188
    static let step: Double = 49
    static let radius: CGFloat = 106

    static func center(of rect: CGRect) -> CGPoint {
        CGPoint(x: rect.midX, y: rect.minY + 125)
    }

    static func point(_ angle: Double, radius: CGFloat, center: CGPoint) -> CGPoint {
        let radians = angle * .pi / 180
        return CGPoint(x: center.x + cos(radians) * radius, y: center.y + sin(radians) * radius)
    }
}

private struct ThermalTicks: View {
    var body: some View {
        Canvas { context, size in
            let center = ThermalDial.center(of: CGRect(origin: .zero, size: size))
            for tick in 0...28 {
                let major = tick.isMultiple(of: 7)
                let angle = ThermalDial.start + Double(tick) * ThermalDial.step / 7
                var mark = Path()
                mark.move(to: ThermalDial.point(angle, radius: ThermalDial.radius - 14, center: center))
                mark.addLine(to: ThermalDial.point(angle, radius: ThermalDial.radius - (major ? 22 : 18), center: center))
                context.stroke(mark, with: .color(.white.opacity(major ? 0.25 : 0.11)), lineWidth: 1)
            }
        }
    }
}

private struct ThermalArc: Shape {
    let index: Int

    func path(in rect: CGRect) -> Path {
        let start = ThermalDial.start + Double(index) * ThermalDial.step
        var arc = Path()
        arc.addArc(center: ThermalDial.center(of: rect), radius: ThermalDial.radius,
                   startAngle: .degrees(start + 3), endAngle: .degrees(start + ThermalDial.step - 3),
                   clockwise: false)
        return arc
    }
}

private struct ThermalMarker: Shape {
    var angle: Double
    let diameter: Double

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let position = ThermalDial.point(angle, radius: ThermalDial.radius + 13, center: ThermalDial.center(of: rect))
        return Path(ellipseIn: CGRect(x: position.x - diameter / 2, y: position.y - diameter / 2,
                                     width: diameter, height: diameter))
    }
}
