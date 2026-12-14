import SwiftUI

// Interpolate the measurement before formatting so the digits follow the gauge.
struct MetricNumber: View, Animatable {
    var animatableData: Double
    let format: (Double) -> Text

    var body: Text { format(animatableData) }

    static func motion(isOpen: Bool, reduceMotion: Bool) -> Animation? {
        guard isOpen, !reduceMotion else { return nil }
        return .timingCurve(0.3, 0, 0.55, 1, duration: 1.6)
    }
}

// Animate only the fraction. Window layout changes must never animate the track width.
struct UsageFill: Shape {
    var animatableData: Double

    func path(in rect: CGRect) -> Path {
        let width = rect.width * min(1, max(0, animatableData))
        let fill = CGRect(origin: rect.origin, size: CGSize(width: width, height: rect.height))
        return Capsule().path(in: fill)
    }
}
