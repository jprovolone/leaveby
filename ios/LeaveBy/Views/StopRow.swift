import SwiftUI

/// One stop in the route: a numbered badge, the place, and how long you stay.
///
/// The minutes can be typed or stepped. Rows stay plain so the surrounding `List`
/// keeps its native swipe to delete and drag to reorder behaviour.
struct StopRow: View {

    /// Position in the trip, shown in the badge.
    let number: Int
    @Binding var stop: Stop

    @State private var text = ""
    @FocusState private var focused: Bool

    private static let range = 1...240

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.primary)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color(.tertiarySystemFill)))
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 14) {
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

                HStack(spacing: 8) {
                    Image(systemName: "clock")
                        .foregroundStyle(.secondary)

                    TextField("10", text: $text)
                        .keyboardType(.numberPad)
                        .focused($focused)
                        .multilineTextAlignment(.center)
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                        .frame(width: 52)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(.tertiarySystemFill)))
                        .onChange(of: text) { _, value in
                            commit(value)
                        }
                        .onChange(of: focused) { _, isFocused in
                            if !isFocused {
                                text = String(stop.minutes)
                            }
                        }
                        .accessibilityIdentifier("stopMinutesField")

                    Text("min here")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 0)

                    Stepper("Minutes", value: $stop.minutes, in: Self.range, step: 5)
                        .labelsHidden()
                }
            }
        }
        .padding(.vertical, 8)
        .onAppear {
            text = String(stop.minutes)
        }
        .onChange(of: stop.minutes) { _, minutes in
            if !focused {
                text = String(minutes)
            }
        }
    }

    /// Takes digits only, and keeps the minutes inside the allowed range.
    private func commit(_ value: String) {
        let digits = value.filter { $0.isNumber }
        if digits != value {
            text = digits
            return
        }
        guard let minutes = Int(digits) else { return }
        let clamped = min(max(minutes, Self.range.lowerBound), Self.range.upperBound)
        if clamped != stop.minutes {
            stop.minutes = clamped
        }
    }
}
