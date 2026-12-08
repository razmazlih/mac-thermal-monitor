import SwiftUI

struct ThermalGauge: View {
    let level: ThermalLevel
    let celsius: Double?
    let isOpen: Bool
    let palette: DashboardPalette

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var previewLevel: ThermalLevel?

    private let scale: [ThermalLevel] = [.nominal, .fair, .serious, .critical]

    var body: some View {
        VStack(spacing: 9) {
            ZStack(alignment: .top) {
                dial
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(width: 264, height: ThermalDial.height)
                    .help("הצבעים מלווים את סולם המעלות. macOS קובעת את דרגת העומס התרמי בנפרד.")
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
                          tint: palette.thermal(previewLevel ?? level))
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.26), value: level)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: previewLevel)
        .onChange(of: level) { _ in previewLevel = nil }
    }

    private var dial: some View {
        let angle = celsius.flatMap { TemperatureScale.fraction(for: $0) }.map(ThermalDial.angle(at:))

        return ZStack {
            ThermalSweep(angle: ThermalDial.end)
                .stroke(dialColors, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .opacity(0.65)
            ThermalTicks(rule: palette.rule, label: palette.muted)

            if let angle {
                ThermalSweep(angle: angle)
                    .stroke(dialColors, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                    .opacity(0.24)
                    .blur(radius: 5)
                ThermalSweep(angle: angle)
                    .stroke(dialColors, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                marker(angle: angle)
            }
        }
        .animation(isOpen && !reduceMotion ? .easeInOut(duration: 0.5) : nil, value: angle)
    }

    private var dialColors: AngularGradient {
        AngularGradient(
            stops: [
                .init(color: palette.thermal(.critical), location: 0),
                .init(color: palette.thermal(.critical), location: 0.14),
                .init(color: palette.thermal(.serious), location: 0.23),
                .init(color: palette.thermal(.serious), location: 0.30),
                .init(color: palette.thermal(.fair), location: 0.39),
                .init(color: palette.thermal(.fair), location: 0.48),
                .init(color: palette.thermal(.nominal), location: 0.59),
                .init(color: palette.thermal(.nominal), location: 1)
            ],
            center: UnitPoint(x: 0.5, y: ThermalDial.centerY / ThermalDial.height),
            startAngle: .degrees(ThermalDial.end), endAngle: .degrees(ThermalDial.start)
        )
    }

    @ViewBuilder
    private func marker(angle: Double) -> some View {
        let pulseTime = 3.2
        let pulseEnabled = isOpen && !reduceMotion && !level.isHot
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !pulseEnabled)) { timeline in
            let cycle = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: pulseTime)
            let pulse = (1 - cos(cycle / pulseTime * 2 * .pi)) / 2
            ThermalMarker(angle: angle, diameter: 13 + pulse * 7)
                .stroke(palette.rule.opacity(0.34 - 0.22 * pulse), lineWidth: 1)
        }
        .opacity(reduceMotion || level.isHot ? 0 : 1)
        ThermalMarker(angle: angle, diameter: 11).fill(palette.ink)
        ThermalMarker(angle: angle, diameter: 6).fill(palette.surfaceTop)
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
                            .foregroundStyle(palette.muted)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("טמפרטורת המעבד, \(Int(rounded)) מעלות צלזיוס")
                } else {
                    Text("—")
                        .font(.system(size: 39, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.muted)
                        .accessibilityLabel("טמפרטורת המעבד אינה זמינה")
                }
            }
            .frame(height: 45)
            .accessibilityIdentifier("cpuTemperature")

            Text(celsius == nil ? "חיישני מעבד לא זמינים" : "טמפרטורת המעבד")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.muted)

            Text(level.title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(palette.thermal(level))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(palette.thermal(level).opacity(0.11), in: Capsule())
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
                    .fill(palette.thermal(step).opacity(step == level ? 1 : 0.5))
                    .frame(width: step == level ? 17 : 8, height: 3)
                Text(step.title)
                    .font(.system(size: 10, weight: selected ? .bold : .medium))
                    .foregroundStyle(selected ? palette.thermal(step) : palette.muted)
                    .lineLimit(1)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .background(palette.thermal(step).opacity(selected ? 0.10 : 0.027),
                        in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(palette.thermal(step).opacity(selected ? 0.27 : 0.07))
            }
        }
        .buttonStyle(ThermalLevelButtonStyle(reduceMotion: reduceMotion, palette: palette))
        .help("המלצת Apple למצב \(step.title)")
        .accessibilityLabel("המלצת Apple למצב \(step.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("thermalAdvice.\(step.rawValue)")
    }

}

private struct ThermalLevelButtonStyle: ButtonStyle {
    let reduceMotion: Bool
    let palette: DashboardPalette
    @State private var hovering = false
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(palette.controlHover.opacity(hovering ? 1 : 0), in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7).strokeBorder(palette.focusRing.opacity(focused ? 0.7 : 0))
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hovering)
            .onHover { hovering = $0 }
    }
}

private enum ThermalDial {
    // The cold end is on the right in the Hebrew layout.
    static let start = 8.0
    static let end = -188.0
    static let radius: CGFloat = 102
    static let height: CGFloat = 156
    static let centerY: CGFloat = 127

    static func center(of rect: CGRect) -> CGPoint {
        CGPoint(x: rect.midX, y: rect.minY + centerY)
    }

    static func angle(at fraction: Double) -> Double {
        start + (end - start) * fraction
    }

    static func point(_ angle: Double, radius: CGFloat, center: CGPoint) -> CGPoint {
        let radians = angle * .pi / 180
        return CGPoint(x: center.x + cos(radians) * radius, y: center.y + sin(radians) * radius)
    }
}

private struct ThermalTicks: View {
    let rule: Color
    let label: Color

    var body: some View {
        Canvas { context, size in
            let center = ThermalDial.center(of: CGRect(origin: .zero, size: size))
            let intervals = 24
            for tick in 0...intervals {
                let major = tick.isMultiple(of: 6)
                let fraction = Double(tick) / Double(intervals)
                let angle = ThermalDial.angle(at: fraction)
                var mark = Path()
                mark.move(to: ThermalDial.point(angle, radius: ThermalDial.radius - 11, center: center))
                mark.addLine(to: ThermalDial.point(angle, radius: ThermalDial.radius - (major ? 17 : 14), center: center))
                context.stroke(mark, with: .color(rule.opacity(major ? 0.40 : 0.15)), lineWidth: 1)
                if major {
                    let value = Int(TemperatureScale.minimum + (TemperatureScale.maximum - TemperatureScale.minimum) * fraction)
                    var text = context.resolve(Text(verbatim: String(value))
                        .font(.system(size: 9, weight: .medium, design: .monospaced)))
                    text.shading = .color(label)
                    context.draw(text, at: ThermalDial.point(angle, radius: ThermalDial.radius + 19, center: center))
                }
            }
        }
    }
}

private struct ThermalSweep: Shape {
    var angle: Double

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard angle < ThermalDial.start else { return Path() }
        var arc = Path()
        arc.addArc(center: ThermalDial.center(of: rect), radius: ThermalDial.radius, startAngle: .degrees(ThermalDial.start),
                   endAngle: .degrees(angle), clockwise: true)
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
        let position = ThermalDial.point(angle, radius: ThermalDial.radius, center: ThermalDial.center(of: rect))
        return Path(ellipseIn: CGRect(x: position.x - diameter / 2, y: position.y - diameter / 2,
                                     width: diameter, height: diameter))
    }
}
