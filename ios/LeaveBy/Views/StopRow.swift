import SwiftUI

/// One stop in the route: a numbered badge, the place, and how long you stay.
///
/// Rows stay plain so the surrounding `List` keeps its native swipe to delete and
/// drag to reorder behaviour.
struct StopRow: View {

    /// Position in the trip, shown in the badge.
    let number: Int
    @Binding var stop: Stop

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.orange))
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(stop.place.name)
                        .font(.body.weight(.semibold))

                    if !stop.place.address.isEmpty {
                        Text(stop.place.address)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Stepper(value: $stop.minutes, in: 1...240, step: 5) {
                    Label("\(stop.minutes) min here", systemImage: "clock")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}
