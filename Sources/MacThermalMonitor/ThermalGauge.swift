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

    var body: some View {
        ZStack {
            if !opaque, let band {
                RadialGradient(colors: [palette.arc(band).opacity(0.24), .clear],
                               center: .center, startRadius: 0, endRadius: 108)
                    .frame(width: 216, height: 216)
            }

            // One continuous stroke keeps the round caps only at the two ends.
            Circle().trim(from: 0, to: 0.75)
                .stroke(gradient, style: StrokeStyle(lineWidth: 11.2, lineCap: .round))
                .frame(width: 140.8, height: 140.8)
                .rotationEffect(.degrees(135))
                .opacity(band == nil ? 0.2 : 1)

            if let band, let fraction = medianCelsius.flatMap(TemperatureScale.fraction(for:)) {
                Circle().fill(palette.arc(band))
                    .frame(width: 12, height: 12)
                    .shadow(color: palette.arc(band), radius: 4)
                    .overlay(Circle().fill(.white).frame(width: 4.8, height: 4.8))
                    .offset(x: 70.4)
                    .rotationEffect(.degrees(135 + fraction * 270))
                    .animation(motion, value: fraction)
            }

            centerReadout
        }
        .frame(width: 176, height: 174)
        .environment(\.layoutDirection, .leftToRight)
        .help(details)
        .accessibilityHint(details)
    }

    // A full revolution puts the gradient seam in the gap below the gauge.
    // Shift the middle colors with the display calibration, keeping both ends fixed.
    private var gradient: AngularGradient {
        let shift = (scale.boundary(.yellow) - 65) * 270 / (TemperatureScale.maximum - TemperatureScale.minimum)
        let spring = palette.scheme == .dark
            ? Color(red: 0.68, green: 0.91, blue: 0.55)
            : Color(red: 0.49, green: 0.70, blue: 0.25)
        return AngularGradient(stops: [
            .init(color: palette.arc(.green), location: 62 / 360),
            .init(color: spring, location: (119 + shift / 2) / 360),
            .init(color: palette.arc(.yellow), location: (176 + shift) / 360),
            .init(color: palette.arc(.orange), location: (229 + shift) / 360),
            .init(color: palette.arc(.red), location: 308 / 360)
        ], center: .center, startAngle: .degrees(-45), endAngle: .degrees(315))
    }

    private var centerReadout: some View {
        VStack(spacing: 2) {
            Group {
                if let medianCelsius, band != nil {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        MetricNumber(animatableData: medianCelsius) { value in
                            Text(formattedCelsius(value))
                        }
                        .monospacedDigit()
                        .animation(motion, value: medianCelsius)
                        Text("°C")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(palette.muted)
                    }
                } else {
                    Text("—").foregroundStyle(palette.muted)
                }
            }
            .font(.system(size: 45, weight: .bold, design: .rounded))
            .foregroundStyle(palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(width: 117, height: 47)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("טמפרטורת המעבד")
            .accessibilityValue(accessibleValue)
            .accessibilityIdentifier("cpuTemperature")

            Text("טמפרטורת מעבד")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(band.map { palette.thermal($0.tint) } ?? palette.muted)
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
