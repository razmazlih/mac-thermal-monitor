import SwiftUI

struct ThermalAdvice: View {
    let level: ThermalLevel
    let tint: Color

    @Environment(\.openURL) private var openURL
    private let guide = URL(string: "https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/RespondToThermalStateChanges.html")!

    var body: some View {
        HStack(spacing: 6) {
            Button { openURL(guide) } label: {
                Image(systemName: level == .nominal ? "checkmark.shield.fill" : level.symbolName)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(tint)
            }
            .buttonStyle(.plain)
            .help("למדריך של Apple")
            .accessibilityLabel("פתחו את מדריך העומס התרמי של Apple")
            HStack(spacing: 6) {
                Text("עומס תרמי ב־macOS")
                    .font(.system(size: 13, weight: .semibold))
                Text(level.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(tint)
            }
            .help(level.appleAdvice)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("עומס תרמי לפי macOS, \(level.title)")
            .accessibilityIdentifier("thermalState")
        }
    }
}

extension ThermalLevel {
    var appleAdvice: String {
        switch self {
        case .nominal: "לפי macOS אפשר להמשיך לעבוד כרגיל."
        case .fair: "לפי macOS כדאי להפחית מעט את עומס המעבד."
        case .serious: "macOS מדווחת על עומס תרמי גבוה. דחו משימות כבדות."
        case .critical: "עצרו מיד משימות לא חיוניות ותנו למק להתקרר."
        case .unknown: "אין כרגע דיווח על עומס תרמי מ־macOS."
        }
    }
}
