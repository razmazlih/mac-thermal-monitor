import SwiftUI

/// A modern 3/4 radial gauge: a colored band ring (low→critical) with a glowing
/// value dot, a calibrated baseline tick, and a centered temperature readout.
struct ThermalGauge: View {
    let medianCelsius: Double?
    let isOpen: Bool
    let palette: DashboardPalette

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let comparison: ThermalComparison
    private var scale: TemperatureScale { comparison.scale }
    private var cpuBand: TemperatureScale.Band? { scale.band(for: medianCelsius) }

    var body: some View {
        let tint = cpuBand.map { palette.thermal($0.tint) } ?? palette.muted
        ZStack {
            RadialGauge(
                bands: bandArcs,
                fraction: medianCelsius.flatMap(TemperatureScale.fraction(for:)),
                reference: comparison.reference.flatMap(TemperatureScale.fraction(for:)),
                tint: tint,
                dimmed: medianCelsius == nil,
                isOpen: isOpen,
                reduceMotion: reduceMotion
            )
            .frame(width: 96, height: 96)

            centerReadout(tint: tint)
                .frame(width: 80, height: 80)
        }
        .help(details)
        .accessibilityHint(details)
    }

    // Four temperature bands, positioned exactly like the old flat track so the
    // calibrated (shifted) scale still governs where each color begins.
    private var bandArcs: [RadialGauge.BandArc] {
        let all = TemperatureScale.Band.allCases
        return all.enumerated().map { (i, band) in
            let lower = scale.boundary(band)
            let upper = i + 1 < all.count ? scale.boundary(all[i + 1]) : TemperatureScale.maximum
            return RadialGauge.BandArc(
                id: band,
                from: TemperatureScale.fraction(for: lower) ?? 0,
                to: TemperatureScale.fraction(for: upper) ?? 1,
                color: palette.arc(band))
        }
    }

    @ViewBuilder
    private func centerReadout(tint: Color) -> some View {
        VStack(spacing: 1) {
            if let medianCelsius {
                MetricNumber(animatableData: medianCelsius) { value in
                    Text("\(digits(value))\u{2009}°C")
                }
                .animation(MetricNumber.motion(isOpen: isOpen, reduceMotion: reduceMotion), value: medianCelsius)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityLabel("טמפרטורת המעבד")
                .accessibilityValue(accessibleValue(medianCelsius))
                .accessibilityIdentifier("cpuTemperature")
            } else {
                Text("—")
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.muted)
                    .accessibilityLabel("טמפרטורת המעבד")
                    .accessibilityValue("לא זמינה")
                    .accessibilityIdentifier("cpuTemperature")
            }
            Text("מעבד · " + scale.badge(for: medianCelsius))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityIdentifier("cpuTemperatureBand")
        }
    }

    private var details: String {
        guard let medianCelsius else { return "אין קריאה זמינה" }
        guard let next = scale.nextBand(after: medianCelsius) else { return "הטווח העליון בסולם" }
        let remaining = scale.boundary(next) - TemperatureScale.displayedCelsius(medianCelsius)
        return "עוד \(remaining.formatted(.number.precision(.fractionLength(0))))° לטווח ה\(next.rangeTitle) (\(Int(scale.boundary(next))))°)"
    }

    private func accessibleValue(_ celsius: Double?) -> String {
        guard let celsius else { return "לא זמינה" }
        return "\(formattedCelsius(celsius)) מעלות צלזיוס"
    }

    private func formattedCelsius(_ celsius: Double) -> String {
        TemperatureScale.displayedCelsius(celsius).formatted(.number.precision(.fractionLength(0)))
    }

    private func digits(_ value: Double) -> Text {
        Text(formattedCelsius(value))
            .font(.system(size: 38, weight: .bold, design: .rounded))
            .monospacedDigit()
    }
}

// A single arc of the gauge ring, drawn from a low fraction to a high fraction.
// Centered on the view's rect so the dot and the ring share one geometry.
private struct ArcSegment: Shape {
    let from: Double
    let to: Double
    let radius: Double

    // 225°..495° (a 270° sweep) with the opening at the bottom.
    private func point(_ fraction: Double, _ rect: CGRect) -> CGPoint {
        let deg = (225 + fraction * 270) * .pi / 180
        return CGPoint(x: rect.midX + radius * sin(deg), y: rect.midY - radius * cos(deg))
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        var first = true
        var f = from
        let step = 1.0 / 240.0
        while f < to {
            let p = point(f, rect)
            if first { path.move(to: p); first = false } else { path.addLine(to: p) }
            f += step
        }
        path.addLine(to: point(to, rect))
        return path
    }
}

private struct RadialGauge: View {
    struct BandArc: Identifiable {
        let id: TemperatureScale.Band
        let from: Double
        let to: Double
        let color: Color
    }

    let bands: [BandArc]
    let fraction: Double?
    let reference: Double?
    let tint: Color
    let dimmed: Bool
    let isOpen: Bool
    let reduceMotion: Bool

    private let lineWidth: Double = 9
    private var ringRadius: Double { 42 }

    var body: some View {
        ZStack {
            ArcSegment(from: 0, to: 1, radius: ringRadius)
                .stroke(Color.secondary.opacity(0.12),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

            ForEach(bands) { band in
                ArcSegment(from: band.from, to: band.to, radius: ringRadius)
                    .stroke(band.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .opacity(dimmed ? 0.20 : 0.95)
            }

            if let reference {
                referenceTick(at: reference)
            }
            if let fraction {
                valueDot(at: fraction)
            }
        }
    }

    private func referenceTick(at fraction: Double) -> some View {
        ArcSegment(from: fraction, to: fraction, radius: ringRadius)
            .stroke(Color.primary.opacity(0.45),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .frame(width: 96, height: 96)
    }

    private func valueDot(at fraction: Double) -> some View {
        let p = CGPoint(x: 48 + ringRadius * sin((225 + fraction * 270) * .pi / 180),
                        y: 48 - ringRadius * cos((225 + fraction * 270) * .pi / 180))
        return Circle()
            .fill(tint)
            .frame(width: 11, height: 11)
            .background(Circle().fill(tint).frame(width: 22, height: 22).blur(radius: 5).opacity(0.55))
            .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 2))
            .position(p)
            .animation(MetricNumber.motion(isOpen: isOpen, reduceMotion: reduceMotion), value: fraction)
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
