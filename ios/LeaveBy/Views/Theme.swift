import SwiftUI

/// LeaveBy's look: a blue to indigo gradient for the answer, and one colour per section
/// so you can tell at a glance where you are in the sheet.
enum Brand {
    static let blue = Color(red: 0.04, green: 0.47, blue: 1.0)
    static let indigo = Color(red: 0.38, green: 0.30, blue: 0.95)
    static let teal = Color(red: 0.0, green: 0.72, blue: 0.80)
    static let sunrise = Color(red: 1.0, green: 0.58, blue: 0.18)
    static let green = Color(red: 0.12, green: 0.72, blue: 0.40)
    static let red = Color(red: 0.95, green: 0.26, blue: 0.27)

    /// The hero card behind the leave time.
    static let heroGradient = LinearGradient(
        colors: [blue, indigo],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Section colours.
    static let routeColor = blue
    static let whenColor = teal
    static let stopsColor = sunrise
    static let timelineColor = indigo

    /// Row background for the cards in the sheet.
    static let card = Color(.secondarySystemGroupedBackground)

    /// The colour of a drive on the map: blue when the road is clear, orange and red as traffic builds.
    static func mapColor(for level: TrafficLevel) -> Color {
        switch level {
        case .unknown, .clear: return blue
        case .moderate: return sunrise
        case .heavy: return red
        }
    }

    /// The colour of the traffic label in the timeline.
    static func labelColor(for level: TrafficLevel) -> Color {
        switch level {
        case .unknown: return .secondary
        case .clear: return green
        case .moderate: return sunrise
        case .heavy: return red
        }
    }
}

/// A section title with a coloured icon, so the sections of the sheet read as separate cards.
struct SectionTitle: View {
    let title: String
    let systemImage: String
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(color))

            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
        }
        .textCase(nil)
        .padding(.top, 6)
    }
}

/// A small coloured pill, used for the traffic delay.
struct Pill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}
