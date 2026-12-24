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
        HStack(spacing: 16) {
            metric(.cpu, fraction: cpu, color: palette.cpuText, details: cpuDetails,
                   identifier: "processorLoad")
            metric(.gpu, fraction: gpu, color: palette.gpuText, details: "שימוש נוכחי במעבד הגרפי",
                   identifier: "gpuLoad")
            metric(.ram, fraction: memory, color: palette.memoryText, details: memoryDetails,
                   identifier: "memoryUsedPercent")
        }
        // Keep the same hardware order, percent suffix and fill direction in Hebrew.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func metric(_ icon: HardwareIcon, fraction: Double?, color: Color,
                        details: String, identifier: String) -> some View {
        let motion = MetricNumber.motion(isOpen: isOpen, reduceMotion: reduceMotion)
        let unavailable = "לא זמין"
        return VStack(spacing: 5) {
            HStack(spacing: 5) {
                icon.stroke(color, style: StrokeStyle(lineWidth: 1.46, lineCap: .round, lineJoin: .round))
                    .frame(width: 19, height: 19)
                Text(icon.rawValue)
                    .font(.system(size: 12, weight: .bold))
                    .tracking(0.6)
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if let fraction {
                    MetricNumber(animatableData: fraction) { value in
                        Text(verbatim: String(Int((value * 100).rounded())))
                    }
                    .animation(motion, value: fraction)
                    Text("%").font(.system(size: 17, weight: .bold))
                } else {
                    Text("—")
                }
            }
            .font(.system(size: 26, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(color)
            .frame(height: 29)
            Capsule()
                .fill(color.opacity(0.17))
                .overlay {
                    if let fraction {
                        UsageFill(animatableData: fraction)
                            .fill(color)
                            .animation(motion, value: fraction)
                    }
                }
                .frame(height: 7)
                .padding(.top, 3)
        }
        .frame(maxWidth: .infinity)
        .help(fraction == nil ? unavailable : details)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(icon.rawValue))
        .accessibilityValue(Text(fraction?.formatted(.percent.precision(.fractionLength(0))) ?? unavailable))
        .accessibilityHint(Text(fraction == nil ? unavailable : details))
        .accessibilityIdentifier(identifier)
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
