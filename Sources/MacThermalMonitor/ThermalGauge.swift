import SwiftUI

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
        VStack(spacing: 2) {
            HStack(spacing: 7) {
                Image(systemName: MonitorSymbol.temperature(cpuBand).rawValue)
                    .font(.system(size: 30, weight: .medium))
                    .frame(width: 36)
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                medianReadout
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("טמפרטורת המעבד")
                    .accessibilityValue(accessibleValue(medianCelsius))
                    .accessibilityIdentifier("cpuTemperature")
            }
            .environment(\.layoutDirection, .leftToRight)
            .frame(height: 59)
            HStack(spacing: 6) {
                Text("מעבד")
                Text("·").foregroundStyle(.secondary)
                Text(scale.badge(for: medianCelsius))
                    .foregroundStyle(tint)
                    .accessibilityIdentifier("cpuTemperatureBand")
            }
            .font(.system(size: 14, weight: .semibold))
            .padding(.bottom, 10)
            track
                .frame(height: 6)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityHidden(true)
        }
        .help(details)
        .accessibilityHint(details)
    }

    private var details: String {
        guard let medianCelsius else { return "אין קריאה זמינה" }
        guard let next = scale.nextBand(after: medianCelsius) else { return "הטווח העליון בסולם" }
        let remaining = scale.boundary(next) - TemperatureScale.displayedCelsius(medianCelsius)
        return "עוד \(remaining.formatted(.number.precision(.fractionLength(0...1))))° לטווח ה\(next.rangeTitle) (\(Int(scale.boundary(next))))°)"
    }

    private var track: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let bands = TemperatureScale.Band.allCases
            HStack(spacing: 0) {
                ForEach(bands.indices, id: \.self) { i in
                    let lower = scale.boundary(bands[i])
                    let upper = i + 1 < bands.count ? scale.boundary(bands[i + 1]) : TemperatureScale.maximum
                    Rectangle()
                        .fill(palette.arc(bands[i]))
                        .padding(.horizontal, 0.75)
                        .frame(width: width * (upper - lower) / (TemperatureScale.maximum - TemperatureScale.minimum))
                }
            }
            .clipShape(Capsule())
            .opacity(cpuBand == nil ? 0.2 : 1)
            if let fraction = medianCelsius.flatMap(TemperatureScale.fraction(for:)) {
                Circle().fill(cpuBand.map { palette.thermal($0.tint) } ?? palette.ink)
                    .overlay(Circle().stroke(palette.surfaceTop, lineWidth: 2))
                    .frame(width: 13, height: 13)
                    .shadow(color: .black.opacity(0.24), radius: 2, y: 1)
                    .position(x: width * fraction, y: proxy.size.height / 2)
                    .animation(isOpen && !reduceMotion ? .easeInOut(duration: 0.35) : nil, value: fraction)
            }
        }
    }

    @ViewBuilder
    private var medianReadout: some View {
        if let medianCelsius {
            let rounded = TemperatureScale.displayedCelsius(medianCelsius)
            let unit = Text("°C")
                .font(.system(size: 20, weight: .semibold, design: .rounded))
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
                .font(.system(size: 52, weight: .bold, design: .rounded))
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

    private func digits(_ value: Double) -> Text {
        Text(value.formatted(.number.precision(.fractionLength(0...1))))
            .font(.system(size: 52, weight: .bold, design: .rounded))
            .monospacedDigit()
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
