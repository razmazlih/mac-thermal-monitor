import SwiftUI

struct ThermalAdvice: View {
    let level: ThermalLevel
    let tint: Color

    private let guide = URL(string: "https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/RespondToThermalStateChanges.html")!

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Link(destination: guide) {
                    Image(systemName: level == .nominal ? "checkmark.shield" : level.symbolName)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(tint)
                }
                .help("למדריך של Apple")
                .accessibilityLabel("פתחו את מדריך העומס התרמי של Apple")
                Text("מצב המערכת")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                HStack(spacing: 5) {
                    Circle().frame(width: 6, height: 6)
                    Text(level.title).font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(tint)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("עומס תרמי לפי macOS, \(level.title)")
                .accessibilityIdentifier("thermalState")
            }
            Text(level.appleAdvice)
                .font(.system(size: 11, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("currentThermalAdvice")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(tint.opacity(0.075), in: RoundedRectangle(cornerRadius: 11))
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
