import SwiftUI

struct ThermalGauge: View {
    let level: ThermalLevel
    let medianCelsius: Double?
    let currentCelsius: Double?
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
                    .padding(.top, 60)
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
        let angle = medianCelsius.flatMap { TemperatureScale.fraction(for: $0) }.map(ThermalDial.angle(at:))

        return ZStack {
            ThermalSweep(angle: ThermalDial.end)
                .stroke(dialColors, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .opacity(0.65)

            if let angle {
                ThermalSweep(angle: angle)
                    .stroke(dialColors, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                    .opacity(0.24)
                    .blur(radius: 5)
                ThermalSweep(angle: angle)
                    .stroke(dialColors, style: StrokeStyle(lineWidth: 7, lineCap: .round))
            }
            ThermalTicks(palette: palette)
            if let angle { marker(angle: angle) }
        }
        .animation(isOpen && !reduceMotion ? .easeInOut(duration: 0.5) : nil, value: angle)
    }

    private var dialColors: AngularGradient {
        AngularGradient(
            stops: dialColorStops,
            center: UnitPoint(x: 0.5, y: ThermalDial.centerY / ThermalDial.height),
            startAngle: .degrees(ThermalDial.end), endAngle: .degrees(ThermalDial.start)
        )
    }

    private var dialColorStops: [Gradient.Stop] {
        let bands = TemperatureScale.Band.allCases
        return bands.indices.reversed().flatMap { index -> [Gradient.Stop] in
            let band = bands[index]
            let upper = index + 1 < bands.count ? bands[index + 1].lowerBound : TemperatureScale.maximum
            let start = TemperatureScale.fraction(for: upper) ?? 1
            let end = TemperatureScale.fraction(for: band.lowerBound) ?? 0
            let color = palette.thermal(band.tint)
            return [.init(color: color, location: 1 - start), .init(color: color, location: 1 - end)]
        }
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
            HStack(spacing: 8) {
                VStack(spacing: 0) {
                    medianReadout
                    readingLabel("חציון")
                }
                .frame(width: 84)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("חציון טמפרטורת המעבד")
                .accessibilityValue(accessibleValue(medianCelsius))
                .accessibilityIdentifier("cpuTemperature")

                VStack(spacing: 2) {
                    Text(currentCelsius.map { "\(formattedCelsius($0))°C" } ?? "—")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                        .environment(\.layoutDirection, .leftToRight)
                    readingLabel("עכשיו")
                }
                .frame(width: 50)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("טמפרטורת המעבד עכשיו")
                .accessibilityValue(accessibleValue(currentCelsius))
                .accessibilityIdentifier("currentCPUTemperature")
            }
            .frame(height: 52)

            Text(level.title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(palette.thermal(level))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(palette.thermal(level).opacity(0.11), in: Capsule())
                .accessibilityLabel("עומס תרמי לפי macOS, \(level.title)")
                .accessibilityIdentifier("thermalState")

            colorDistance
                .frame(height: 12)
        }
    }

    private func readingLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(palette.muted)
    }

    @ViewBuilder
    private var medianReadout: some View {
        if let medianCelsius {
            let rounded = TemperatureScale.displayedCelsius(medianCelsius)
            let unit = Text("°C")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(palette.muted)
            let value = Text("\(digits(rounded))\u{2009}\(unit)")
            Group {
                if #available(macOS 14, *), !reduceMotion {
                    value
                        .contentTransition(.numericText(value: rounded))
                        .animation(.easeOut(duration: 0.28), value: rounded)
                } else {
                    value
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .environment(\.layoutDirection, .leftToRight)
        } else {
            Text("—")
                .font(.system(size: 36, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.muted)
        }
    }

    private func accessibleValue(_ celsius: Double?) -> String {
        guard let celsius else { return "לא זמינה" }
        return "\(formattedCelsius(celsius)) מעלות צלזיוס"
    }

    private func formattedCelsius(_ celsius: Double) -> String {
        TemperatureScale.displayedCelsius(celsius).formatted(.number.precision(.fractionLength(0...1)))
    }

    @ViewBuilder
    private var colorDistance: some View {
        if let celsius = medianCelsius, let next = TemperatureScale.nextBand(after: celsius) {
            let remaining = next.lowerBound - TemperatureScale.displayedCelsius(celsius)
            let degrees = remaining.formatted(.number.precision(.fractionLength(0...1)))
            HStack(spacing: 4) {
                Circle().fill(palette.thermal(next.tint)).frame(width: 4, height: 4)
                Text("עוד \u{2066}\(degrees)°\u{2069} ל\(next.title) בסולם")
                    .font(.system(size: 10, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(palette.muted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("עוד \(degrees) מעלות לצבע \(next.title) בסולם")
            .accessibilityIdentifier("temperatureColorDistance")
        } else if medianCelsius != nil {
            Text("אזור אדום בסולם")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.muted)
                .accessibilityIdentifier("temperatureColorDistance")
        }
    }

    private func digits(_ value: Double) -> Text {
        Text(value.formatted(.number.precision(.fractionLength(0...1))))
            .font(.system(size: 36, weight: .semibold, design: .rounded))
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

private extension TemperatureScale.Band {
    var tint: ThermalLevel {
        switch self {
        case .green: .nominal
        case .yellow: .fair
        case .orange: .serious
        case .red: .critical
        }
    }

    var title: String {
        switch self {
        case .green: "ירוק"
        case .yellow: "צהוב"
        case .orange: "כתום"
        case .red: "אדום"
        }
    }
}

private struct ThermalTicks: View {
    let palette: DashboardPalette

    var body: some View {
        Canvas { context, size in
            let center = ThermalDial.center(of: CGRect(origin: .zero, size: size))
            let intervals = 24
            for tick in 0...intervals {
                let angle = ThermalDial.angle(at: Double(tick) / Double(intervals))
                let major = tick.isMultiple(of: 6)
                var mark = Path()
                mark.move(to: ThermalDial.point(angle, radius: ThermalDial.radius - 11, center: center))
                mark.addLine(to: ThermalDial.point(angle, radius: ThermalDial.radius - (major ? 17 : 14), center: center))
                context.stroke(mark, with: .color(palette.rule.opacity(major ? 0.36 : 0.15)), lineWidth: 1)
            }

            for band in TemperatureScale.Band.allCases {
                let fraction = TemperatureScale.fraction(for: band.lowerBound) ?? 0
                let angle = ThermalDial.angle(at: fraction)
                if band != .green {
                    var divider = Path()
                    divider.move(to: ThermalDial.point(angle, radius: ThermalDial.radius - 5, center: center))
                    divider.addLine(to: ThermalDial.point(angle, radius: ThermalDial.radius + 6, center: center))
                    context.stroke(divider, with: .color(palette.surfaceTop), lineWidth: 2)
                }
                drawLabel(band.lowerBound, at: angle, color: palette.thermal(band.tint), center: center, in: context)
            }
            drawLabel(TemperatureScale.maximum, at: ThermalDial.end, color: palette.muted, center: center, in: context)
        }
        .allowsHitTesting(false)
    }

    private func drawLabel(_ value: Double, at angle: Double, color: Color, center: CGPoint,
                           in context: GraphicsContext) {
        var text = context.resolve(Text(verbatim: String(Int(value)))
            .font(.system(size: 9, weight: .semibold, design: .monospaced)))
        text.shading = .color(color)
        context.draw(text, at: ThermalDial.point(angle, radius: ThermalDial.radius + 19, center: center))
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
