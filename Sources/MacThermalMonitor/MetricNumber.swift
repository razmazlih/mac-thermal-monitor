import SwiftUI

// Interpolate the measurement before formatting so the digits follow the gauge.
struct MetricNumber: View, Animatable {
    var animatableData: Double
    let format: (Double) -> Text

    var body: Text { format(animatableData) }

    static func motion(isOpen: Bool, reduceMotion: Bool) -> Animation? {
        guard isOpen, !reduceMotion else { return nil }
        return .timingCurve(0.37, 0, 0.63, 1, duration: 0.48)
    }
}

// Animate only the fraction. Window layout changes must never animate the track width.
struct UsageFill: Shape {
    var animatableData: Double

    func path(in rect: CGRect) -> Path {
        let width = rect.width * min(1, max(0, animatableData))
        guard width > 0 else { return Path() }
        let fill = CGRect(x: rect.maxX - width, y: rect.minY, width: width, height: rect.height)
        return Capsule().path(in: fill)
    }
}
