import SwiftUI

struct UsageMetrics: View {
    let cpu: Double?
    let gpu: Double?
    let memory: Double?
    let cpuDetails: String
    let memoryDetails: String
    let isOpen: Bool
    let reduceMotion: Bool

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = DashboardPalette(scheme: scheme)
        VStack(spacing: 0) {
            metric(.cpu, fraction: cpu, color: palette.cpuText, details: cpuDetails,
                   identifier: "processorLoad")
            metric(.gpu, fraction: gpu, color: palette.gpuText, details: "שימוש נוכחי במעבד הגרפי",
                   identifier: "gpuLoad")
            metric(.ram, fraction: memory, color: palette.memoryText, details: memoryDetails,
                   identifier: "memoryUsedPercent")
        }
        .foregroundStyle(palette.ink)
        // Icon on the right, percent on the left, bars always grow toward the number.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func metric(_ icon: HardwareIcon, fraction: Double?, color: Color,
                        details: String, identifier: String) -> some View {
        let unavailable = "לא זמין"
        return HStack(spacing: 14) {
            LiveUsage(fraction: fraction, color: color, muted: DashboardPalette(scheme: scheme).muted,
                      isOpen: isOpen, reduceMotion: reduceMotion)
            HStack(spacing: 0) {
                Text(icon.rawValue)
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(0.45)
                Spacer(minLength: 0)
                icon.stroke(color, style: StrokeStyle(lineWidth: 1.43, lineCap: .round, lineJoin: .round))
                    .frame(width: 19, height: 19)
            }
            .frame(width: 55)
        }
        .frame(height: 35)
        .help(fraction == nil ? unavailable : details)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(icon.rawValue))
        .accessibilityValue(Text(fraction?.formatted(.percent.precision(.fractionLength(0))) ?? unavailable))
        .accessibilityHint(Text(fraction == nil ? unavailable : details))
        .accessibilityIdentifier(identifier)
    }
}

/// Keep the last target solely to choose the easing duration, never to draw a second fill.
private struct LiveUsage: View {
    let fraction: Double?
    let color: Color
    let muted: Color
    let isOpen: Bool
    let reduceMotion: Bool
    @State private var previous: Double?

    private var motion: Animation? {
        guard isOpen, !reduceMotion, let previous, let fraction else { return nil }
        return .timingCurve(0.37, 0, 0.63, 1, duration: fraction > previous ? 0.24 : 0.34)
    }

    var body: some View {
        Group {
            if let fraction {
                UsageReading(animatableData: fraction, color: color, muted: muted)
                    .animation(motion, value: fraction)
            } else {
                HStack(spacing: 0) {
                    Text("—").frame(width: 47, alignment: .trailing)
                    Spacer(minLength: 0)
                }
            }
        }
        .onAppear { previous = fraction }
        .onChange(of: fraction) { previous = $0 }
    }
}

/// Interpolate once for both the digits and the single right-anchored fill.
struct UsageReading: View, Animatable {
    var animatableData: Double
    let color: Color
    let muted: Color

    var body: some View {
        HStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(verbatim: String(Int((animatableData * 100).rounded())))
                    .font(.system(size: 17, weight: .semibold))
                    .monospacedDigit()
                    .tracking(-0.35)
                Text("%")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(muted)
            }
            .frame(width: 47, alignment: .trailing)
            UsageFill(animatableData: animatableData)
                .fill(color)
                .frame(height: 5)
        }
        .transaction { $0.animation = nil }
    }
}

/// Hardware silhouettes from the dashboard design, in a 24-point square.
private enum HardwareIcon: String, Shape {
    case cpu = "CPU", gpu = "GPU", ram = "RAM"

    func path(in rect: CGRect) -> Path {
        var path = Path()
        func line(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat) {
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: endX, y: endY))
        }

        switch self {
        case .cpu:
            path.addRoundedRect(in: CGRect(x: 5, y: 5, width: 14, height: 14), cornerSize: CGSize(width: 2, height: 2))
            path.addRect(CGRect(x: 9, y: 9, width: 6, height: 6))
            for pin: CGFloat in [8, 12, 16] {
                line(pin, 2, pin, 5)
                line(pin, 19, pin, 22)
                line(2, pin, 5, pin)
                line(19, pin, 22, pin)
            }
        case .gpu:
            line(1, 4, 3, 4)
            line(3, 4, 3, 20)
            path.addRect(CGRect(x: 3, y: 6, width: 19, height: 10))
            path.addRect(CGRect(x: 7, y: 16, width: 8, height: 2))
            path.addEllipse(in: CGRect(x: 7, y: 8, width: 6, height: 6))
            line(16, 10, 19, 10)
            line(16, 13, 19, 13)
        case .ram:
            path.addRoundedRect(in: CGRect(x: 1, y: 5, width: 22, height: 12), cornerSize: CGSize(width: 2, height: 2))
            for chip: CGFloat in [5, 9, 15, 19] { line(chip, 9, chip, 13) }
            for pin: CGFloat in [5, 8, 11, 16, 19] { line(pin, 17, pin, 19) }
        }
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 24, y: rect.height / 24))
    }
}
