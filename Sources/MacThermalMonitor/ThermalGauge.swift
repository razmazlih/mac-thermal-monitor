import SwiftUI

struct ThermalGauge: View {
    let level: ThermalLevel
    let medianCelsius: Double?
    let isOpen: Bool
    let palette: DashboardPalette

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let comparison: ThermalComparison
    private var scale: TemperatureScale { comparison.scale }
    private var cpuBand: TemperatureScale.Band? { scale.band(for: medianCelsius) }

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

            // Keep the popover height steady while its first reading arrives.
            Text(comparison.caption)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .foregroundStyle(comparison.sustained ? palette.thermal(.serious) : palette.muted)
                .opacity(medianCelsius == nil ? 0 : 1)
                .accessibilityHidden(medianCelsius == nil)
                .accessibilityIdentifier("thermalComparison")
            ThermalAdvice(level: level, tint: palette.thermal(level))
        }
    }

    private var dial: some View {
        let angle = medianCelsius.flatMap { TemperatureScale.fraction(for: $0) }.map(ThermalDial.angle(at:))

        return ZStack {
            ThermalSweep()
                .stroke(dialColors, style: StrokeStyle(lineWidth: 8, lineCap: .round))
            ThermalTicks(scale: scale, palette: palette)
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
            let upper = index + 1 < bands.count ? scale.boundary(bands[index + 1]) : TemperatureScale.maximum
            let start = TemperatureScale.fraction(for: upper) ?? 1
            let end = TemperatureScale.fraction(for: scale.boundary(band)) ?? 0
            let color = palette.arc(band)
            return [.init(color: color, location: 1 - start), .init(color: color, location: 1 - end)]
        }
    }

    @ViewBuilder
    private func marker(angle: Double) -> some View {
        ThermalMarker(angle: angle, diameter: 13)
            .fill(cpuBand.map { palette.thermal($0.tint) } ?? palette.muted)
        ThermalMarker(angle: angle, diameter: 9).stroke(palette.surfaceTop, lineWidth: 2)
    }

    private var readout: some View {
        VStack(spacing: 3) {
            medianReadout
                .frame(height: 52)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("טמפרטורת המעבד")
                .accessibilityValue(accessibleValue(medianCelsius))
                .accessibilityIdentifier("cpuTemperature")

            let tint = cpuBand.map { palette.thermal($0.tint) } ?? palette.muted
            HStack(spacing: 5) {
                if cpuBand != nil { Circle().frame(width: 6, height: 6) }
                Text(scale.badge(for: medianCelsius))
                    .font(.system(size: 12, weight: .bold))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 11)
            .padding(.vertical, 4)
            .background((cpuBand.map { palette.arc($0) } ?? tint).opacity(0.17), in: Capsule())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("cpuTemperatureBand")

            colorDistance
                .frame(height: 12)
        }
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
                .font(.system(size: 38, weight: .semibold, design: .rounded))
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
        if let celsius = medianCelsius, let next = scale.nextBand(after: celsius) {
            let remaining = scale.boundary(next) - TemperatureScale.displayedCelsius(celsius)
            let degrees = remaining.formatted(.number.precision(.fractionLength(0...1)))
            Text("עוד \u{2066}\(degrees)°\u{2069} לטווח ה\(next.rangeTitle)")
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(palette.muted)
                .accessibilityLabel("עוד \(degrees) מעלות לטווח ה\(next.rangeTitle)")
                .accessibilityIdentifier("temperatureColorDistance")
        } else if medianCelsius != nil {
            Text("הטווח העליון בסולם")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.muted)
                .accessibilityIdentifier("temperatureColorDistance")
        }
    }

    private func digits(_ value: Double) -> Text {
        Text(value.formatted(.number.precision(.fractionLength(0...1))))
            .font(.system(size: 38, weight: .semibold, design: .rounded))
            .monospacedDigit()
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
        return CGPoint(x: center.x + CGFloat(Darwin.cos(radians)) * radius, y: center.y + CGFloat(Darwin.sin(radians)) * radius)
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
}

private struct ThermalTicks: View {
    let scale: TemperatureScale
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
                let fraction = TemperatureScale.fraction(for: scale.boundary(band)) ?? 0
                let angle = ThermalDial.angle(at: fraction)
                if band != .green {
                    var divider = Path()
                    divider.move(to: ThermalDial.point(angle, radius: ThermalDial.radius - 5, center: center))
                    divider.addLine(to: ThermalDial.point(angle, radius: ThermalDial.radius + 6, center: center))
                    context.stroke(divider, with: .color(palette.surfaceTop), lineWidth: 2)
                }
                drawLabel(scale.boundary(band), at: angle, color: palette.thermal(band.tint), center: center, in: context)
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
    func path(in rect: CGRect) -> Path {
        var arc = Path()
        arc.addArc(center: ThermalDial.center(of: rect), radius: ThermalDial.radius, startAngle: .degrees(ThermalDial.start),
                   endAngle: .degrees(ThermalDial.end), clockwise: true)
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
