import SwiftUI

struct ThermalAdvice: View {
    let level: ThermalLevel
    let isPreview: Bool
    let tint: Color

    private let guide = URL(string: "https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/RespondToThermalStateChanges.html")!

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: level.isHot ? "thermometer.high" : "leaf")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint)
                .padding(.top, 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(isPreview ? "המלצת Apple · \(level.title)" : "לפי הנחיות Apple")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
                Text(level.appleAdvice)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(level)
                    .transition(.opacity)
                    .accessibilityIdentifier("currentThermalAdvice")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Link(destination: guide) {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
                    .padding(3)
            }
            .help("למדריך של Apple")
            .accessibilityLabel("פתחו את מדריך העומס התרמי של Apple")
        }
        .padding(9)
        .frame(minHeight: 53, alignment: .topLeading)
        .background(tint.opacity(0.048), in: RoundedRectangle(cornerRadius: 9))
    }
}

extension ThermalLevel {
    var appleAdvice: String {
        switch self {
        case .nominal: "אפשר להמשיך לעבוד כרגיל."
        case .fair: "אם אפשר, הפחיתו עומס מעבד כדי למנוע התחממות נוספת."
        case .serious: "דחו משימות כבדות והפחיתו עומס על המעבד והגרפיקה."
        case .critical: "עצרו עכשיו משימות לא חיוניות ותנו למק להתקרר."
        case .unknown: "המצב התרמי אינו זמין כרגע."
        }
    }
}
