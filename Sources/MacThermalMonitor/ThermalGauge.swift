import SwiftUI

struct ThermalGauge: View {
    let medianCelsius: Double?
    let isOpen: Bool
    let palette: DashboardPalette
    let comparison: ThermalComparison

    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var scale: TemperatureScale { comparison.scale }
    private var band: TemperatureScale.Band? { scale.band(for: medianCelsius) }
    private var motion: Animation? { MetricNumber.motion(isOpen: isOpen, reduceMotion: reduceMotion) }
    private var dark: Bool { palette.scheme == .dark }

    private let center = CGPoint(x: 153, y: 119)
    private let radius: CGFloat = 96
    private let halfSweep = 101.0

    var body: some View {
        ZStack {
            if !opaque, band != nil {
                // A continuous falloff avoids a duplicate arc when a renderer skips blur.
                gradient
                    .mask(RadialGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .white.opacity(0.35), location: 0.25),
                        .init(color: .white, location: 0.5),
                        .init(color: .white.opacity(0.35), location: 0.75),
                        .init(color: .clear, location: 1)
                    ], center: UnitPoint(x: 0.5, y: center.y / 164),
                       startRadius: radius - 48, endRadius: radius + 48))
                    .mask(LinearGradient(colors: [.clear, .white, .white, .clear],
                                         startPoint: .top, endPoint: .bottom))
                    .opacity(dark ? 0.12 : 0.1)
            }
            ticks(major: false)
            ticks(major: true)
            gradient.mask(arc)
                .opacity(band == nil ? 0.2 : 1)

            if let fraction = medianCelsius.flatMap(TemperatureScale.fraction(for:)) {
                Circle().fill(palette.rgb(0x1a2330).opacity(0.85))
                    .frame(width: 14.4, height: 14.4)
                    .overlay(Circle().fill(.white).frame(width: 11.6, height: 11.6))
                    .offset(y: -radius)
                    .rotationEffect(.degrees((2 * fraction - 1) * halfSweep))
                    .animation(motion, value: fraction)
                    .position(center)
            }

            centerReadout
                .position(x: center.x, y: 98)
        }
        .frame(width: 306, height: 164)
        .environment(\.layoutDirection, .leftToRight)
        .help(details)
        .accessibilityHint(details)
    }

    // Each stop uses the same angle as the marker at that temperature.
    private var gradient: AngularGradient {
        AngularGradient(stops: [
            .init(color: palette.rgb(dark ? 0x42e7c9 : 0x00b799), location: 0),
            .init(color: palette.rgb(dark ? 0xaff1a2 : 0x88c954), location: scale.position(of: .yellow) / 2),
            .init(color: palette.rgb(dark ? 0xffe08b : 0xffb22e), location: scale.position(of: .yellow)),
            .init(color: palette.rgb(0xff945c), location: scale.position(of: .orange)),
            .init(color: palette.rgb(dark ? 0xff637e : 0xea3867), location: scale.position(of: .red))
        ], center: UnitPoint(x: 0.5, y: center.y / 164),
           startAngle: .degrees(-90 - halfSweep), endAngle: .degrees(-90 + halfSweep))
    }

    private var arc: some View {
        Path { path in
            path.addArc(center: center, radius: radius, startAngle: .degrees(-90 - halfSweep),
                        endAngle: .degrees(-90 + halfSweep), clockwise: false)
        }
        .stroke(style: StrokeStyle(lineWidth: 7, lineCap: .round))
    }

    private func ticks(major: Bool) -> some View {
        Path { path in
            for index in -20...20 where index.isMultiple(of: 5) == major {
                let angle = Double(index) / 20 * halfSweep * .pi / 180
                func point(_ distance: CGFloat) -> CGPoint {
                    CGPoint(x: center.x + distance * sin(angle), y: center.y - distance * cos(angle))
                }
                path.move(to: point(radius + 10))
                path.addLine(to: point(radius + (major ? 16 : 13)))
            }
        }
        .stroke(palette.rgb(dark ? 0xe1e7ff : 0x263856).opacity(major ? 0.44 : 0.17),
                style: StrokeStyle(lineWidth: major ? 1.3 : 1, lineCap: .round))
    }

    private var centerReadout: some View {
        VStack(spacing: -1) {
            HStack(spacing: 2) {
                // Reserve three tabular digits, keeping the units and ones column stationary.
                Group {
                    if let medianCelsius, band != nil {
                        MetricNumber(animatableData: medianCelsius) { value in
                            Text(formattedCelsius(value)).tracking(-2.6)
                        }
                        .animation(motion, value: medianCelsius)
                    } else {
                        Text("—").foregroundStyle(palette.muted)
                    }
                }
                .font(.system(size: 54, weight: .semibold).monospacedDigit())
                .frame(width: 100, alignment: .trailing)
                Text("°C")
                    .font(.system(size: 23, weight: .medium))
                    .tracking(-0.8)
                    .offset(y: -11)
            }
            .foregroundStyle(palette.ink)
            .lineLimit(1)
            .frame(height: 63)
            .offset(x: -8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("טמפרטורת המעבד")
            .accessibilityValue(accessibleValue)
            .accessibilityIdentifier("cpuTemperature")

            Text("טמפרטורת מעבד")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(palette.muted)
                .accessibilityHidden(true)
        }
    }

    private var details: String {
        guard let medianCelsius, band != nil else { return "אין קריאה זמינה" }
        guard let next = scale.nextBand(after: medianCelsius) else { return "הטווח העליון בסולם" }
        let remaining = scale.boundary(next) - TemperatureScale.displayedCelsius(medianCelsius)
        return "עוד \(remaining.formatted(.number.precision(.fractionLength(0))))° לטווח ה\(next.rangeTitle) (\(Int(scale.boundary(next)))°)"
    }

    private var accessibleValue: String {
        guard let medianCelsius, band != nil else { return "לא זמינה" }
        return "\(formattedCelsius(medianCelsius)) מעלות צלזיוס, \(scale.badge(for: medianCelsius))"
    }

    private func formattedCelsius(_ celsius: Double) -> String {
        TemperatureScale.displayedCelsius(celsius).formatted(.number.precision(.fractionLength(0)))
    }
}
