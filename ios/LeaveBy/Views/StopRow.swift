import SwiftUI

/// One stop in the list: the place, then how long you stay there.
///
/// Rows are plain so the surrounding `List` keeps its native swipe to delete and
/// drag to reorder behaviour.
struct StopRow: View {

    /// Position in the trip, shown as a small number before the name.
    let number: Int
    @Binding var stop: Stop

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(number)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 16, alignment: .leading)
                Text(stop.place.name)
            }

            if !stop.place.address.isEmpty {
                Text(stop.place.address)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 24)
            }

            Stepper(value: $stop.minutes, in: 1...240, step: 5) {
                Text("\(stop.minutes) min at this stop")
                    .font(.subheadline)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 2)
    }
}
